#!/usr/bin/env bash
# Logs in, pushes and pulls with `docker` at a real registry whose settings come from a realm of Hemlock, and checks
# who is refused. `docker` gets a configuration of its own, so nobody's logins are read or changed.
#
# Usage: scripts/test-registry.sh. It needs Docker, curl and jq.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
if [ "${1:-}" != --built ]; then
    mkdir -p target
    scripts/heavy.sh blood build hemlock.main -o target/hemlock
    exec timeout 240 bash scripts/test-registry.sh --built
fi
image=docker.io/library/registry:2@sha256:a3d8aaa63ed8681a604f1dea0aa03f100d5895b6a58ace528858a7b332415373
mkdir -p .tmp
work=$(mktemp -d "$PWD/.tmp/registry.XXXXXXXX")
containers=() images=()
server='' line=''

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    status=$?
    trap - EXIT
    if [ "$status" -ne 0 ]; then
        echo "The check failed${line:+ at line $line}." >&2
        for own in "$work"/*.said "$work/log"; do if [ -f "$own" ]; then tail -n 5 "$own" >&2; fi; done
    fi
    if [ -f "$work/containers" ]; then mapfile -t containers < "$work/containers"; fi
    if [ ${#containers[@]} -gt 0 ]; then docker rm -f "${containers[@]}" > /dev/null 2>&1 || true; fi
    if [ ${#images[@]} -gt 0 ]; then docker image rm -f "${images[@]}" > /dev/null 2>&1 || true; fi
    if [ -n "$server" ]; then kill "$server" 2> /dev/null || true; wait "$server" || true; fi
    rm -rf "$work"
    exit "$status"
}
trap cleanup EXIT
trap 'line=$LINENO' ERR
trap 'exit 130' INT TERM

export HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_FEATURES=docker
export HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=admin
# The file has to be there before anybody reads it.
: > "$work/log"
timeout 230 target/hemlock start 2> "$work/log" &
server=$!
for _ in $(seq 100); do
    port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$work/log")
    base=http://127.0.0.1:$port
    if [ -n "$port" ] && curl -m 2 -fs -o /dev/null "$base/realms/master"; then break; fi
    sleep 0.1
done

token=$(curl -fsS -d grant_type=password -d client_id=admin-cli -d username=admin -d password=admin "$base/realms/master/protocol/openid-connect/token" | jq -er .access_token)
api() { curl -fsS -H "Authorization: Bearer $token" "$@"; }
api -H 'Content-Type: application/json' -d '{
    "realm":"harbor","enabled":true,"sslRequired":"none",
    "clients":[{"clientId":"dock","protocol":"docker-v2"},{"clientId":"bare","protocol":"docker-v2","protocolMappers":[]}],
    "users":[{"username":"ann","enabled":true,"email":"ann@example.org","firstName":"Ann","lastName":"Lee","credentials":[{"type":"password","value":"right"}]}]}' "$base/admin/realms"

# file CLIENT FORMAT. An installation file of a client.
file() {
    local id
    id=$(api "$base/admin/realms/harbor/clients?clientId=$1" | jq -er '.[0].id')
    api "$base/admin/realms/harbor/clients/$id/installation/providers/$2"
}

# The registry checks tokens with the certificate of the realm.
{
    echo '-----BEGIN CERTIFICATE-----'
    curl -fsS "$base/realms/harbor/protocol/openid-connect/certs" | jq -er '.keys[] | select(.alg == "RS256") | .x5c[0]' | fold -w 64
    echo '-----END CERTIFICATE-----'
} > "$work/realm.pem"
printf 'version: 0.1\nstorage:\n  filesystem:\n    rootdirectory: /var/lib/registry\nhttp:\n  addr: :5000\n' > "$work/plain.yml"
{
    cat "$work/plain.yml"
    file dock docker-v2-registry-config-file
    echo '    rootcertbundle: /realm.pem'
} > "$work/dock.yml"
file bare docker-v2-variable-override > "$work/bare.env"

# registry SETTINGS [OPTIONS of docker run]. Prints its address once it asks for a token.
registry() {
    local own place settings=$1
    shift
    own=$(docker run --rm -d --memory 256m -p 127.0.0.1::5000 -v "$settings:/etc/docker/registry/config.yml:ro" -v "$work/realm.pem:/realm.pem:ro" "$@" \
        --entrypoint timeout "$image" 220 registry serve /etc/docker/registry/config.yml)
    echo "$own" >> "$work/containers"
    place=$(docker port "$own" 5000)
    for _ in $(seq 100); do
        if [ "$(curl -m 2 -s -o /dev/null -w '%{http_code}' "http://$place/v2/")" = 401 ]; then echo "$place"; return; fi
        sleep 0.1
    done
    docker logs "$own" > "$work/registry.said" 2>&1
    return 1
}
dock=$(registry "$work/dock.yml")
# The other file has options for the command line.
options=()
eval "options=($(sed 's/ \\$//' "$work/bare.env" | tr '\n' ' '))"
bare=$(registry "$work/plain.yml" "${options[@]}" -e REGISTRY_AUTH_TOKEN_ROOTCERTBUNDLE=/realm.pem)

# One login that means nothing keeps `docker` from looking for a password store of this machine.
mkdir "$work/docker"
echo '{"auths":{"nowhere.invalid":{}}}' > "$work/docker/config.json"
own() { docker --config "$work/docker" "$@"; }
login() { printf '%s' "$3" | own login --username "$2" --password-stdin "$1" > "$work/login.said" 2>&1; }

# refused WORDS COMMAND... It has to fail, and to say this.
refused() {
    local words=$1
    shift
    if "$@" > "$work/refused.said" 2>&1; then echo "'$*' worked" >&2; return 1; fi
    if ! grep -qiE "$words" "$work/refused.said" "$work/login.said"; then echo "'$*' did not say '$words'" >&2; return 1; fi
}

echo "hello from $$" > "$work/hello"
images=("$dock/team/hello:1" "$bare/team/hello:1")
tar -C "$work" -c hello | docker import - "${images[0]}" > /dev/null
docker tag "${images[0]}" "${images[1]}"

refused 'no basic auth|denied|unauthorized|authorization failed|400' own push "${images[0]}"
refused 'Invalid username or password' login "$dock" ann wrong
refused 'Invalid username or password' login "$dock" nobody right
echo 'ok: refused without a login, with a wrong password and with a wrong name'

login "$dock" ann right
own push "${images[0]}" > "$work/push.said" 2>&1
sum=$(docker image inspect --format '{{index .RootFS.Layers 0}}' "${images[0]}")
docker image rm -f "${images[@]}" > /dev/null
own pull "${images[0]}" > "$work/pull.said" 2>&1
[ "$(docker image inspect --format '{{index .RootFS.Layers 0}}' "${images[0]}")" = "$sum" ]
echo 'ok: login, push and pull with the right password'

# Without the mapper, the token is good and allows nothing.
docker tag "${images[0]}" "${images[1]}"
login "$bare" ann right
refused 'denied|unauthorized|insufficient' own push "${images[1]}"
echo 'ok: refused without the mapper'

id=$(api "$base/admin/realms/harbor/users?username=ann" | jq -er '.[0].id')
api -X PUT -H 'Content-Type: application/json' -d '{"enabled":false}' "$base/admin/realms/harbor/users/$id"
refused 'denied|unauthorized|Invalid username or password' own pull "${images[0]}"
echo 'ok: refused once the user is off'
