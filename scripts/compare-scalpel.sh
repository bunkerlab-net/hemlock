#!/usr/bin/env bash
# Runs the commands of scripts/scalpel-walk.sh with kcadm.sh and kcreg.sh of Keycloak 26.8.4 against that server, and
# with `hemlock admin` and `hemlock registration` against ours, and compares exit codes, output and messages. The same
# containers then exchange realms through files in both layouts, in both directions.
#
# Usage: scripts/compare-scalpel.sh [FOLDER]
#
# target/hemlock has to be there: scripts/heavy.sh blood build hemlock.main -o target/hemlock
# The results stay in FOLDER, by default .tmp/scalpel.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
work=$PWD/${1:-.tmp/scalpel}
mkdir -p "$work"
for old in "$work"/theirs "$work"/ours; do if [ -d "$old" ]; then rm -r "$old"; fi; done
mkdir "$work/theirs" "$work/ours"
features=() management=0 enabled=false switches=
if [[ ${SCALPEL_V2:-} == 1 ]]; then
    features=("--features=client-admin-api:v2,openapi" --openapi-enabled=true)
    enabled=true switches=client-admin-api:v2,openapi
    management=${SCALPEL_MANAGEMENT_PORT:-19091}
fi
export USER_NAME=admin USER_PASSWORD=admin
container='' server=''

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    if [ -n "$server" ]; then kill -KILL "$server" 2> /dev/null || true; fi
    if [ -n "$container" ]; then docker rm -f "$container" > /dev/null 2>&1 || true; fi
}
trap cleanup EXIT

container=$(docker run -d --rm --memory 1500m -e KC_BOOTSTRAP_ADMIN_USERNAME=$USER_NAME -e KC_BOOTSTRAP_ADMIN_PASSWORD=$USER_PASSWORD \
    "$image" start --db=dev-file --http-enabled=true --hostname-strict=false "${features[@]}")
database=$work/walk.sqlite
for own in "$database" "$database-wal" "$database-shm"; do if [ -e "$own" ]; then rm "$own"; fi; done
HEMLOCK_DB_URL=sqlite:$database HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=$management \
    HEMLOCK_FEATURES="$switches" HEMLOCK_OPENAPI_ENABLED="$enabled" \
    HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=$USER_NAME HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=$USER_PASSWORD \
    target/hemlock start 2> "$work/hemlock.log" &
server=$!
for _ in $(seq 200); do
    port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$work/hemlock.log" | sed -n 1p)
    if [ -n "$port" ] && curl -fs -m 2 -o /dev/null "http://localhost:$port/realms/master"; then break; fi
    sleep 0.1
done

ADMIN="$PWD/target/hemlock admin" REGISTRATION="$PWD/target/hemlock registration" SERVER=http://localhost:$port OPENAPI=http://localhost:$management/openapi OUT=$work/ours bash scripts/scalpel-walk.sh

for _ in $(seq 180); do
    if docker exec "$container" bash -c ': < /dev/tcp/localhost/8080' 2> /dev/null; then break; fi
    sleep 1
done
docker cp --quiet scripts/scalpel-walk.sh "$container:/tmp/walk.sh"
docker exec -e USER_NAME -e USER_PASSWORD -e SCALPEL_V2 -e OPENAPI=http://localhost:9000/openapi -e ADMIN=/opt/keycloak/bin/kcadm.sh -e REGISTRATION=/opt/keycloak/bin/kcreg.sh \
    -e SERVER=http://localhost:8080 -e OUT=/tmp/out "$container" bash -c 'mkdir /tmp/out && bash /tmp/walk.sh'
docker cp --quiet "$container:/tmp/out/." "$work/theirs"

# What is different each time gets a name in its place.
mask() {
    sed -E -e "s#http://localhost:($port|8080)#SERVER#g" -e 's/kcadm\.sh/hemlock admin/g; s/kcreg\.sh/hemlock registration/g' \
        -e 's/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/ID/g' -e 's/eyJ[A-Za-z0-9_.-]+/TOKEN/g' \
        -e "s#http://localhost:($management|9000)/openapi#OPENAPI#g" -e 's/("(createdTimestamp|updatedTimestamp)" ?: ?)[0-9]+/\1TIME/g' \
        -e 's/("(secret|client_secret)" ?: ?")[^"]+/\1SECRET/g' -e 's/("(client_id_issued_at|client\.secret\.creation\.time)" ?: ?"?)[0-9]+/\1TIME/g' \
        -e 's/timeToExpiry: [0-9]+s/timeToExpiry: SECONDS/' -e 's#/tmp/tmp\.[A-Za-z0-9]+#FOLDER#g' "$1"
}

same=0 accepted=0 different=0
: > "$work/differences.txt"
for name in "$work"/theirs/*.name; do
    step=$(basename "$name" .name)
    IFS='|' read -r kind reason command < "$name"
    found=
    if ! cmp -s "$work/theirs/$step.code" "$work/ours/$step.code"; then found="exit code $(tr -d '\n' < "$work/theirs/$step.code") -> $(tr -d '\n' < "$work/ours/$step.code")"$'\n'; fi
    for stream in out err; do
        if [ "$kind" = help ]; then
            theirs=$(wc -c < "$work/theirs/$step.$stream") ours=$(wc -c < "$work/ours/$step.$stream")
            if [ $((theirs > 0)) != $((ours > 0)) ]; then found+="$stream: $theirs -> $ours bytes"$'\n'; fi
        elif [ "$kind" = unordered ]; then
            found+=$(diff <(mask "$work/theirs/$step.$stream" | tr -s ' ,"[]{}' '\n' | sort) <(mask "$work/ours/$step.$stream" | tr -s ' ,"[]{}' '\n' | sort) | sed "s/^/$stream: /" || true)
        else found+=$(diff <(mask "$work/theirs/$step.$stream") <(mask "$work/ours/$step.$stream") | sed "s/^/$stream: /" || true); fi
    done
    if [ -z "$found" ]; then same=$((same + 1)); continue; fi
    if [ "$kind" = code ] || { [ "$kind" = text ] && [[ $found != *'exit code'* ]]; }; then accepted=$((accepted + 1)); command="$command   ACCEPTED: $reason"; else different=$((different + 1)); fi
    printf '## %s %s\n%s\n' "$step" "$command" "$found" >> "$work/differences.txt"
done
echo "commands: $((same + accepted + different)), the same: $same, accepted: $accepted, different: $different (see $work/differences.txt)"
[ "$different" = 0 ]
