#!/usr/bin/env bash
# Compares a server with Keycloak 26.8.4, which runs in a container that this script starts and removes. Each
# server has an OpenLDAP of its own with the same people.
#
# Usage: scripts/conformance.sh [hemlock | keycloak | URL] [options of assay]
#
#   hemlock   Build this tree and judge its server. This is the default.
#   keycloak  Judge a second Keycloak, which must show no difference. It checks the tool itself.
#   URL       Judge a server that already runs. The tool deletes and creates its realm "assay".
#
# Options go to the tool, for example --only "device flow,admin realms", --reference-only or --json FILE.
# Use `--only AuthZEN` or `--only "Docker registry"` to turn on that feature on both servers. ASSAY_FEATURES names the
# features for any other scenario.
# ASSAY_ADMIN_USER and ASSAY_ADMIN_PASSWORD name the administrator on both servers, by default
# admin and admin.
set -euo pipefail
# Before the settings below, of which one turns on a feature.
# shellcheck source=/dev/null
. "$(dirname "$0")/clean-settings.sh"

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
ldap_image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
candidate=hemlock
if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then
    candidate=$1
    shift
fi
case " $* " in *" --reference-only "*) candidate=none ;; esac
features=${ASSAY_FEATURES:-}
case " $* " in
    *" --only AuthZEN "*) features=authzen ;;
    *" --only wallet presentation "* | *" --only=wallet presentation "*) features=oid4vc-vp ;;
    *" --only client attestation "* | *" --only=client attestation "*) features=client-auth-abca ;;
    *" --only shared signals "* | *" --only=shared signals "*) features=ssf ;;
    *" --only client admin v2 "* | *" --only=client admin v2 "*) features=client-admin-api:v2 ;;
    *" --only client types "* | *" --only=client types "*) features=client-types,client-admin-api:v2 ;;
    *" --only LDAP metrics "* | *" --only=LDAP metrics "*) features="ldap-metrics" ;;
    *" --only credential issuer "* | *" --only=credential issuer "*) features=oid4vc-vci,oid4vc-vci-rest-credential-offer,oid4vc-vci-preauth-code,oid4vc-mdoc ;;
    *" --only parameterized scopes "* | *" --only=parameterized scopes "*) features=parameterized-scopes ;;
    *" --only delegation "* | *" --only=delegation "*) features=parameterized-scopes,token-exchange-delegation ;;
    *" --only legacy exchange "* | *" --only=legacy exchange "*) features=token-exchange:v1,admin-fine-grained-authz:v1,transient-users ;;
    *" --only older permissions "* | *" --only=older permissions "*) features=admin-fine-grained-authz:v1 ;;
    *" --only resource indicators"* | *" --only=resource indicators"*) features=resource-indicators ;;
    *" --only metadata documents"* | *" --only=metadata documents"*) features=cimd,resource-indicators ;;
    *" --only identity assertions"* | *" --only=identity assertions"*) features=${ASSAY_FEATURES:-identity-assertion-jwt} ;;
    *" --only external tokens"* | *" --only=external tokens"*) features=${ASSAY_FEATURES:-identity-brokering-api:v2} ;;
    *" --only transient users"* | *" --only=transient users"*) features=${ASSAY_FEATURES:-transient-users} ;;
    *" --only bridge"* | *" --only=bridge"*) features=ipa-tuura-federation ;;
    *" --only Docker registry "*) features=docker ;;
esac
feature_flags=()
if [ -n "$features" ]; then
    feature_flags=(--features="$features")
    export HEMLOCK_FEATURES=$features
fi
if [ -n "${ASSAY_FEATURES_DISABLED:-}" ]; then
    feature_flags+=(--features-disabled="$ASSAY_FEATURES_DISABLED")
    export HEMLOCK_FEATURES_DISABLED=$ASSAY_FEATURES_DISABLED
fi
only=
previous=
for option in "$@"; do
    if [[ $previous == --only ]]; then only=$option; fi
    if [[ $option == --only=* ]]; then only=${option#--only=}; fi
    previous=$option
done
# Documents count for a moment only, so that a comparison can wait for their end. They are on loopback.
document_flags=()
# An order also goes to a server that a client registered. The fixture is on loopback.
if [[ $only == *'client orders'* ]]; then export HEMLOCK_SPI_CONNECTIONS_HTTP_CLIENT__DEFAULT__ALLOWED_PRIVATE_ADDRESSES=127.0.0.1; fi
if [[ $only == *'metadata documents'* ]]; then
    document_flags=(-e KC_SPI_CLIENT_POLICY_EXECUTOR__CLIENT_ID_METADATA_DOCUMENT__MIN_CACHE_TIME=2)
    export HEMLOCK_SPI_CLIENT_POLICY_EXECUTOR__CLIENT_ID_METADATA_DOCUMENT__MIN_CACHE_TIME=2
    export HEMLOCK_SPI_CONNECTIONS_HTTP_CLIENT__DEFAULT__ALLOWED_PRIVATE_ADDRESSES=127.0.0.1
fi
# What older versions did, on both servers.
habit_flags=()
if [[ $only == *'legacy switches'* ]]; then
    for habit in LOGIN_PROTOCOL__OPENID_CONNECT__ALLOW_{TOKEN_INTROSPECTION_WITHOUT_AUDIENCE_CHECK,USERINFO_WITH_LIGHTWEIGHT_ACCESS_TOKEN,OIDC_PARAMS_IN_REDIRECT_URIS,INITIATING_IDP_LOGOUT_PARAM,MULTIPLE_AUDIENCES_FOR_JWT_CLIENT_AUTHENTICATION} EMAIL_SENDER__DEFAULT__ALLOW_LEGACY_IDN_CONVERSION; do
        habit_flags+=(-e "KC_SPI_$habit=true")
        export "HEMLOCK_SPI_$habit=true"
    done
fi
mail_ports=()
metric_ports=()
if [[ $only == *'LDAP metrics'* ]]; then
    metric_ports=(-p 127.0.0.1::9000 -e KC_METRICS_ENABLED=true)
    export HEMLOCK_METRICS_ENABLED=true
fi
IFS=, read -ra texts <<< "$only"
for text in "${texts[@]:-}"; do
    if [[ 'organizations invitations' == *"$text"* || 'credential issuer offers' == *"$text"* ]]; then mail_ports=(-p 127.0.0.1::1025 -p 127.0.0.1::8025); fi
done

cd "$(dirname "$0")/.."
export ASSAY_ADMIN_USER=${ASSAY_ADMIN_USER:-admin} ASSAY_ADMIN_PASSWORD=${ASSAY_ADMIN_PASSWORD:-admin}
work=$(mktemp -d)
containers=()
server=
bridge=

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    if [ -n "$server" ]; then kill -KILL "$server" 2>/dev/null || true; fi
    if [ -n "$bridge" ]; then kill -KILL "$bridge" 2>/dev/null || true; fi
    if [ ${#containers[@]} -gt 0 ]; then docker rm -f "${containers[@]}" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

start_keycloak() {
    containers+=("$(docker run -d --rm --name "assay-keycloak-$$-${#containers[@]}" --memory 1g -p 127.0.0.1::8080 "${mail_ports[@]}" "${metric_ports[@]}" "${document_flags[@]}" "${habit_flags[@]}" \
        -v "$work/people:/opt/people:ro" -v "$work/people/lists:/opt/keycloak/conf/lists:ro" -e KC_TRUSTSTORE_PATHS="/opt/people/root.crt${bridge_flags[*]:+,/opt/people/bridge.crt}" \
        -e KC_SPI_X509CERT_LOOKUP__PROVIDER=rfc9440 -e KC_BOOTSTRAP_ADMIN_USERNAME="$ASSAY_ADMIN_USER" -e KC_BOOTSTRAP_ADMIN_PASSWORD="$ASSAY_ADMIN_PASSWORD" \
        "$image" start --db=dev-file --http-enabled=true --hostname-strict=false --hostname-debug=true "${feature_flags[@]}")")
}

# The mail server shares Keycloak's loopback address. Hemlock reaches it on the published port.
mailbox() {
    containers+=("$(docker run -d --rm --name "assay-mail-$$-${#containers[@]}" --init --memory 128m --no-healthcheck --network "container:$1" \
        --entrypoint timeout docker.io/axllent/mailpit:v1.35.1@sha256:1f1a10999bb1ff72519f4d2693b1e08d878dd90f3beeb6abb5ecf1889f960721 \
        900 /mailpit --smtp 0.0.0.0:1025 --listen 0.0.0.0:8025 --smtp-disable-rdns)")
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

# A port that nobody has, at which every server finds its directory on its own 127.0.0.1.
directory_port=$(shuf -i 20000-30000 -n 1)
while (: < "/dev/tcp/127.0.0.1/$directory_port") 2> /dev/null; do directory_port=$((directory_port + 1)); done

# Starts a directory for the container of a server, or for this machine without one: start_directory [CONTAINER].
start_directory() {
    local ldap place=(--publish "127.0.0.1:$directory_port:$directory_port")
    if [ $# -gt 0 ]; then place=(--network "container:$1"); fi
    ldap=$(docker run -d --rm --name "assay-ldap-$$-${#containers[@]}" --memory 512m "${place[@]}" --entrypoint sleep "$ldap_image" 7200)
    containers+=("$ldap")
    docker cp --quiet scripts/openldap-people.sh "$ldap:/people.sh"
    docker exec -d "$ldap" sh -c "sh /people.sh 30 $directory_port > /people.log 2>&1"
    for _ in $(seq 120); do
        if docker exec "$ldap" bash -c ": < /dev/tcp/127.0.0.1/$directory_port" 2> /dev/null; then return; fi
        sleep 0.5
    done
    echo "OpenLDAP did not start:" >&2
    docker exec "$ldap" cat /people.log >&2
    return 1
}

start_hemlock() {
    # The port is not known yet, so the server takes its URL from the request, as Keycloak does here.
    # Both servers take certificates from the header Client-Cert, and trust the same root for those of people.
    HEMLOCK_TRUSTSTORE_PATHS="$work/people/root.crt${bridge_flags[*]:+,$work/people/bridge.crt}" HEMLOCK_CRL_DIR=$work/people \
        HEMLOCK_SPI_X509CERT_LOOKUP__PROVIDER=rfc9440 HEMLOCK_PROXY_HEADERS=xforwarded HEMLOCK_PROXY_TRUSTED_ADDRESSES=127.0.0.1 \
        HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_HOSTNAME_DEBUG=true \
        HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=$ASSAY_ADMIN_USER HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=$ASSAY_ADMIN_PASSWORD \
        target/hemlock start 2>"$work/hemlock.log" &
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

# The root and the lists of the people with certificates.
people=packages/clot/testdata/people.json
mkdir -p "$work/people/lists"
{
    echo '-----BEGIN CERTIFICATE-----'
    jq -r .people.root "$people" | fold -w 64
    echo '-----END CERTIFICATE-----'
} > "$work/people/root.crt"
for list in $(jq -r '.lists | keys[]' "$people"); do jq -r --arg name "$list" '.lists[$name]' "$people" | base64 -d > "$work/people/lists/$list.crl"; done
# An IPA-Tuura bridge for each server, at the same address on its own loopback.
bridge_flags=()
if [[ $only == bridge* ]]; then
    bridge_flags=(--bridge localhost:19443)
    target/assay --bridge-authority > "$work/people/bridge.crt"
fi
chmod -R a+rX "$work/people"

start_keycloak
if [ "$candidate" = keycloak ]; then start_keycloak; fi
servers=("${containers[@]}")
for own in "${servers[@]}"; do start_directory "$own"; done
if [[ $only == 'legacy exchange' || $only == *'metadata documents'* || $only == *'identity assertions'* || $only == *'client orders'* || $only == *'external tokens'* || $only == *'transient users'* ]]; then
    # The fixture needs a current glibc. Share Keycloak's loopback, not its older runtime.
    provider_image=docker.io/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
    for own in "${servers[@]}"; do
        provider=$(docker run -d --rm --name "assay-provider-$$-${#containers[@]}" --memory 128m --network "container:$own" "$provider_image" sleep 900)
        containers+=("$provider")
        docker cp --quiet target/assay "$provider:/tmp/assay"
        docker exec -d "$provider" bash -c '/tmp/assay --serve-provider > /tmp/provider.log 2>&1'
        if ! docker exec "$provider" bash -c 'for i in {1..20}; do
            if (exec 3<> /dev/tcp/127.0.0.1/19683
                printf "GET /keys HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n" >&3
                read -rt 1 -u 3 status && [[ $status == *" 200 "* ]]) 2>/dev/null; then exit 0; fi
            sleep .1
        done
        while read -r line; do echo "$line" >&2; done < /tmp/provider.log
        exit 1'; then
            echo "assay: provider did not serve keys on Keycloak loopback" >&2
            exit 1
        fi
    done
    export ASSAY_REFERENCE_PROVIDER=http://127.0.0.1:19683
    if [[ $candidate == keycloak ]]; then export ASSAY_CANDIDATE_PROVIDER=$ASSAY_REFERENCE_PROVIDER; fi
fi
if (( ${#bridge_flags[@]} )); then
    for own in "${servers[@]}"; do
        tunnel=$(docker run -d --rm --name "assay-bridge-$$-${#containers[@]}" --memory 256m --network "container:$own" \
            docker.io/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 sleep 1800)
        containers+=("$tunnel")
        docker cp --quiet target/assay "$tunnel:/tmp/assay"
        docker exec -d "$tunnel" /tmp/assay --serve-bridge 19443
    done
    if [ "$candidate" != keycloak ] && [ "$candidate" != none ]; then
        target/assay --serve-bridge 19443 &
        bridge=$!
    fi
fi
if (( ${#mail_ports[@]} )); then
    mailbox "${containers[0]}"
    ASSAY_REFERENCE_INBOX="http://$(docker port "${containers[0]}" 8025)"
    export ASSAY_REFERENCE_INBOX
    export ASSAY_REFERENCE_SMTP=1025
    if [[ $candidate == keycloak ]]; then
        mailbox "${containers[1]}"
        ASSAY_CANDIDATE_INBOX="http://$(docker port "${containers[1]}" 8025)"
        export ASSAY_CANDIDATE_INBOX
        export ASSAY_CANDIDATE_SMTP=1025
    elif [[ $candidate != none ]]; then
        export ASSAY_CANDIDATE_INBOX="$ASSAY_REFERENCE_INBOX"
        smtp=$(docker port "${containers[0]}" 1025)
        export ASSAY_CANDIDATE_SMTP=${smtp##*:}
    fi
fi
reference=$(await_keycloak "${servers[0]}")
export ASSAY_REFERENCE_INTERNAL_BASE=http://127.0.0.1:8080
case $candidate in
    keycloak) candidate=$(await_keycloak "${servers[1]}"); export ASSAY_CANDIDATE_INTERNAL_BASE=$ASSAY_REFERENCE_INTERNAL_BASE ;;
    hemlock) start_directory; start_hemlock ;;
    none) ;;
    *) start_directory ;;
esac

if (( ${#metric_ports[@]} )); then
    ASSAY_REFERENCE_MANAGEMENT="http://$(docker port "${servers[0]}" 9000)"
    export ASSAY_REFERENCE_MANAGEMENT
    if [ -n "$server" ]; then
        ASSAY_CANDIDATE_MANAGEMENT="http://127.0.0.1:$(sed -n 's/.*"hemlock.management.port":\([0-9]*\).*/\1/p' "$work/hemlock.log")"
        export ASSAY_CANDIDATE_MANAGEMENT
    elif (( ${#servers[@]} > 1 )); then
        ASSAY_CANDIDATE_MANAGEMENT="http://$(docker port "${servers[1]}" 9000)"
        export ASSAY_CANDIDATE_MANAGEMENT
    fi
fi
status=0
target/assay --reference "$reference" --candidate "$candidate" --directory "ldap://127.0.0.1:$directory_port" "${bridge_flags[@]}" --json target/assay-report.json "$@" || status=$?
if [ -n "$server" ] && ! kill -0 "$server" 2>/dev/null; then
    echo "Hemlock stopped during the run:" >&2
    tail -n 30 "$work/hemlock.log" >&2
    exit 1
fi
if [ "$status" -ne 0 ] && [ -n "$server" ]; then
    cp "$work/hemlock.log" target/hemlock-comparison.log
    echo "The log of Hemlock is in target/hemlock-comparison.log" >&2
fi
exit "$status"
