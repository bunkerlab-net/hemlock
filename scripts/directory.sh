#!/usr/bin/env bash
# Runs the server with users from a real OpenLDAP: logins, syncs with their times, changes that go back, a directory that
# does not answer, and two replicas that meet the same new users. Needs Docker, curl and jq.
#
# Usage: scripts/directory.sh [postgres | sqlite] [COUNT]
#
# COUNT is the number of people in the directory, 10000 by default. SQLite has no second replica.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

database=${1:-postgres}
count=${2:-10000}
ldap_image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
work=$(mktemp -d)
containers=()
servers=()

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    for own in "${servers[@]}"; do kill -KILL "$own" 2> /dev/null || true; done
    for own in "${containers[@]}"; do docker unpause "$own" > /dev/null 2>&1 || true; done
    if [ ${#containers[@]} -gt 0 ]; then docker rm -f "${containers[@]}" > /dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
set -E
trap 'echo "FAILED at line $LINENO: $BASH_COMMAND" >&2; grep -h "did not answer" "$work"/*.log | tail -n 3 >&2' ERR

fail() {
    echo "FAILED: $*" >&2
    for log in "$work"/*.log; do tail -n 15 "$log" >&2; done
    exit 1
}
passed() { echo "ok      $*"; }
port_of() { docker port "$1" "$2/tcp" | sed -n '1s/.*://p'; }
now_ms() { date +%s%3N; }

mkdir -p target
if [ -z "${SKIP_BUILD:-}" ]; then scripts/heavy.sh blood build hemlock.main -o target/hemlock >&2; fi

ldap=$(docker run -d --rm --init --memory 1g -p 127.0.0.1::389 --entrypoint sleep "$ldap_image" 1800)
containers+=("$ldap")
docker cp --quiet scripts/openldap-people.sh "$ldap:/people.sh"
docker exec -d "$ldap" sh -c "sh /people.sh $count > /people.log 2>&1"
for _ in $(seq 240); do
    if docker exec "$ldap" bash -c ': < /dev/tcp/127.0.0.1/389' 2> /dev/null; then break; fi
    sleep 0.5
done
ldap_port=$(port_of "$ldap" 389)

if [ "$database" = postgres ]; then
    word=$(head -c 12 /dev/urandom | base64 | tr -dc a-z0-9)
    pg=$(docker run -d --rm --memory 1g -e POSTGRES_PASSWORD="$word" -p 127.0.0.1::5432 postgres:19beta1)
    containers+=("$pg")
    for _ in $(seq 60); do
        # The image starts a first server without TCP to set itself up.
        if docker exec "$pg" pg_isready -q -h 127.0.0.1 -U postgres; then break; fi
        sleep 0.5
    done
    url="postgres://postgres:$word@127.0.0.1:$(port_of "$pg" 5432)/postgres"
else
    url="sqlite:$work/hemlock.db"
fi

# Starts a replica, and sets `base` to its address.
start() {
    local log="$work/replica$1.log" port=
    HEMLOCK_DB_URL="$url" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=admin \
        target/hemlock start 2> "$log" &
    servers+=($!)
    for _ in $(seq 300); do
        port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$log")
        if [ -n "$port" ] && curl -fs -m 2 -o /dev/null "http://127.0.0.1:$port/realms/master"; then
            base=http://127.0.0.1:$port
            return
        fi
        sleep 0.1
    done
    fail "replica $1 did not start"
}
start 1
first=$base

# Prints the status of a password login: login BASE REALM USER PASSWORD.
login() {
    curl -s -m 30 -o /dev/null -w '%{http_code}' "$1/realms/$2/protocol/openid-connect/token" --data-urlencode "username=$3" --data-urlencode "password=$4" -d grant_type=password -d client_id=admin-cli
}
# Calls the admin API, and prints the body: admin METHOD PATH [JSON]. Its token lives for a minute.
admin() {
    local token
    token=$(curl -fs "$first/realms/master/protocol/openid-connect/token" -d username=admin -d password=admin -d grant_type=password -d client_id=admin-cli | jq -r .access_token)
    curl -s -m 600 --fail-with-body -o "$work/answer" -X "$1" "$first/admin/realms$2" -H "Authorization: Bearer $token" -H 'Content-Type: application/json' ${3:+-d "$3"} || {
        cat "$work/answer"
        echo "$1 $2: $(cat "$work/answer")" >&2
        return 1
    }
    cat "$work/answer"
}
expect() { if [ "$2" = "$3" ]; then passed "$1"; else fail "$1: expected '$3', got '$2'"; fi; }
# Prints an attribute of an entry, or nothing if there is no such entry: in_ldap DN ATTRIBUTE.
in_ldap() { (docker exec "$ldap" ldapsearch -LLL -o ldif-wrap=no -x -H ldap://127.0.0.1 -D cn=service,dc=example,dc=org -w service-password -b "$1" -s base "$2" 2> /dev/null || true) | sed -n "s/^$2: //p"; }

admin POST "" '{"realm":"tree","enabled":true}' > /dev/null
test_body() { jq -nc --arg url "$1" --arg password "$2" '{action:"testAuthentication",connectionUrl:$url,bindDn:"cn=service,dc=example,dc=org",bindCredential:$password,authType:"simple"}'; }
admin POST /tree/testLDAPConnection "$(test_body "ldap://127.0.0.1:$ldap_port" service-password)" > /dev/null
passed "a test of the connection and the account"
expect "a test with a wrong password" "$(admin POST /tree/testLDAPConnection "$(test_body "ldap://127.0.0.1:$ldap_port" wrong)" 2> /dev/null || true)" '{"errorMessage":"AuthenticationFailure"}'
expect "a test of a port where nobody listens" "$(admin POST /tree/testLDAPConnection "$(test_body "ldap://127.0.0.1:1" x)" 2> /dev/null || true)" '{"errorMessage":"SocketReset"}'

admin POST /tree/components "$(jq -nc --arg url "ldap://127.0.0.1:$ldap_port" '{name:"hall",providerId:"ldap",providerType:"org.keycloak.storage.UserStorageProvider",config:{editMode:["WRITABLE"],syncRegistrations:["true"],
    connectionUrl:[$url],usersDn:["ou=people,dc=example,dc=org"],bindDn:["cn=service,dc=example,dc=org"],bindCredential:["service-password"],uuidLDAPAttribute:["entryUUID"],usernameLDAPAttribute:["uid"],
    rdnLDAPAttribute:["uid"],userObjectClasses:["inetOrgPerson"],pagination:["true"],batchSizeForSync:["1000"],vendor:["other"]}}')" > /dev/null
hall=$(admin GET "/tree/components?name=hall" | jq -r '.[0].id')
name_mapper=$(admin GET "/tree/components?parent=$hall&name=first%20name" | jq -c '.[0] | .config["ldap.attribute"] = ["givenName"]')
admin PUT "/tree/components/$(jq -r .id <<< "$name_mapper")" "$name_mapper" > /dev/null
# Entries of people need a `cn`.
admin POST /tree/components "$(jq -nc --arg hall "$hall" '{name:"full name",parentId:$hall,providerId:"full-name-ldap-mapper",providerType:"org.keycloak.storage.ldap.mappers.LDAPStorageMapper",config:{"ldap.full.name.attribute":["cn"],"read.only":["false"],"write.only":["true"]}}')" > /dev/null

expect "a login of somebody new" "$(login "$first" tree user1 pw-user1)" 200
expect "a wrong password" "$(login "$first" tree user1 pw-user2)" 400
expect "an empty password" "$(login "$first" tree user1 '')" 400
odd=1
for name in 'a*b' '(paren)' 'back\slash' 'x,y'; do
    expect "a login of $name" "$(login "$first" tree "$name" "pw-odd$odd")" 200
    odd=$((odd + 1))
done
expect "nobody for the name *" "$(login "$first" tree '*' pw-user1)" 400

admin POST /tree/components "$(jq -nc --arg hall "$hall" '{name:"groups",parentId:$hall,providerId:"group-ldap-mapper",providerType:"org.keycloak.storage.ldap.mappers.LDAPStorageMapper",config:{"groups.dn":["ou=groups,dc=example,dc=org"],mode:["READ_ONLY"],
    "membership.ldap.attribute":["member"],"membership.attribute.type":["DN"],"group.name.ldap.attribute":["cn"],"group.object.classes":["groupOfNames"]}}')" > /dev/null

# The members of a group, whom nobody has brought here yet.
desk=$(admin POST /tree/groups '{"name":"group0"}' > /dev/null && admin GET "/tree/groups?search=group0&exact=true" | jq -r '.[0].id')
members() {
    local begin found
    begin=$(now_ms)
    found=$(admin GET "/tree/groups/$desk/members?first=$1&max=100" | jq -r '.[].username' | tee -a "$work/members" | wc -l)
    echo "time    $2: $(($(now_ms) - begin)) ms, $found people"
}
members 0 "100 members of a group before any sync"
members 0 "the same 100 again"
rm "$work/members"
for from in $(seq 0 100 $((count / 20))); do members "$from" "members from number $from on" > /dev/null; done
expect "page after page shows everybody once" "$(sort "$work/members" | uniq | wc -l) $(wc -l < "$work/members")" "$((count / 20)) $((count / 20))"

# Syncs, with the time that each takes.
sync() {
    local begin result
    begin=$(now_ms)
    result=$(admin POST "/tree/user-storage/$hall/sync?action=$1" | jq -r .status)
    echo "time    $2: $(($(now_ms) - begin)) ms, $result"
    [[ $result != *failed* ]] || fail "$2"
}
sync triggerFullSync "first sync of $count people with 20 groups on $database"
expect "everybody is here" "$(admin GET /tree/users/count)" $((count + 4))
sync triggerFullSync "second sync, in which nothing changed"
sync triggerChangedUsersSync "sync of changed users"
user2=$(admin GET "/tree/users?username=user2&exact=true" | jq -r '.[0].id')
expect "groups come with the sync" "$(admin GET "/tree/users/$user2/groups" | jq -r '.[0].path')" /group1

# Changes go to the directory.
admin PUT "/tree/users/$user2" '{"lastName":"Bell"}' > /dev/null
expect "a new name in the directory" "$(in_ldap uid=user2,ou=people,dc=example,dc=org sn)" Bell
admin PUT "/tree/users/$user2/reset-password" '{"type":"password","value":"fresh"}' > /dev/null
expect "a new password" "$(login "$first" tree user2 fresh)$(login "$first" tree user2 pw-user2)" 200400
admin POST /tree/users '{"username":"bea","email":"bea@example.org","firstName":"Bea","lastName":"Oak","enabled":true,"credentials":[{"type":"password","value":"acorn"}]}' > /dev/null
expect "a new user in the directory" "$(in_ldap uid=bea,ou=people,dc=example,dc=org sn)$(login "$first" tree bea acorn)" Oak200
bea=$(admin GET "/tree/users?username=bea&exact=true" | jq -r '.[0].id')
admin DELETE "/tree/users/$bea" > /dev/null
expect "a deleted user is gone from the directory" "$(in_ldap uid=bea,ou=people,dc=example,dc=org sn)" ""

if [ "$database" = postgres ]; then
    start 2
    second=$base
    admin POST "/tree/user-storage/$hall/remove-imported-users" > /dev/null
    pids=()
    for i in $(seq 40); do for at in "$first" "$second"; do login "$at" tree "user$((i + 100))" "pw-user$((i + 100))" > "$work/$i-${at##*:}.status" & pids+=($!); done; done
    wait "${pids[@]}"
    expect "40 new users on two replicas at once" "$(cat "$work"/*.status | tr -d '\n' | sed 's/200//g')" ""
    expect "each of them once" "$(admin GET /tree/users/count)" 40
fi

# The kernel accepts connections for a paused server, but nobody answers them.
admin POST "" '{"realm":"bush","enabled":true,"users":[{"username":"lou","firstName":"L","lastName":"L","email":"lou@example.org","enabled":true,"credentials":[{"type":"password","value":"lou"}]}]}' > /dev/null
expect "a local user" "$(login "$first" bush lou lou)" 200
docker pause "$ldap" > /dev/null
pids=()
for i in $(seq 60); do login "$first" tree "user$i" "pw-user$i" > "$work/silent$i" & pids+=($!); done
sleep 1
slowest=0
for _ in $(seq 10); do
    begin=$(now_ms)
    status=$(login "$first" bush lou lou)
    took=$(($(now_ms) - begin))
    [ "$status" = 200 ] || fail "a local login while the directory is silent: $status"
    if [ "$took" -gt "$slowest" ]; then slowest=$took; fi
done
echo "time    slowest of 10 local logins while 60 others wait for a silent directory: $slowest ms"
[ "$slowest" -lt 2000 ] || fail "local logins wait for the directory"
wait "${pids[@]}"
expect "everybody else hears 503" "$(cat "$work"/silent* | tr -d '\n' | sed 's/503//g')" ""
expect "a change fails loudly" "$(admin PUT "/tree/users/$(admin GET '/tree/users?max=1' | jq -r '.[0].id')" '{"lastName":"Lost"}' 2> /dev/null | jq -r .errorMessage || true)" "The directory of this user did not answer. Nothing was changed."
docker unpause "$ldap" > /dev/null
sleep 6
expect "a login after the directory is back" "$(login "$first" tree user1 pw-user1)" 200
echo "All passed on $database."
