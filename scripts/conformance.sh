#!/usr/bin/env bash
# Compares a server with Keycloak 26.8.4, which runs in a container that this script starts and removes. Both
# take users from the same OpenLDAP in another container.
#
# Usage: scripts/conformance.sh [hemlock | keycloak | URL] [options of assay]
#
#   hemlock   Build this tree and judge its server. This is the default.
#   keycloak  Judge a second Keycloak, which must show no difference. It checks the tool itself.
#   URL       Judge a server that already runs. The tool deletes and creates its realm "assay".
#
# Options go to the tool, for example --only "device flow", --reference-only or --json FILE.
# Use `--only AuthZEN` to turn on that experimental feature on both servers.
# ASSAY_ADMIN_USER and ASSAY_ADMIN_PASSWORD name the administrator on both servers, by default
# admin and admin.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
ldap_image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
candidate=hemlock
if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then
    candidate=$1
    shift
fi
case " $* " in *" --reference-only "*) candidate=none ;; esac
feature_flags=()
case " $* " in
    *" --only AuthZEN "*) feature_flags=(--features=authzen); export HEMLOCK_FEATURES=authzen ;;
esac

cd "$(dirname "$0")/.."
export ASSAY_ADMIN_USER=${ASSAY_ADMIN_USER:-admin} ASSAY_ADMIN_PASSWORD=${ASSAY_ADMIN_PASSWORD:-admin}
work=$(mktemp -d)
containers=()
server=

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    if [ -n "$server" ]; then kill -KILL "$server" 2>/dev/null || true; fi
    if [ ${#containers[@]} -gt 0 ]; then docker rm -f "${containers[@]}" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

start_keycloak() {
    containers+=("$(docker run -d --rm --memory 1g -p 127.0.0.1::8080 \
        -e KC_SPI_X509CERT_LOOKUP__PROVIDER=rfc9440 -e KC_BOOTSTRAP_ADMIN_USERNAME="$ASSAY_ADMIN_USER" -e KC_BOOTSTRAP_ADMIN_PASSWORD="$ASSAY_ADMIN_PASSWORD" \
        "$image" start --db=dev-file --http-enabled=true --hostname-strict=false --hostname-debug=true "${feature_flags[@]}")")
}

# Prints the base URL of a container once Keycloak answers in it.
await_keycloak() {
    local url
    url=http://$(docker port "$1" 8080)
    for _ in $(seq 180); do
        if curl -fs -m 2 -o /dev/null "$url/realms/master"; then
            echo "$url"
            return
        fi
        sleep 1
    done
    echo "Keycloak did not start:" >&2
    docker logs --tail 30 "$1" >&2
    return 1
}

# Both servers need the same address, so this is the one of the container and no published port.
start_directory() {
    local ldap
    ldap=$(docker run -d --rm --memory 512m --entrypoint sleep "$ldap_image" 7200)
    containers+=("$ldap")
    docker cp --quiet scripts/openldap-people.sh "$ldap:/people.sh"
    docker exec -d "$ldap" sh -c "sh /people.sh 30 > /people.log 2>&1"
    directory=ldap://$(docker inspect --format '{{.NetworkSettings.Networks.bridge.IPAddress}}' "$ldap")
    for _ in $(seq 120); do
        if docker exec "$ldap" bash -c ': < /dev/tcp/127.0.0.1/389' 2> /dev/null; then return; fi
        sleep 0.5
    done
    echo "OpenLDAP did not start:" >&2
    docker exec "$ldap" cat /people.log >&2
    return 1
}

start_hemlock() {
    # The port is not known yet, so the server takes its URL from the request, as Keycloak does here.
    # Both servers take the certificate of a client from the header Client-Cert.
    HEMLOCK_SPI_X509CERT_LOOKUP__PROVIDER=rfc9440 HEMLOCK_PROXY_HEADERS=xforwarded HEMLOCK_PROXY_TRUSTED_ADDRESSES=127.0.0.1 \
        HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_HOSTNAME_DEBUG=true \
        HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=$ASSAY_ADMIN_USER HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=$ASSAY_ADMIN_PASSWORD \
        env -u HEMLOCK_KEYCLOAK_SRC -u HEMLOCK_TEST_PG_URL target/hemlock start 2>"$work/hemlock.log" &
    server=$!
    for _ in $(seq 100); do
        port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$work/hemlock.log")
        # It answers 503 until its database is ready.
        if [ -n "$port" ] && curl -fs -m 2 -o /dev/null "http://127.0.0.1:$port/realms/master"; then
            candidate=http://127.0.0.1:$port
            return
        fi
        sleep 0.1
    done
    echo "Hemlock did not start:" >&2
    tail -n 30 "$work/hemlock.log" >&2
    return 1
}

mkdir -p target
scripts/heavy.sh blood build assay.main -o target/assay >&2
if [ "$candidate" = hemlock ]; then
    scripts/heavy.sh blood build hemlock.main -o target/hemlock >&2
fi

start_keycloak
if [ "$candidate" = keycloak ]; then start_keycloak; fi
start_directory
reference=$(await_keycloak "${containers[0]}")
case $candidate in
    keycloak) candidate=$(await_keycloak "${containers[1]}") ;;
    hemlock) start_hemlock ;;
esac

status=0
target/assay --reference "$reference" --candidate "$candidate" --directory "$directory" --json target/assay-report.json "$@" || status=$?
if [ -n "$server" ] && ! kill -0 "$server" 2>/dev/null; then
    echo "Hemlock stopped during the run:" >&2
    tail -n 30 "$work/hemlock.log" >&2
    exit 1
fi
exit "$status"
