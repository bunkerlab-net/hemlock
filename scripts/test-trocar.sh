#!/bin/sh
# Runs the LDAP client against OpenLDAP: over plain LDAP, StartTLS and LDAPS, and once against a
# frozen server. Needs Docker and OpenSSL.
#
# OPENLDAP_CONTAINER names a running container of the image below to use, as CI does. Without it, the
# script starts one and removes it again. Arguments go to `blood test`.
set -eu
cd "$(dirname "$0")/.."

image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
work="$(mktemp -d)"
own=
cleanup() {
    rm -rf "$work"
    if [ -n "$own" ]; then
        # A paused container cannot be removed on every Docker version.
        docker unpause "$own" > /dev/null 2>&1 || true
        docker rm --force "$own" > /dev/null 2>&1 || true
    fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# A certificate authority and a server certificate that is valid for `localhost` only. The image has no
# OpenSSL.
certify() {
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=Graft test CA" \
        -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" \
        -keyout "$work/ca.key" -out "$work/ca.pem"
    openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" \
        -keyout "$work/server.key" -out "$work/server.csr"
    printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
        'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:localhost' > "$work/server.ext"
    openssl x509 -req -days 2 -in "$work/server.csr" -CA "$work/ca.pem" -CAkey "$work/ca.key" \
        -set_serial 2 -extfile "$work/server.ext" -out "$work/server.pem"
}
if ! certify 2> "$work/log"; then
    cat "$work/log" >&2
    exit 1
fi

container="${OPENLDAP_CONTAINER:-}"
if [ -z "$container" ]; then
    # The container's own time limit removes it if this script is killed.
    own="$(docker run --detach --rm --init --publish 127.0.0.1::389 --publish 127.0.0.1::636 --entrypoint sleep "$image" 900)"
    container="$own"
fi
for file in ca.pem server.pem server.key; do docker cp --quiet "$work/$file" "$container:/srv/$file"; done
docker cp --quiet scripts/openldap.sh "$container:/openldap.sh"
docker exec --detach "$container" sh -c 'sh /openldap.sh > /openldap.log 2>&1'

tries=0
until docker exec "$container" bash -c ': < /dev/tcp/127.0.0.1/636' 2> /dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -gt 120 ]; then
        echo "OpenLDAP did not start" >&2
        docker exec "$container" cat /openldap.log >&2 || true
        exit 1
    fi
    sleep 0.5
done

# A container of CI also listens on IPv6, which is a second line.
HEMLOCK_TEST_LDAP_PORT="$(docker port "$container" 389/tcp | sed -n '1s/.*://p')"
HEMLOCK_TEST_LDAPS_PORT="$(docker port "$container" 636/tcp | sed -n '1s/.*://p')"
HEMLOCK_TEST_LDAP_CA="$work/ca.pem"
# Blood would otherwise repeat the verdict of a run without a server.
BLOOD_NO_VERDICT_CACHE=1
export HEMLOCK_TEST_LDAP_PORT HEMLOCK_TEST_LDAPS_PORT HEMLOCK_TEST_LDAP_CA BLOOD_NO_VERDICT_CACHE
echo "Testing on OpenLDAP, ports $HEMLOCK_TEST_LDAP_PORT and $HEMLOCK_TEST_LDAPS_PORT"

timeout 300 blood test packages/trocar --skip-tag frozen "$@"

# The kernel still accepts connections for a paused server, but nobody answers them.
docker pause "$container" > /dev/null
HEMLOCK_TEST_LDAP_FROZEN=1 timeout 120 blood test packages/trocar -k "frozen OpenLDAP"
docker unpause "$container" > /dev/null
