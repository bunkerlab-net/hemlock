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
mailpit=$(docker run --detach --rm --init --memory 256m --no-healthcheck \
    -p 127.0.0.1::1025 -p 127.0.0.1::8025 --entrypoint timeout \
    docker.io/axllent/mailpit:v1.35.1@sha256:1f1a10999bb1ff72519f4d2693b1e08d878dd90f3beeb6abb5ecf1889f960721 \
    1500 /mailpit --smtp 0.0.0.0:1025 --listen 0.0.0.0:8025 --smtp-disable-rdns)
trap 'docker stop -t 1 "$mailpit" >/dev/null || true; cleanup' EXIT
smtp=$(docker port "$mailpit" 1025/tcp)
inbox="http://$(docker port "$mailpit" 8025/tcp)"
curl --retry 5 --retry-all-errors --retry-delay 1 -fsS -o /dev/null "$inbox/readyz"
PASSWORD="$password" jq -n --arg smtp "${smtp##*:}" --arg redirect "$redirect" '
    {realm:"campus",enabled:true,sslRequired:"none",verifiableCredentialsEnabled:true,
     smtpServer:{host:"127.0.0.1",port:$smtp,from:"admin@campus.test"},
     internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     clients:[{clientId:"wallet",name:"Campus Wallet",baseUrl:"https://wallet.example.org/",protocol:"openid-connect",enabled:true,publicClient:true,redirectUris:[$redirect],attributes:{"oid4vci.enabled":"true"}}],
     users:([{username:"viewer",clientRoles:{"realm-management":["view-clients","view-users","view-realm"]}},
             {username:"reader",clientRoles:{"realm-management":["view-users"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},
             {username:"ada",clientRoles:{account:["manage-account"]}}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))}' >"$run/import/campus-realm.json"
HEMLOCK_FEATURES=oid4vc-vci BROWSER_TIMEOUT=420 SERVER_TIMEOUT=480 START_TIMEOUT=120 launch campus
manager=$(curl -fsS "$oidc/token" -d client_id=admin-cli -d grant_type=password -d username=wilson --data-urlencode "password=$password" | jq -er .access_token)
admin() {
    local path=$1
    shift
    curl -sS --fail-with-body -H "Authorization: Bearer $manager" -H 'Content-Type: application/json' "$api$path" "$@" -o "$run/response" || {
        printf 'Admin request failed: %s\n' "$path" >&2
        jq -r '.errorMessage // .error_description // .error' "$run/response" >&2
        return 1
    }
    cat "$run/response"
}
user=$(admin '/users?username=ada' | jq -er '.[0].id')
wallet=$(admin '/clients?clientId=wallet' | jq -er '.[0].id')
for alias in college registry; do
    admin /identity-provider/instances -d "$(jq -nc --arg alias "$alias" '{alias:$alias,providerId:"oidc",enabled:true,config:{clientId:"campus",clientSecret:"local",authorizationUrl:"https://college.example/auth",tokenUrl:"https://college.example/token"}}')" >/dev/null
done
admin /client-scopes -d '{"name":"campus_jwt","protocol":"oid4vc","attributes":{"vc.binding_required":"false","vc.credential_signing_alg":"RS256"},"protocolMappers":[{"name":"surname","protocol":"oid4vc","protocolMapper":"oid4vc-user-attribute-mapper","config":{"userAttribute":"lastName","claim.name":"family_name"}}]}' >/dev/null
scope=$(admin /client-scopes | jq -er '.[]|select(.name=="campus_jwt").id')
admin "/clients/$wallet/optional-client-scopes/$scope" -X PUT >/dev/null
tab=users/$user/verifiable-credentials
views() {
    local name=$1 offset=${2:-0}
    size 1280 1960 1
    if [[ $name == tokens ]]; then scroll_by 20000; else scroll_by -20000; fi
    shot "credentials/$name-wide"
    size 390 844 2
    if (( offset )); then scroll_by "$offset"; fi
    shot "credentials/$name-phone"
    size 320 640 4
    scroll_by -20000
    if (( offset )); then scroll_by "$offset"; fi
    shot "credentials/$name-zoom"
    size 1280 1960 1
    if [[ $name == tokens ]]; then scroll_by 20000; else scroll_by -20000; fi
}
themed() {
    attach
    size 1280 1960 1
    locale="ar"
    if [[ $1 == dark ]]; then
        locale=en
        call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
    fi
}
save() {
    scroll_by 20000
    press Save
    await_text '^StaticText.*(Changes saved|updated|created|successfully)'
    scroll_by -20000
}
number() {
    press "$1"
    node 'dialog input[type=number]'
    replace_text "$2"
    node 'dialog button:first-of-type'
    key Enter 13
}
attach
tall
sign_in "${page}#/campus/users/$user/settings" reader
await_text '^heading.*ada'
if grep -qi 'verifiable credentials' "$run/tree"; then exit 1; fi
call Network.clearBrowserCookies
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
views realm 20000
open realm-settings/tokens '^heading.*OID4VCI attributes'
scroll_by 6000
await_text 'Credential Offer Lifespan'
number 'Edit: Credential Offer Lifespan: 300' 360
save
admin '' | jq -e '.attributes.credentialOfferLifespanS=="360"' >/dev/null
views tokens 20000
open "clients/$wallet/advanced" 'Enable OID4VCI'
await_text '^switch.*college'
press college
press registry
save
admin "/clients/$wallet" | jq -e '.attributes["oid4vci.attester_trust_idps"]=="college,registry"' >/dev/null
views client 690
open "client-scopes/$scope/settings" 'Credential Configuration ID'
await_text '^button.*Signing Key ID:'
press 'Credential Signing Algorithm: RS256'
await_text '^button.*ES256'
press RS256
number 'Edit: Credential Lifetime: 31536000' 31104000
save
admin "/client-scopes/$scope" | jq -e '.attributes | .["vc.expiry_in_seconds"]=="31104000" and .["vc.credential_build_config.hash_algorithm"]=="SHA-256"' >/dev/null
views scope 1390
open "client-scopes/$scope/mappers" 'surname'
press 'By configuration'
await_text '^button.*Static Claim Mapper'
press 'Static Claim Mapper'
await_text '^textbox.*Static Claim Value'
fill Name campus
fill 'Static Claim Property Name' campus
fill 'Static Claim Value' east
views mapper 500
save
await_text '^button[[:space:]]+campus[[:space:]]'
press campus
await_text '^textbox.*Static Claim Value.*east'
fill 'Static Claim Value' west
save
admin "/client-scopes/$scope/protocol-mappers/models" | jq -e 'any(.[]; .name=="campus" and .config.staticValue=="west")' >/dev/null
shot credentials/mappers
open "$tab" '^button.*Create verifiable credential'
press 'Create verifiable credential'
await_text '^button.*campus_jwt'
press campus_jwt
press Confirm
await_text '^button.*Send credential offer'
views granted 470
press 'Send credential offer'
await_text '^heading.*Send email'
press Confirm
await_text '^button.*Send credential offer'
start=$SECONDS
until curl -fs "$inbox/api/v1/messages" | jq -e '.total > 0' >/dev/null; do
    if (( SECONDS-start >= 20 )); then echo 'No offer in Mailpit' >&2; exit 1; fi
done
mail=$(curl -fsS "$inbox/api/v1/message/latest" | jq -er 'select(.To[0].Address=="ada@example.org") | .Text | capture("(?<url>http://[^\\s]+/login-actions/action-token[^\\s]+)").url')
[[ $mail == "$realm/login-actions/action-token?"* ]]
call Network.clearBrowserCookies
attach
desktop
call Page.navigate "$(jq -nc --arg url "$mail" '{url:$url}')"
await_text 'Click here to proceed'
node 'a[href*="login-actions/action-token"]'
key Enter 13
await_text 'digital wallet'
picture '{"format":"png"}'
field data | base64 -d >"$run/mail.png"
mail_uri=$(zbarimg -q --raw "$run/mail.png" 2>/dev/null)
[[ $mail_uri == 'openid-credential-offer://?credential_offer_uri='* ]]
printf 'Decoded the offer delivered by Mailpit.\n'
call Network.clearBrowserCookies
attach
desktop
sign_in "$realm/account/verifiable-credentials" ada
await_text '^button.*Issue to Wallet'
views account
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
await_text '^button.*Wallet Client: Campus Wallet'
views issued
fill 'Filter by name' absent
await_text 'No Issued Credentials'
fill 'Filter by name' cAmPuS
await_text '^button.*Wallet Client: Campus Wallet'
for mode in dark rtl; do
    themed "$mode"
    call Page.navigate "{\"url\":\"$realm/account/verifiable-credentials?kc_locale=$locale\"}"
    await_text '^button.*Issue to Wallet'
    shot "credentials/account-$mode"
    press 'View Issued Credentials'
    await_text 'Campus Wallet'
    shot "credentials/issued-$mode"
done
action=/authentication/required-actions/verifiable_credential_offer
admin "$action" | jq '.enabled=false' | admin "$action" -X PUT --data-binary @-
attach
tall
call Page.navigate "{\"url\":\"$realm/account/verifiable-credentials?kc_locale=en\"}"
await_text '^button.*View Issued Credentials'
if grep -q 'Issue to Wallet' "$run/tree"; then exit 1; fi
press 'View Issued Credentials'
await_text 'Campus Wallet'
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/$tab" viewer
await_text 'campus_jwt'
await_text 'Issued At'
if grep -Eq '^button.*(Create verifiable credential|Revoke|Send credential offer|Update)' "$run/tree"; then exit 1; fi
shot credentials/viewer-issued
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/$tab" wilson
await_text 'campus_jwt'
for view in realm tokens client scope mapper granted; do
    case "$view" in
        realm) route="realm-settings/general"; text='Verifiable Credentials' ;;
        tokens) route="realm-settings/tokens"; text='Credential Offer Lifespan' ;;
        client) route="clients/$wallet/advanced"; text='Enable OID4VCI' ;;
        scope) route="client-scopes/$scope/settings"; text='Credential Configuration ID' ;;
        mapper) route="client-scopes/$scope/mappers"; text='surname' ;;
        granted) route=$tab; text='campus_jwt' ;;
    esac
    for mode in dark rtl; do
        themed "$mode"
            call Page.navigate "{\"url\":\"${page}?kc_locale=$locale#/campus/$route\"}"
        if [[ $view == tokens ]]; then await_text '^heading.*OID4VCI attributes'; scroll_by 20000; fi
            await_text "$text"
            if [[ $view == mapper ]]; then press campus; await_text '^textbox.*Static Claim Value'; fi
            shot "credentials/$view-$mode"
    done
done
printf 'Wallet redeemed the displayed offer.\n'
