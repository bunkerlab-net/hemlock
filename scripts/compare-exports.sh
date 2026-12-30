#!/usr/bin/env bash
# Exchanges a realm with users between Hemlock and Keycloak 26.8.4 through files, once for each layout. Each file goes
# into both programs, and what they export afterwards has to be the same. Then the script measures exports and imports
# with many users, on SQLite and on PostgreSQL 19.
#
# Usage: scripts/compare-exports.sh [NUMBER OF USERS]
#
# target/hemlock has to be there: scripts/heavy.sh blood build hemlock.main --release -o target/hemlock
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
many=${1:-10000}
work=$PWD/.tmp/exports
if [ -d "$work" ]; then rm -r "$work"; fi
mkdir -p "$work"
containers=()
# shellcheck disable=SC2329 # The trap below calls it.
cleanup() { for own in "${containers[@]}"; do docker rm -f "$own" > /dev/null 2>&1 || true; done; }
trap cleanup EXIT

hemlock() { HEMLOCK_DB_URL=sqlite:$work/$1.sqlite target/hemlock "${@:2}" 2>> "$work/hemlock.log"; }

# A realm with something of each kind. $1 is the number of users.
seed() {
    jq -n --argjson count "$1" '{
        realm: "trade", enabled: true, displayName: "Trade é", attributes: {color: "red"}, accessTokenLifespan: 77, passwordPolicy: "length(3)",
        roles: {realm: [{name: "reader"}, {name: "writer", composite: true, composites: {realm: ["reader"]}}], client: {shop: [{name: "buyer"}]}},
        groups: [{name: "staff", attributes: {floor: ["1"]}, realmRoles: ["reader"], subGroups: [{name: "night", clientRoles: {shop: ["buyer"]}}]}],
        clients: [{clientId: "shop", secret: "shop-secret", redirectUris: ["http://localhost/*"], serviceAccountsEnabled: true}, {clientId: "page", publicClient: true}],
        clientScopes: [{name: "extra", protocol: "openid-connect", description: "More"}],
        identityProviders: [{alias: "other", providerId: "oidc", enabled: true, config: {clientId: "a", clientSecret: "b", authorizationUrl: "https://other.example/a", tokenUrl: "https://other.example/t"}}],
        users: [range($count) | {
            username: "user\(.)", enabled: true, email: "user\(.)@example.org", firstName: "User", lastName: "\(.)", attributes: {team: ["a", "b"]},
            realmRoles: ["reader"], clientRoles: {shop: ["buyer"]}, groups: ["/staff/night"], requiredActions: ["UPDATE_PROFILE"],
            credentials: [{type: "password", hashIterations: 1, algorithm: "pbkdf2-sha256", salt: "c2FsdHNhbHRzYWx0c2FsdA==", hashedSaltedValue: "aGFzaGhhc2hoYXNoaGFzaGhhc2hoYXNoaGFzaGhhc2g="}
                | {type, secretData: ({value: .hashedSaltedValue, salt, additionalParameters: {}} | tojson), credentialData: ({hashIterations, algorithm, additionalParameters: {}} | tojson)}]
        }]
    }'
}

# The realm and the users of an export in one text that does not depend on the order in lists. An import makes a secret
# for each of the two clients of the realm itself that have none, so those are masked.
flat() {
    if [ -d "$1" ]; then
        jq -s '(map(select(.clients))[0]) + {users: (map(.users // []) | add)}' "$1"/trade-*.json
    else jq 'if type == "array" then map(select(.realm == "trade"))[0] else . end' "$1"; fi |
        jq -S 'del(.keycloakVersion)
            | (.clients[] | select(.bearerOnly) | .secret | select(.)) = "SECRET"
            | (.clients[] | select(.bearerOnly) | .attributes["client.secret.creation.time"] | select(.)) = "TIME"
            | walk(if type == "array" then sort_by(tojson) else . end)'
}

# Compares two exports in $work. $1 tells what they are.
differences=0
compare() {
    local count
    count=$(diff <(flat "$work/$2") <(flat "$work/$3") | tee "$work/$2.diff" | grep -c '^[<>]' || true)
    printf '  %-13s %-60s %s different lines\n' "$layout" "$1" "$count"
    differences=$((differences + count))
}

echo 'Exchange with Keycloak:'
seed 120 > "$work/seed.json"
hemlock first import --file "$work/seed.json"
keycloak=$(docker run -d --rm --memory 1500m --entrypoint sleep "$image" 3600)
containers+=("$keycloak")
kc() { docker exec "$keycloak" /opt/keycloak/bin/kc.sh "$@" >> "$work/keycloak.log" 2>&1; }
for layout in file same_file different_files realm_file; do
    if [ "$layout" = file ]; then option=--file end=.json how=(); else option=--dir end='' how=(--users "$layout" --users-per-file 50); fi
    ours=$layout-ours$end theirs=$layout-theirs$end
    hemlock first export --realm trade "$option" "$work/$ours" "${how[@]}"
    docker cp --quiet "$work/$ours" "$keycloak:/tmp/$ours"
    # The files belong to another user and are for their owner alone.
    docker exec -u 0 "$keycloak" chmod -R a+rX "/tmp/$ours"
    kc import "$option" "/tmp/$ours"
    kc export --realm trade "$option" "/tmp/$theirs" "${how[@]}"
    docker cp --quiet "$keycloak:/tmp/$theirs" "$work/$theirs"
    for from in ours theirs; do
        hemlock "$layout-$from" import "$option" "$work/$layout-$from$end"
        hemlock "$layout-$from" export --realm trade "$option" "$work/$layout-$from-again$end" "${how[@]}"
    done
    compare 'our export, imported by Keycloak and by Hemlock:' "$theirs" "$layout-ours-again$end"
    compare 'export of Keycloak, imported by Hemlock:' "$theirs" "$layout-theirs-again$end"
done
hemlock first export --realm trade --dir "$work/skip" --users skip
test "$(ls "$work/skip")" = trade-realm.json && test "$(jq '.users // [] | length' "$work/skip/trade-realm.json")" = 0
echo '  skip: no users'
docker rm -f "$keycloak" > /dev/null

echo "With $many users:"
seed "$many" > "$work/many.json"
postgres=$(docker run -d --rm -e POSTGRES_USER=hemlock -e POSTGRES_PASSWORD=compare -p 127.0.0.1::5432 docker.io/postgres:19-alpine)
containers+=("$postgres")
# The image starts a temporary server first, which only listens on its Unix socket.
for _ in $(seq 120); do if docker exec "$postgres" pg_isready -q -h 127.0.0.1 -U hemlock; then break; fi; sleep 0.5; done
address=$(docker port "$postgres" 5432/tcp | sed -n 1p)

# Runs our program with the arguments after $1, and prints the time and the most memory it had.
measure() {
    local label=$1 begin pid peak=0 now; shift
    begin=$(date +%s%N)
    target/hemlock "$@" 2>> "$work/hemlock.log" &
    pid=$!
    while kill -0 "$pid" 2> /dev/null; do
        now=$(sed -n 's/VmHWM:[^0-9]*\([0-9]*\).*/\1/p' "/proc/$pid/status" 2> /dev/null || true)
        if [ -n "$now" ] && [ "$now" -gt "$peak" ]; then peak=$now; fi
        sleep 0.02
    done
    wait "$pid"
    printf '  %-40s %5s MB %6s ms\n' "$label" $((peak / 1024)) $((($(date +%s%N) - begin) / 1000000))
}
for kind in sqlite postgres; do
    if [ "$kind" = sqlite ]; then export HEMLOCK_DB_URL=sqlite:$work/many.sqlite; else export HEMLOCK_DB_URL=postgres://hemlock:compare@$address/hemlock; fi
    measure "$kind: import, one file" import --file "$work/many.json"
    measure "$kind: export, one file" export --realm trade --file "$work/$kind.json"
    measure "$kind: export, 1000 users per file" export --realm trade --dir "$work/$kind" --users different_files --users-per-file 1000
    measure "$kind: import, 1000 users per file" import --dir "$work/$kind"
    # The client `shop` has a service account, which is a user too.
    test "$(jq -s 'map(.users // [] | length) | add' "$work/$kind"/trade-*.json)" = $((many + 1))
done
echo "different lines: $differences"
[ "$differences" = 0 ]
