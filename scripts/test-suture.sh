#!/bin/sh
# Checks `suture` against a real Keycloak with the import files of keycloak-config-cli.
#
# Usage: scripts/test-suture.sh [CASE...]   (default: every file in packages/suture/acceptance/cases)
#
# KCC_CHECKOUT  a checkout of keycloak-config-cli 6.6.0 (required)
# KEYCLOAK_URL  a server to use instead of starting one; its realms named in the cases are deleted
# KEYCLOAK_USER, KEYCLOAK_PASSWORD  its administrator
# ASSAY_TOOL    the command to check instead of our build, for example "target/hemlock apply"
# ASSAY_RECORD  set to 1 to store what the realms show instead of comparing it
# ASSAY_ONCE    set to 1 to import each file once, for example with a slow tool
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
files=${KCC_CHECKOUT:?set KCC_CHECKOUT to a checkout of keycloak-config-cli 6.6.0}
files=$(cd "$files" && pwd)
work=$root/target/suture-assay
container=suture-assay-$$
KEYCLOAK_USER=${KEYCLOAK_USER:-admin}
KEYCLOAK_PASSWORD=${KEYCLOAK_PASSWORD:-assay-$$-secret}

# `suture` is a library, so the runner is built in a workspace of its own.
mkdir -p "$work/packages"
rsync -a --delete "$root/packages/suture/" "$work/packages/suture/"
rsync -a --delete "$root/packages/suture/acceptance/" "$work/packages/assay/"
cat >"$work/workspace.blood" <<EOF
Workspace {
    members: ["packages/*"]
    $(grep 'toolchain:' "$root/workspace.blood")
    grants: [
        Grant { via: ["http", "schedule"], caps: [.Clock] }
        Grant { via: ["http", "tls"], caps: [.Fs] }
        Grant { via: ["http", "tls.io"], caps: [.Fs, .Net] }
    ]
}
EOF
[ -f "$work/package.lock" ] || cp "$root/package.lock" "$work/"
(cd "$work" && blood pkg lock && blood build assay.main -o assay)

server=
cleanup() {
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; fi
    if [ -z "${given_url:-}" ]; then docker rm -f "$container" >/dev/null 2>&1 || true; fi
}
given_url=${KEYCLOAK_URL:-}
trap cleanup EXIT
trap 'exit 1' INT TERM

if [ -z "$given_url" ]; then
    port=${ASSAY_KEYCLOAK_PORT:-18480}
    docker run -d --name "$container" --memory 1g -p "127.0.0.1:$port:8080" \
        -e KC_BOOTSTRAP_ADMIN_USERNAME="$KEYCLOAK_USER" -e KC_BOOTSTRAP_ADMIN_PASSWORD="$KEYCLOAK_PASSWORD" \
        quay.io/keycloak/keycloak:26.8.4 start-dev \
        --features admin-fine-grained-authz,client-policies,client-secret-rotation,organization >/dev/null
    KEYCLOAK_URL=http://127.0.0.1:$port
    tries=0
    until curl -sf -o /dev/null "$KEYCLOAK_URL/realms/master"; do
        tries=$((tries + 1))
        if [ "$tries" -ge 120 ]; then
            echo "Keycloak did not start" >&2
            docker logs "$container" >&2
            exit 1
        fi
        sleep 1
    done
fi

export KEYCLOAK_URL KEYCLOAK_USER KEYCLOAK_PASSWORD
export ASSAY_FILES="$files"
export ASSAY_SCRATCH="$work/realm.json"
export ASSAY_ONCE="${ASSAY_ONCE:-}"
export ASSAY_TOOL="${ASSAY_TOOL:-}"
export ASSAY_ORIGINAL="docker run --rm --network host --memory 1g -e KEYCLOAK_PASSWORD -v $files:$files:ro -w $files docker.io/adorsys/keycloak-config-cli:6.6.0-26.8.1"

# The cases that download files name this port.
ASSAY_PORT=18481 "$work/assay" serve "$files/src/test/resources/import-files" &
server=$!

if [ "$#" -eq 0 ]; then set -- "$root"/packages/suture/acceptance/cases/*.yaml; fi
mode=rounds
if [ "${ASSAY_RECORD:-}" = 1 ]; then mode=record; fi
timeout "${ASSAY_TIMEOUT:-3000}" "$work/assay" "$mode" "$@"
