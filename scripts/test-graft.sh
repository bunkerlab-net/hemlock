#!/bin/sh
# Runs the LDAP client against OpenLDAP: over plain LDAP, StartTLS and LDAPS, and once against a
# frozen server. Needs Docker.
#
# OPENLDAP_CONTAINER names a running Alpine container to use, as CI does. Without it, the script
# starts one and removes it again. Arguments go to `blood test`.
set -eu
cd "$(dirname "$0")/.."

ca="$(mktemp)"
own=
cleanup() {
    rm -f "$ca"
    if [ -n "$own" ]; then
        # A paused container cannot be removed on every Docker version.
        docker unpause "$own" > /dev/null 2>&1 || true
        docker rm --force "$own" > /dev/null 2>&1 || true
    fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

container="${OPENLDAP_CONTAINER:-}"
if [ -z "$container" ]; then
    # The container's own time limit removes it if this script is killed.
    own="$(docker run --detach --rm --init --publish 127.0.0.1::389 --publish 127.0.0.1::636 docker.io/alpine:3 sleep 900)"
    container="$own"
fi
docker cp --quiet scripts/openldap.sh "$container:/openldap.sh"
docker exec --detach "$container" sh -c 'sh /openldap.sh > /openldap.log 2>&1'

tries=0
until docker exec "$container" nc -z 127.0.0.1 636 2> /dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -gt 120 ]; then
        echo "OpenLDAP did not start" >&2
        docker exec "$container" cat /openldap.log >&2 || true
        exit 1
    fi
    sleep 0.5
done
docker exec "$container" cat /srv/ca.pem > "$ca"

# A container of CI also listens on IPv6, which is a second line.
HEMLOCK_TEST_LDAP_PORT="$(docker port "$container" 389/tcp | sed -n '1s/.*://p')"
HEMLOCK_TEST_LDAPS_PORT="$(docker port "$container" 636/tcp | sed -n '1s/.*://p')"
HEMLOCK_TEST_LDAP_CA="$ca"
# Blood would otherwise repeat the verdict of a run without a server.
BLOOD_NO_VERDICT_CACHE=1
export HEMLOCK_TEST_LDAP_PORT HEMLOCK_TEST_LDAPS_PORT HEMLOCK_TEST_LDAP_CA BLOOD_NO_VERDICT_CACHE
echo "Testing on OpenLDAP, ports $HEMLOCK_TEST_LDAP_PORT and $HEMLOCK_TEST_LDAPS_PORT"

timeout 300 blood test packages/graft "$@"

# The kernel still accepts connections for a paused server, but nobody answers them.
docker pause "$container" > /dev/null
HEMLOCK_TEST_LDAP_FROZEN=1 timeout 120 blood test packages/graft -k "frozen OpenLDAP"
docker unpause "$container" > /dev/null
