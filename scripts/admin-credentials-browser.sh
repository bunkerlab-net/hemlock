#!/usr/bin/env bash
# Exercise credential administration and redeem the account page's offer in a disposable realm.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
PORT=${PORT:-28743}
declare run url password reply page
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
mkdir -p .tmp/shots/credentials
realm=$url/campus
page=${url%/realms}/admin/campus/console/
api=${url%/realms}/admin/realms/campus
oidc=$realm/protocol/openid-connect
redirect=$realm/.well-known/openid-configuration
PASSWORD="$password" jq -n --arg redirect "$redirect" '
    {realm:"campus",enabled:true,sslRequired:"none",verifiableCredentialsEnabled:true,
     internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     clients:[{clientId:"wallet",protocol:"openid-connect",enabled:true,publicClient:true,redirectUris:[$redirect],attributes:{"oid4vci.enabled":"true"}}],
     users:([{username:"viewer",clientRoles:{"realm-management":["view-clients","view-users","view-realm"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},
             {username:"ada",clientRoles:{account:["manage-account"]}}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))}' >"$run/import/campus-realm.json"
HEMLOCK_FEATURES=oid4vc-vci BROWSER_TIMEOUT=420 SERVER_TIMEOUT=480 START_TIMEOUT=120 launch campus
manager=$(curl -fsS "$oidc/token" -d client_id=admin-cli -d grant_type=password -d username=wilson --data-urlencode "password=$password" | jq -er .access_token)
admin() {
    local path=$1
    shift
    curl -fsS -H "Authorization: Bearer $manager" -H 'Content-Type: application/json' "$api$path" "$@"
}
user=$(admin '/users?username=ada' | jq -er '.[0].id')
wallet=$(admin '/clients?clientId=wallet' | jq -er '.[0].id')
admin /client-scopes -d '{"name":"campus_jwt","protocol":"oid4vc","attributes":{"vc.binding_required":"false","vc.credential_signing_alg":"RS256"},"protocolMappers":[{"name":"surname","protocol":"oid4vc","protocolMapper":"oid4vc-user-attribute-mapper","config":{"userAttribute":"lastName","claim.name":"family_name"}}]}' >/dev/null
scope=$(admin /client-scopes | jq -er '.[]|select(.name=="campus_jwt").id')
admin "/clients/$wallet/optional-client-scopes/$scope" -X PUT >/dev/null
tab=users/$user/verifiable-credentials
attach
tall
sign_in "${page}#/campus/$tab" viewer
await_text 'No verifiable credentials'
if grep -Eq '^button.*(Create verifiable credential|Revoke|Send credential offer)' "$run/tree"; then exit 1; fi
shot credentials/viewer
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/realm-settings/general" wilson
await_text 'Verifiable Credentials'
shot credentials/realm
open realm-settings/tokens '^heading.*OID4VCI attributes'
scroll_by 6000
await_text 'Credential Offer Lifespan'
shot credentials/tokens
open "client-scopes/$scope/settings" 'Credential Configuration ID'
shot credentials/scope
open "client-scopes/$scope/mappers" 'surname'
shot credentials/mappers
open "$tab" '^button.*Create verifiable credential'
press 'Create verifiable credential'
await_text '^button.*campus_jwt'
press campus_jwt
press Confirm
await_text '^button.*Send credential offer'
shot credentials/granted
press 'Send credential offer'
await_text '^heading.*Send email'
press Cancel
call Network.clearBrowserCookies
attach
desktop
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
sign_in "$realm/account/verifiable-credentials" ada
await_text '^button.*Issue to Wallet'
shot credentials/account
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
shot credentials/phone-dark
call Emulation.setEmulatedMedia '{"features":[]}'
size 320 640 4
shot credentials/zoom
desktop
press 'Issue to Wallet'
await_text 'digital wallet'
picture '{"format":"png"}'
field data | base64 -d >"$run/offer.png"
uri=$(zbarimg -q --raw "$run/offer.png" 2>/dev/null)
printf 'Decoded the displayed QR code.\n'
expected="openid-credential-offer://?credential_offer_uri=$(jq -nr --arg url "$realm/protocol/oid4vc/credential-offer/" '$url|@uri')"
[[ $uri == "$expected"* ]]
nonce=${uri#"$expected"}
nonce=${nonce/[%]3A/:}
[[ $nonce =~ ^[A-Za-z0-9_-]{86}:[A-Za-z0-9_-]{86}$ ]]
state=$(curl -fsS "$realm/protocol/oid4vc/credential-offer/$nonce" | jq -er '.grants.authorization_code.issuer_state')
printf 'Retrieved the authorization grant.\n'
call Page.navigate "$(jq -nc --arg base "$oidc/auth" --arg state "$state" --arg redirect "$redirect" '{url:($base+"?client_id=wallet&response_type=code&scope=openid%20campus_jwt&redirect_uri="+($redirect|@uri)+"&issuer_state="+($state|@uri))}')"
start=$SECONDS
until (( SECONDS-start >= 15 )); do
    call Page.getFrameTree
    code=$(jq -r --arg target "$redirect?" '.result.frameTree.frame.url|select(startswith($target))|capture("[?&]code=(?<code>[^&]+)").code' <<<"$reply")
    if [[ -n $code ]]; then break; fi
done
[[ -n $code ]]
token=$(curl -fsS "$oidc/token" -d client_id=wallet -d grant_type=authorization_code -d "code=$code" --data-urlencode "redirect_uri=$redirect" | jq -er .access_token)
curl -fsS -H "Authorization: Bearer $token" -H 'Content-Type: application/json' -d '{"credential_identifier":"campus_jwt_0000"}' "$realm/protocol/oid4vc/credential" | jq -e '.credentials[0].credential | type=="string"' >/dev/null
admin "/users/$user/vc/issued-credentials" | jq -e 'any(.[]; .credentialType=="campus_jwt")' >/dev/null
call Page.navigate "{\"url\":\"$realm/account/verifiable-credentials\"}"
await_text '^button.*View Issued Credentials'
press 'View Issued Credentials'
await_text 'Wallet Client'
shot credentials/issued
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/$tab" viewer
await_text 'campus_jwt'
await_text 'Issued At'
if grep -Eq '^button.*(Create verifiable credential|Revoke|Send credential offer|Update)' "$run/tree"; then exit 1; fi
shot credentials/viewer-issued
attach
size 390 844 2
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/$tab\"}"
await_text 'campus_jwt'
shot credentials/rtl
printf 'Wallet redeemed the displayed offer.\n'
