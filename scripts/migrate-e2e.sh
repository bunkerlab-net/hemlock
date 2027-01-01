#!/usr/bin/env bash
# People stay signed in when a hostname moves from Keycloak 26.8.4 to Hemlock. The script signs people in at a real
# Keycloak on PostgreSQL, copies its database with `hemlock migrate`, stops Keycloak, and starts Hemlock at the same
# address. Then the same cookies and tokens have to work, and what was ended has to stay ended, also after another copy.
#
# Usage: scripts/migrate-e2e.sh [postgres | sqlite]
#
# The argument is the database of Hemlock, by default postgres. target/hemlock has to be there:
# scripts/heavy.sh blood build hemlock.main --release -o target/hemlock
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

keycloak_image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
postgres_image=docker.io/postgres:19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8
ldap_image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
name=migrate-e2e-$$
work=$(mktemp -d)
server=

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    if [ -z "${finished:-}" ]; then docker logs "$name-keycloak" 2>&1 | grep -E 'ERROR|Caused' | cut -c1-300 | tail -n 6 >&2 || true; fi
    if [ -n "$server" ]; then kill "$server" 2> /dev/null || true; fi
    docker stop "$name-keycloak" "$name-postgres" "$name-ldap" > /dev/null 2>&1 || true
    docker network rm "$name" > /dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

passed=0 failed=0
# check TEXT COMMAND...: whether the command succeeds.
check() {
    if "${@:2}"; then passed=$((passed + 1)); else
        failed=$((failed + 1))
        echo "FAILED: $1"
    fi
}
same() { [ "$1" = "$2" ] || { echo "  '$1' is not '$2'"; return 1; }; }
has() { [[ "$1" == *"$2"* ]] || { echo "  '${1:0:300}' has no '$2'"; return 1; }; }

docker network create "$name" > /dev/null
docker run -d --rm --name "$name-postgres" --network "$name" -p 127.0.0.1::5432 -e POSTGRES_PASSWORD=source "$postgres_image" > /dev/null
for _ in $(seq 120); do if docker exec "$name-postgres" pg_isready -q -h 127.0.0.1 -U postgres; then break; fi; sleep 0.5; done
docker run -d --rm --name "$name-ldap" --memory 512m --network "$name" --entrypoint sleep "$ldap_image" 7200 > /dev/null
docker cp --quiet scripts/openldap-people.sh "$name-ldap:/people.sh"
docker exec -d "$name-ldap" sh -c 'sh /people.sh 30 24389 > /people.log 2>&1'
# Keycloak and Hemlock find the directory at the same address, which is in the realm.
directory=ldap://$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$name-ldap"):24389
psql() { docker exec -i "$name-postgres" psql -qtA -v ON_ERROR_STOP=1 -U postgres "$@"; }
# Keycloak's tables are in a schema of their own, and Hemlock reads them as a user who may do nothing else.
psql -c "CREATE SCHEMA kc" -c "CREATE DATABASE hemlock"

port=$(shuf -i 20000-32000 -n 1)
while (: < "/dev/tcp/127.0.0.1/$port") 2> /dev/null; do port=$((port + 1)); done
base=http://127.0.0.1:$port
realm=$base/realms/clinic
start_keycloak() {
    docker run -d --rm --name "$name-keycloak" --network "$name" --memory 1500m -p "127.0.0.1:$port:8080" -e KC_DB=postgres -e "KC_DB_URL=jdbc:postgresql://$name-postgres/postgres" -e KC_DB_SCHEMA=kc \
        -e KC_DB_USERNAME=postgres -e KC_DB_PASSWORD=source -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin "$keycloak_image" start --http-enabled=true --hostname="$base" > /dev/null
    for _ in $(seq 180); do if curl -fs -m 2 -o /dev/null "$base/realms/master"; then return; fi; sleep 1; done
    echo 'Keycloak did not start' >&2
    return 1
}
stop_keycloak() { docker stop "$name-keycloak" > /dev/null; }

case ${1:-postgres} in
    sqlite) export HEMLOCK_DB_URL=sqlite:$work/hemlock.sqlite ;;
    *)
        HEMLOCK_DB_URL="postgres://postgres:source@$(docker port "$name-postgres" 5432 | sed -n 1p)/hemlock?sslmode=disable"
        export HEMLOCK_DB_URL
        ;;
esac
migrate() {
    HEMLOCK_MIGRATE_FROM_URL_HOST=127.0.0.1 HEMLOCK_MIGRATE_FROM_URL_PORT=$(docker port "$name-postgres" 5432 | sed -n '1s/.*://p') HEMLOCK_MIGRATE_FROM_URL_DATABASE=postgres \
        HEMLOCK_MIGRATE_FROM_USERNAME=reader HEMLOCK_MIGRATE_FROM_PASSWORD_FILE=$work/word HEMLOCK_MIGRATE_FROM_SCHEMA=kc HEMLOCK_MIGRATE_FROM_TLS_MODE=disabled target/hemlock migrate "$@" 2> "$work/migrate.log"
}
start_hemlock() {
    HEMLOCK_HTTP_ENABLED=true HEMLOCK_HTTP_PORT=$port HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_HOSTNAME=$base target/hemlock start 2>> "$work/hemlock.log" &
    server=$!
    for _ in $(seq 200); do if curl -fs -m 2 -o /dev/null "$base/realms/master"; then return; fi; sleep 0.1; done
    echo 'Hemlock did not start:' >&2
    tail -n 20 "$work/hemlock.log" >&2
    return 1
}
stop_hemlock() { kill "$server"; wait "$server" || true; server=; }

# What an application does.
client=(-d client_id=ward -d client_secret=ward-secret)
callback=http://localhost/back
# authorize JAR [PARAMETER...]: an application sends the browser to the login. Prints the address of the answer, or the page.
authorize() { curl -fsS -b "$1" -c "$1" -w '\n%{redirect_url}' --get "$realm/protocol/openid-connect/auth" -d client_id=ward -d response_type=code -d "redirect_uri=$callback" "${@:2}"; }
code_of() { sed -n '$s/.*[?&]code=\([^&]*\).*/\1/p'; }
# form_of [ID] < PAGE: where the form goes.
form_of() { tr '\n' ' ' | grep -o "<form[^>]*id=\"${1:-kc-form-login}\"[^>]*>" | sed -n 's/.*action="\([^"]*\)".*/\1/p' | sed -n '1s/&amp;/\&/gp'; }
# code_now SECRET: the one-time code of this moment.
code_now() {
    local digest offset
    digest=$(printf '%016x' $(($(date +%s) / 30)) | sed 's/../\\x&/g' | xargs -0 printf '%b' | openssl dgst -sha1 -mac HMAC -macopt "hexkey:$(printf %s "$1" | od -An -tx1 | tr -d ' \n')" -r | cut -c1-40)
    offset=$((16#${digest:39:1} * 2))
    printf '%06d' $(((16#${digest:offset:8} & 0x7fffffff) % 1000000))
}
# login JAR USERNAME PASSWORD SCOPE [PARAMETER]: signs in with the forms of Keycloak. Prints the tokens.
login() {
    local form address
    form=$(authorize "$1" --data-urlencode "scope=$4" | form_of)
    # A realm with organizations asks for the username first, and then for the password.
    form=$(curl -fsS -b "$1" -c "$1" "$form" --data-urlencode "username=$2" | form_of)
    address=$(curl -fsS -b "$1" -c "$1" -o /dev/null -w '%{redirect_url}' "$form" --data-urlencode "username=$2" --data-urlencode "password=$3" ${5:+-d "$5"})
    trade "$(code_of <<< "$address")"
}
trade() { curl -sS "$realm/protocol/openid-connect/token" "${client[@]}" -d grant_type=authorization_code -d "redirect_uri=$callback" --data-urlencode "code=$1"; }
refresh() { curl -sS "$realm/protocol/openid-connect/token" "${client[@]}" -d grant_type=refresh_token --data-urlencode "refresh_token=$1"; }
# lives TOKEN: whether the access token still opens the user's own data.
lives() { curl -sS -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $1" "$realm/protocol/openid-connect/userinfo"; }
claim() { cut -d. -f2 <<< "$1" | tr '_-' '/+' | awk '{ while (length($0) % 4) $0 = $0 "="; print }' | base64 -d | jq -r ".$2"; }
password() { curl -sS "$realm/protocol/openid-connect/token" "${client[@]}" -d grant_type=password -d "username=$1" --data-urlencode "password=$2" "${@:3}"; }

start_keycloak
DIRECTORY=$directory scripts/fill-keycloak.sh "$base" clinic > /dev/null
# Each refresh token works once, and one-time codes are those of the usual apps.
token=$(curl -fsS "$base/realms/master/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=password -d username=admin -d password=admin | jq -r .access_token)
curl -fsS -X PUT -H "Authorization: Bearer $token" -H 'Content-Type: application/json' -d '{"revokeRefreshToken": true, "refreshTokenMaxReuse": 0, "otpPolicyType": "totp", "otpPolicyAlgorithm": "HmacSHA1", "otpPolicyDigits": 6, "otpPolicyPeriod": 30}' "$base/admin/realms/clinic"
umask 077
openssl rand -hex 16 > "$work/word"
psql -v word="$(< "$work/word")" > /dev/null << 'SQL'
CREATE ROLE reader LOGIN PASSWORD :'word';
GRANT USAGE ON SCHEMA kc TO reader;
GRANT SELECT ON ALL TABLES IN SCHEMA kc TO reader;
SQL

echo 'Signing in at Keycloak'
# Somebody of the directory, whom the realm does not import, sets up one-time codes.
guest=$(curl -fsS -H "Authorization: Bearer $token" "$base/admin/realms/clinic/users?username=user1&exact=true" | jq -r '.[0].id')
form=$(authorize "$work/guest.jar" -d scope=openid -d kc_action=CONFIGURE_TOTP | form_of)
form=$(curl -fsS -b "$work/guest.jar" -c "$work/guest.jar" "$form" -d username=user1 | form_of)
curl -fsSL -b "$work/guest.jar" -c "$work/guest.jar" "$form" -d username=user1 -d password=pw-user1 > "$work/setup.html"
secret=$(sed -n 's/.*name="totpSecret" value="\([^"]*\)".*/\1/p' "$work/setup.html")
address=$(curl -fsS -b "$work/guest.jar" -c "$work/guest.jar" -o /dev/null -w '%{redirect_url}' "$(form_of kc-totp-settings-form < "$work/setup.html")" -d "totp=$(code_now "$secret")" -d "totpSecret=$secret" -d userLabel=phone)
check 'somebody of the directory set up one-time codes' has "$address" code=
ada=$(login "$work/ada.jar" ada Ada-password-1 openid)
stays=$(login "$work/stays.jar" ada Ada-password-1 openid rememberMe=on)
leaves=$(login "$work/leaves.jar" ada Ada-password-1 openid)
offline=$(login "$work/offline.jar" ada Ada-password-1 'openid offline_access')
gone=$(login "$work/gone.jar" ada Ada-password-1 openid)
both=$(login "$work/both.jar" ada Ada-password-1 openid)
for own in ada stays leaves offline gone both; do check "$own signed in at Keycloak" has "${!own}" access_token; done
curl -fsS "$realm/protocol/openid-connect/logout" "${client[@]}" --data-urlencode "refresh_token=$(jq -r .refresh_token <<< "$gone")"
revoked=$(password ada Ada-password-1 -d scope=openid | jq -r .access_token)
curl -fsS "$realm/protocol/openid-connect/revoke" "${client[@]}" --data-urlencode "token=$revoked"
check 'Keycloak says that an access token is good' same "$(lives "$(jq -r .access_token <<< "$ada")")" 200
check 'Keycloak says that a token which was taken back is not' same "$(lives "$revoked")" 401
# Keycloak writes sessions a moment later.
sleep 3

echo 'Copying'
migrate --dry-run || { sed -n 1,20p "$work/migrate.log"; exit 1; }
check 'a dry run tells what would come' has "$(< "$work/migrate.log")" 'nothing was written'
if [ "${1:-postgres}" = postgres ]; then check 'a dry run makes no tables' same "$(docker exec "$name-postgres" psql -qtA -U postgres hemlock -c "SELECT count(*) FROM pg_class WHERE relname = 'realm'")" 0; else check 'a dry run makes no file' test ! -e "$work/hemlock.sqlite"; fi
migrate || { sed -n 1,20p "$work/migrate.log"; exit 1; }
grep -oE '"message":"copied[^"]*"|copied the realm.*' "$work/migrate.log" | cut -c1-300
migrate || { sed -n 1,20p "$work/migrate.log"; exit 1; }
check 'a copy can be repeated' has "$(< "$work/migrate.log")" 'copied the realm'
stop_keycloak

echo 'The same address, now with Hemlock'
start_hemlock
check 'an access token of Keycloak is still good' same "$(lives "$(jq -r .access_token <<< "$stays")")" 200
answer=$(authorize "$work/ada.jar" -d scope=openid)
code=$(code_of <<< "$answer")
check 'the browser of ada is still signed in' test -n "$code"
tokens=$(trade "$code")
check 'an application gets tokens for her' has "$tokens" access_token
access=$(jq -r .access_token <<< "$tokens")
check 'she has the same id' same "$(claim "$access" sub)" "$(claim "$(jq -r .access_token <<< "$ada")" sub)"
check 'it is the same session' same "$(claim "$access" sid)" "$(claim "$(jq -r .access_token <<< "$ada")" sid)"
check 'she has the same roles' same "$(claim "$access" 'realm_access.roles | sort | join(",")')" "$(claim "$(jq -r .access_token <<< "$ada")" 'realm_access.roles | sort | join(",")')"
check 'a new access token is good' same "$(lives "$access")" 200
check 'and so is that one' same "$(lives "$(jq -r .access_token <<< "$ada")")" 200
renewed=$(refresh "$(jq -r .refresh_token <<< "$stays")")
check 'a refresh token of Keycloak gets new tokens' has "$renewed" access_token
newest=$(refresh "$(jq -r .refresh_token <<< "$renewed")")
check 'and again' has "$newest" access_token
offline=$(refresh "$(jq -r .refresh_token <<< "$offline")")
check 'an offline token of Keycloak gets new tokens' has "$offline" access_token
beside=$(refresh "$(jq -r .refresh_token <<< "$both")")
check 'so does the one that Keycloak will see too' has "$beside" access_token
check 'a token that was taken back stays so' same "$(lives "$revoked")" 401
check 'a session that ended at Keycloak stays so' has "$(refresh "$(jq -r .refresh_token <<< "$gone")")" invalid_grant
check 'its cookie is good for nothing' has "$(authorize "$work/gone.jar" -d scope=openid)" '<form'
check 'a locked account stays locked' has "$(password cid Cid-password-1)" invalid_grant
check 'a password still works' has "$(password ada Ada-password-1)" access_token
tokens=$(password user1 pw-user1 -d "totp=$(code_now "$secret")" -d scope=openid)
check 'password and code together work' has "$tokens" access_token
check 'the id is the same' same "$(claim "$(jq -r .access_token <<< "$tokens")" sub)" "$guest"
# The realm locks an account after three of these.
check 'somebody of the directory needs the code' has "$(password user1 pw-user1)" invalid_grant
check 'a wrong code is refused' has "$(password user1 pw-user1 -d totp=000000)" invalid_grant
check 'a wrong password too' has "$(password user1 pw-user2 -d "totp=$(code_now "$secret")")" invalid_grant
check 'another realm takes no token of this one' has "$(curl -sS "$base/realms/master/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=refresh_token --data-urlencode "refresh_token=$(jq -r .refresh_token <<< "$stays")")" invalid_grant

echo 'Signing out at Hemlock, and another copy'
check 'an application can end a session of Keycloak' curl -fsS "$realm/protocol/openid-connect/logout" "${client[@]}" --data-urlencode "refresh_token=$(jq -r .refresh_token <<< "$leaves")"
check 'it is over' has "$(refresh "$(jq -r .refresh_token <<< "$leaves")")" invalid_grant
curl -fsS "$realm/protocol/openid-connect/revoke" "${client[@]}" --data-urlencode "token=$(jq -r .refresh_token <<< "$offline")"
check 'an offline token can be taken back' has "$(refresh "$(jq -r .refresh_token <<< "$offline")")" invalid_grant
curl -fsS "$realm/protocol/openid-connect/revoke" "${client[@]}" --data-urlencode "token=$access"
check 'an access token can be taken back' same "$(lives "$access")" 401
stop_hemlock

echo 'Keycloak goes on beside it'
start_keycloak
further=$(refresh "$(jq -r .refresh_token <<< "$both")")
check 'the same refresh token gets new tokens at Keycloak' has "$further" access_token
sleep 3
stop_keycloak
migrate || { sed -n 1,20p "$work/migrate.log"; exit 1; }
check 'sign-ins alone do not stand in the way' has "$(< "$work/migrate.log")" 'copied the realm'
start_hemlock
check 'the session that ended at Hemlock stays ended' has "$(refresh "$(jq -r .refresh_token <<< "$leaves")")" invalid_grant
check 'its cookie too' has "$(authorize "$work/leaves.jar" -d scope=openid)" '<form'
check 'the offline token stays taken back' has "$(refresh "$(jq -r .refresh_token <<< "$offline")")" invalid_grant
check 'the access token stays taken back' same "$(lives "$access")" 401
check 'the newest refresh token of Hemlock goes on' has "$(refresh "$(jq -r .refresh_token <<< "$newest")")" access_token
for own in stays renewed newest; do check "the refresh token $own was used at Hemlock and stays used" has "$(refresh "$(jq -r .refresh_token <<< "${!own}")")" invalid_grant; done
check 'the newest refresh token of Keycloak goes on' has "$(refresh "$(jq -r .refresh_token <<< "$further")")" access_token
for own in both beside further; do check "the refresh token $own is no longer good" has "$(refresh "$(jq -r .refresh_token <<< "${!own}")")" invalid_grant; done
check 'the others go on' has "$(refresh "$(jq -r .refresh_token <<< "$ada")")" access_token

echo 'A copy while Hemlock runs'
psql -c "UPDATE kc.user_entity SET last_name = 'Byron' WHERE username = 'ada'"
migrate || { sed -n 1,20p "$work/migrate.log"; exit 1; }
tokens=$(trade "$(code_of <<< "$(authorize "$work/ada.jar" --data-urlencode 'scope=openid profile')")")
check 'the browser of ada is still signed in, without a restart' has "$tokens" access_token
check 'her new name shows at once' same "$(curl -sS -H "Authorization: Bearer $(jq -r .access_token <<< "$tokens")" "$realm/protocol/openid-connect/userinfo" | jq -r .family_name)" Byron

echo 'A change at Hemlock'
token=$(curl -fsS "$base/realms/master/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=password -d username=admin -d password=admin | jq -r .access_token)
bob=$(curl -fsS -H "Authorization: Bearer $token" "$base/admin/realms/clinic/users?username=bob" | jq -r '.[0].id')
curl -fsS -X PUT -H "Authorization: Bearer $token" -H 'Content-Type: application/json' -d '{"type": "password", "value": "Bob-password-2"}' "$base/admin/realms/clinic/users/$bob/reset-password"
stop_hemlock
if migrate; then check 'a changed password stands in the way' false; fi
check 'the message names the realm and the user' has "$(< "$work/migrate.log")" "the realm 'clinic': 1 users were changed (bob)"
check 'the message names the way out' has "$(< "$work/migrate.log")" '--override'
migrate --override --realm clinic || { sed -n 1,20p "$work/migrate.log"; exit 1; }
start_hemlock
check 'the password of Keycloak is back' has "$(password bob Bob-password-1)" 'not fully set up'
stop_hemlock

finished=yes
echo "$passed checks passed, $failed failed"
[ "$failed" = 0 ]
