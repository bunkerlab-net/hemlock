#!/usr/bin/env bash
# Exercise the default service provider and the login pages shipped by SimpleSAMLphp.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
if [ "${1:-}" != --built ]; then
    mkdir -p target
    scripts/heavy.sh blood build hemlock.main -o target/hemlock
    exec timeout 180 bash scripts/test-saml.sh --built
fi
image=docker.io/kenchan0130/simplesamlphp@sha256:3f1598b412ed64963abb4a8a3dd12ae76ddbbc05b19772439833bc328cb9ee5c
work=$(mktemp -d /tmp/hemlock-saml.XXXXXXXX)
container='' server=''
# shellcheck disable=SC2329 # Called from the EXIT trap.
cleanup() {
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    if [ -n "$container" ]; then docker rm -f "$container" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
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

idp=$base/realms/master/protocol/saml
curl -m 5 -fsS "$idp/descriptor" -o "$work/provider.xml"
issuer=$base/realms/master
container=$(docker run --rm -d --memory 256m -p 127.0.0.1::8080 -e ISSUER="$issuer" -v "$work/provider.xml:/tmp/provider.xml:ro" --entrypoint timeout "$image" 160 sh -ec '
    sed "s|.idp. => null,|\x27idp\x27 => \x27$ISSUER\x27, \x27sign.authnrequest\x27 => false,|" config-templates/authsources.php > config/authsources.php
    sed "/^    .metadata.sources. => array(/a\\        array(\x27type\x27 => \x27xml\x27, \x27file\x27 => \x27/tmp/provider.xml\x27)," config/config.php > /tmp/config
    cp /tmp/config config/config.php
    rm metadata/saml20-idp-remote.php
    exec apache2-foreground
')
sp=http://$(docker port "$container" 8080)/simplesaml
module=$sp/module.php
app="$module/core/authenticate.php?as=default-sp"
curl --retry 8 --retry-all-errors --retry-delay 1 -m 3 -s -o /dev/null "$sp/"
acs=$module/saml/sp/saml2-acs.php/default-sp
slo=$module/saml/sp/saml2-logout.php/default-sp
entity=$module/saml/sp/metadata.php/default-sp
access=$(curl -m 10 -fsS "$base/realms/master/protocol/openid-connect/token" -d 'client_id=admin-cli&grant_type=password&username=admin&password=admin' | jq -er .access_token)
jq -n --arg entity "$entity" --arg acs "$acs" --arg slo "$slo" '{clientId:$entity, protocol:"saml", frontchannelLogout:true,enabled:true,redirectUris:[$acs],attributes:{
   "saml.client.signature":"false","saml.server.signature":"true","saml.assertion.signature":"true","saml.force.post.binding":"false",
   "saml_idp_initiated_sso_url_name":"ward","saml_assertion_consumer_url_post":$acs,"saml_single_logout_service_url_redirect":$slo
},protocolMappers:[{name:"ward",protocol:"saml",protocolMapper:"saml-hardcode-attribute-mapper",config:{"attribute.name":"hospital","attribute.value":"infirmary"}}]}' |
    curl -fsS -m 5 -H "Authorization: Bearer $access" -H 'Content-Type: application/json' --data-binary @- "$base/admin/realms/master/clients"

browser() {
    curl -fsSL --max-redirs 15 --max-time 15 -b "$work/cookies" -c "$work/cookies" "$@" -o "$work/page" -D "$work/headers"
}
login() {
    browser "$1"
    action=$(sed -n 's/.* action="\([^"]*\/login-actions\/authenticate[^"]*\)".*/\1/p' "$work/page" | sed 's/\&amp;/\&/g')
    [[ $action == "$base/realms/master/login-actions/authenticate"* ]]
    browser "$action" -d 'username=admin&password=admin'
    grep -qF "action=\"$acs\"" "$work/page"
    fields=()
    for field in SAMLResponse RelayState; do
        value=$(sed -n "s/.*name=\"$field\" value=\"\\([^\"]*\\)\".*/\\1/p" "$work/page" | sed 's/\&amp;/\&/g')
        if [ -n "$value" ]; then fields+=(--data-urlencode "$field=$value"); fi
    done
    browser "$acs" "${fields[@]}"
    browser "$app"
    grep -q 'infirmary' "$work/page"
}
check_logout() {
    browser "$app"
    grep -q '/login-actions/authenticate' "$work/page"
}
login "$app"
browser "$app&logout=1"
grep -Fiq "location: $idp?SAMLRequest=" "$work/headers"
grep -q 'You have been logged out' "$work/page"
check_logout
login "$idp/clients/ward"
browser "$base/realms/master/protocol/openid-connect/logout"
action=$(sed -n 's/.* action="\([^"]*\/logout-confirm[^"]*\)".*/\1/p' "$work/page")
code=$(sed -n 's/.*name="session_code" value="\([^"]*\)".*/\1/p' "$work/page")
[[ $action == "$base/realms/master/protocol/openid-connect/logout/logout-confirm"* ]]
browser "$action" --data-urlencode "session_code=$code" --data 'confirmLogout=Logout'
grep -Fiq "location: $slo?SAMLRequest=" "$work/headers"
grep -q 'You are logged out' "$work/page"
check_logout
printf 'SimpleSAMLphp accepted both logins and ended both sessions.\n'
