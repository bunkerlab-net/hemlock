#!/usr/bin/env bash
# Log in and out at the identity provider of SimpleSAMLphp, which knows a realm of Hemlock as a service provider.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
if [ "${1:-}" != --built ]; then
    mkdir -p target
    scripts/heavy.sh blood build hemlock.main -o target/hemlock
    exec timeout 180 bash scripts/test-saml-broker.sh --built
fi
image=docker.io/kenchan0130/simplesamlphp@sha256:3f1598b412ed64963abb4a8a3dd12ae76ddbbc05b19772439833bc328cb9ee5c
work=$(mktemp -d "${TMPDIR:-/tmp}/hemlock-saml-broker.XXXXXXXX")
container='' server=''
# shellcheck disable=SC2329 # Called from the EXIT trap.
cleanup() {
    local status=$?
    if [ "$status" != 0 ]; then printf 'failed near line %s; the last page:\n' "${line:-?}" >&2; sed 's/<[^>]*>//g' "$work/page" 2>/dev/null | grep -v '^\s*$' | head -20 >&2 || true; jq -r 'select(.["error.message"]) | "\(.message): \(.["error.message"])"' "$work/log" 2>/dev/null | tail -5 >&2 || true; fi
    if [ "$status" != 0 ] && [ -s "$work/answer" ]; then grep -o 'Attribute Name="[^"]*"' "$work/answer" >&2 || true; fi
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    if [ -n "$container" ]; then docker rm -f "$container" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'line=$LINENO' ERR
trap 'exit 130' INT TERM

export HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0
export HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=admin
timeout 170 target/hemlock start 2>"$work/log" &
server=$!
for _ in $(seq 100); do
    port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$work/log")
    base=http://127.0.0.1:$port
    if [ -n "$port" ] && curl -m 2 -fs -o /dev/null "$base/realms/master"; then break; fi
    sleep 0.1
done

realm=$base/realms/ward
landing=$realm/broker/abbey/endpoint
# The certificate in the image has run out, and one that has counts for nothing.
mkdir "$work/pair"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=abbey -keyout "$work/pair/server.pem" -out "$work/pair/server.crt" 2>/dev/null
chmod -R a+rX "$work/pair"
container=$(docker run --rm -d --memory 256m -p 127.0.0.1::8080 -e SIMPLESAMLPHP_SP_ENTITY_ID="$realm" -e SIMPLESAMLPHP_SP_ASSERTION_CONSUMER_SERVICE="$landing" \
    -e SIMPLESAMLPHP_SP_SINGLE_LOGOUT_SERVICE="$landing" -v "$work/pair:/pair:ro" --entrypoint timeout "$image" 160 sh -ec '
    cp /pair/* cert/
    sed "s|^\( *\).auth. => |\1\x27sign.logout\x27 => true, &|" metadata/saml20-idp-hosted.php > /tmp/hosted
    cp /tmp/hosted metadata/saml20-idp-hosted.php
    exec apache2-foreground
')
idp=http://$(docker port "$container" 8080)/simplesaml
curl --retry 8 --retry-all-errors --retry-delay 1 -m 3 -fsS "$idp/saml2/idp/metadata.php?output=xhtml" -o /dev/null
curl -m 5 -fsS "$idp/saml2/idp/metadata.php" -o "$work/provider.xml"

access=$(curl -m 10 -fsS "$base/realms/master/protocol/openid-connect/token" -d 'client_id=admin-cli&grant_type=password&username=admin&password=admin' | jq -er .access_token)
api() { curl -fsS -m 10 -H "Authorization: Bearer $access" "$@"; }
send() { api -H 'Content-Type: application/json' --data-binary @- "$@"; }
jq -n '{realm:"ward",enabled:true,sslRequired:"none",clients:[{clientId:"app",publicClient:true,redirectUris:["http://app.example/*"],attributes:{"post.logout.redirect.uris":"+"}}]}' | send "$base/admin/realms"
access=$(curl -m 10 -fsS "$base/realms/master/protocol/openid-connect/token" -d 'client_id=admin-cli&grant_type=password&username=admin&password=admin' | jq -er .access_token)
providers=$base/admin/realms/ward/identity-provider
api -F providerId=saml -F "file=@$work/provider.xml" "$providers/import-config" >"$work/settings"
jq -e '.validateSignature == "true" and (.signingCertificate | length) > 100' "$work/settings" >/dev/null
# This provider names users anew each time, so their address says who they are.
jq '{alias:"abbey",providerId:"saml",enabled:true,trustEmail:true,config:(. + {nameIDPolicyFormat:"urn:oasis:names:tc:SAML:2.0:nameid-format:transient",principalType:"ATTRIBUTE",principalAttribute:"email"})}' "$work/settings" | send "$providers/instances"
mapper() { jq -n --arg name "$1" --arg kind "$2" --argjson config "$3" '{name:$name,identityProviderAlias:"abbey",identityProviderMapper:$kind,config:($config + {syncMode:"INHERIT"})}' | send "$providers/instances/abbey/mappers"; }
mapper email saml-user-attribute-idp-mapper '{"attribute.name":"email","user.attribute":"email"}'
mapper first hardcoded-attribute-idp-mapper '{"attribute":"firstName","attribute.value":"Ann"}'
mapper last hardcoded-attribute-idp-mapper '{"attribute":"lastName","attribute.value":"Abbot"}'

browser() { curl -fsSL --max-redirs 15 --max-time 15 -b "$work/cookies" -c "$work/cookies" "$@" -o "$work/page" -D "$work/headers"; }
# value NAME. The value of a field in the page.
value() { sed -n "s/.*name=\"$1\"[^>]* value=\"\\([^\"]*\\)\".*/\\1/p" "$work/page" | sed 's/\&amp;/\&/g; s/\&#x3D;/=/g' | sed -n 1p; }
# carry. Posts the message in the page to the other side. The application does not exist, so the last redirect stays.
carry() {
    local fields=() field
    for field in SAMLRequest SAMLResponse RelayState; do
        if [ -n "$(value "$field")" ]; then fields+=(--data-urlencode "$field=$(value "$field")"); fi
    done
    curl -sS --max-time 15 -b "$work/cookies" -c "$work/cookies" "$landing" "${fields[@]}" -o "$work/page" -D "$work/headers"
    for _ in 1 2 3 4 5; do
        to=$(sed -n 's/^[Ll]ocation: \(.*\)\r$/\1/p' "$work/headers" | tail -1)
        case $to in "$base"*) curl -sS --max-time 15 -b "$work/cookies" -c "$work/cookies" "$to" -o "$work/page" -D "$work/headers" ;; *) break ;; esac
    done
}
start="$realm/protocol/openid-connect/auth?client_id=app&response_type=code&scope=openid&redirect_uri=http://app.example/in&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=S256&kc_idp_hint=abbey"
login() {
    browser "$start"
    grep -q 'name="AuthState"' "$work/page"
    browser "$(curl -s -o /dev/null -w '%{url_effective}' "$idp/module.php/core/loginuserpass.php")?" --data-urlencode "AuthState=$(value AuthState)" -d 'username=user1&password=password'
    grep -q 'SAMLResponse' "$work/page"
    value SAMLResponse | base64 -d >"$work/answer"
    carry
    [[ $to == http://app.example/in*code=* ]]
}
is_known() { [[ $(curl -sS -m 10 -b "$work/cookies" -o /dev/null -w "%{redirect_url}" "${start%&kc_idp_hint=abbey}&prompt=none") == *code=* ]]; }

login
is_known
api "$base/admin/realms/ward/users?briefRepresentation=false" | jq -e 'length == 1 and .[0].firstName == "Ann" and (.[0].email | contains("@"))' >/dev/null
id=$(api "$base/admin/realms/ward/users" | jq -er '.[0].id')
api "$base/admin/realms/ward/users/$id/federated-identity" | jq -e '.[0].identityProvider == "abbey" and (.[0].userId | contains("@"))' >/dev/null

# The logout begins here and goes there and back.
browser "$realm/protocol/openid-connect/logout"
browser "$realm/protocol/openid-connect/logout/logout-confirm" --data-urlencode "session_code=$(value session_code)" -d 'confirmLogout=Logout'
grep -Fiq "location: $idp/saml2/idp/SingleLogoutService.php?SAMLRequest=" "$work/headers"
grep -Fiq "location: $landing?SAMLResponse=" "$work/headers"
grep -q 'You are logged out' "$work/page"
if is_known; then exit 1; fi

# The next login finds the same user, and the provider ends it.
login
api "$base/admin/realms/ward/users" | jq -e 'length == 1' >/dev/null
browser "$idp/saml2/idp/SingleLogoutService.php?ReturnTo=$idp/"
grep -Fiq "location: $landing?SAMLRequest=" "$work/headers"
if is_known; then exit 1; fi
printf 'Hemlock accepted both logins of SimpleSAMLphp, and both sides ended a session.\n'
