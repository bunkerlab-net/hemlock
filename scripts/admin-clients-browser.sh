#!/usr/bin/env bash
# Exercise the admin client pages on a disposable SQLite realm, without page scripts.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-28703}
declare run url password reply page
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
mkdir -p .tmp/shots/admin-console-clients "$run/files"
PASSWORD="$password" jq -n '
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     roles:{realm:[{name:"students"}],client:{archive:[{name:"curator"}]}},
     clientScopes:[{name:"cataloguing",protocol:"openid-connect"},{name:"ordering",protocol:"openid-connect"}],
     clients:([{clientId:"archive",protocol:"openid-connect",enabled:true,publicClient:false,serviceAccountsEnabled:true,
                defaultClientScopes:["cataloguing"],optionalClientScopes:["ordering"]},
               {clientId:"library",protocol:"saml",enabled:true,publicClient:false}]+
              [range(22)|{clientId:("reader-"+tostring),enabled:true,publicClient:true,protocol:"openid-connect"}]),
     users:([{username:"viewer",clientRoles:{"realm-management":["view-clients"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}}, {username:"ada"}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))
    }' >"$run/import/campus-realm.json"
if [[ ${AREA:-} == types ]]; then export HEMLOCK_FEATURES=client-types; fi
BROWSER_TIMEOUT=720 SERVER_TIMEOUT=800 START_TIMEOUT=120 launch campus
page=${url%/realms}/admin/campus/console/
shots() {
    [[ ${SHOTS:-yes} == yes ]] || return 0
    local name=admin-console-clients/$1 offset=${2:-0}
    size 1440 900 1
    scroll_by -6000
    if [[ $1 == Generated-* ]]; then scroll_by 6000; fi
    shot "$name-wide"
    size 720 450 2
    scroll_by $((offset/2))
    shot "$name-zoom"
    size 320 225 4
    scroll_by -6000
    scroll_by "$offset"
    shot "$name-400"
    size 390 844 1
    scroll_by -6000
    if [[ $1 == Generated-* ]]; then scroll_by 6000; fi
    shot "$name-phone"
    scroll_by -6000
    tall
}
clients() { open clients '^button.*archive'; }
client() { clients; press "$1"; await_text "^heading.*$1"; }
saved() {
    scroll_by 8000
    press Save
    await_text '^StaticText.*(Changes saved|updated|created|successfully)'
    scroll_by -8000
}
readonly_page() {
    if grep -Eq '^(button|switch)[[:space:]]+(Save|Delete|Assign role|Unassign|Create |Import |Regenerate|Generate RSA|Show[[:space:]]|By configuration|From predefined|Remove:|Add client scope|Sign out)' "$run/tree"; then shot failure; exit 1; fi
}
choose_file() {
    local root input
    node 'dialog input[type=file]'
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"dialog input[type=file]\"}"
    input=$(field nodeId)
    call DOM.setFileInputFiles "{\"nodeId\":$input,\"files\":[\"$1\"]}"
}
submit_dialog() { node 'dialog button:first-of-type'; key Enter 13; }
secret() {
    # Read only the native dialog's textbox. Never record the secret in a screenshot or a command line.
    node 'dialog input[readonly]'
    call Accessibility.getFullAXTree
    jq -jer '.result.nodes[]|select(.role.value=="textbox" and .name.value=="Client Secret")|.value.value' <<<"$reply" |
        curl -fs --data grant_type=client_credentials --data client_id=circulation --data-urlencode client_secret@-         "$url/campus/protocol/openid-connect/token" | jq -e '.access_token != null' >/dev/null
    submit_dialog
    node 'dialog button:last-of-type'
    key Enter 13
}
attach
tall
sign_in "${page}#/campus/clients" viewer
await_text '^button.*archive'
readonly_page
press archive
await_text '^heading.*archive'
readonly_page
for tab in Keys Credentials Roles 'Client scopes' Sessions Advanced 'Download adapter config'; do
    press "$tab"
    await_text "^heading.*$tab"
    readonly_page
done
open client-scopes '^button.*cataloguing'
readonly_page
if grep -Eq '^button.*Assigned type:' "$run/tree"; then shot failure; exit 1; fi
press cataloguing
await_text '^heading.*cataloguing'
readonly_page
if grep -Eq '^button.*Type \*:' "$run/tree"; then shot failure; exit 1; fi
for tab in Mappers Scope; do press "$tab"; await_text "^heading.*$tab"; readonly_page; done
open clients/add-client 'Access denied'
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/clients" wilson
await_text '^button.*Create client'
if [[ ${AREA:-} == types ]]; then
    press 'Create client'
    await_text '^button.*Client type:'
    fill 'Client ID' dispatch
    node "#access button[aria-label^='Client type:']"
    key Enter 13
    press service-account
    press Next
    await_text 'Service account roles'
    press Next
    await_text '^textbox.*Root URL'
    saved
    client dispatch
    await_text 'Client type: service-account'
    fill Name Delivery
    saved
    printf 'Client type selection and update passed\n'
    exit 0
fi
shots clients 165
press Next
await_text '^button.*Previous'
press Previous
await_text '^button.*archive'
fill 'Search for client' archive
start=$SECONDS
until tree >"$run/tree" && [[ $(grep -c '^row' "$run/tree") == 2 ]]; do
    if (( SECONDS - start >= 12 )); then shot failure; exit 1; fi
done
await_text '^button.*archive'
press archive
await_text '^textbox.*Client ID'
shots settings 565
if [[ ${AREA:-all} == all || ${AREA:-} == settings ]]; then
press Enabled
saved
press Enabled
saved
press Advanced
await_text '^heading.*Advanced'
shots advanced 565
press 'Access token signature algorithm: Select an option'
await_text '^button.*RS256'
shots signing-choices 145
press RS256
press 'ID token encryption key management algorithm: Select an option'
press RSA-OAEP
press 'ID token encryption content encryption algorithm: Select an option'
press A128GCM
press 'User info signed response algorithm: Select an option'
press PS256
press 'Request object signature algorithm: Select an option'
press None
fill 'Logo URL' https://example.org/logo.svg
saved
await_text '^button.*Access token signature algorithm: RS256'
await_text '^button.*ID token encryption key management algorithm: RSA-OAEP'
await_text '^button.*ID token encryption content encryption algorithm: A128GCM'
press Sessions
await_text '^heading.*Sessions'
shots sessions 550
press Offline
await_text '^heading.*Offline'
clients
fi
if [[ ${AREA:-all} == all || ${AREA:-} == create ]]; then
clients
press 'Create client'
await_text '^textbox.*Client ID'
if grep -Eq '^button.*Client type:' "$run/tree"; then shot failure; exit 1; fi
shots general 150
fill 'Client ID' circulation
press Next
await_text '^switch.*Client authentication'
shots capabilities 165
press 'Client authentication'
press 'Service account roles'
press Next
await_text '^textbox.*Root URL'
shots login 165
fill 'Root URL' https://library.example.org
fill 'Valid redirect URIs' https://library.example.org/return
saved
client circulation
press Credentials
await_text '^button.*Regenerate'
shots credentials 565
press Show
secret
press Regenerate
press Confirm
secret
press Generate
press Confirm
node 'dialog input[readonly]'
node 'dialog button:last-of-type'
key Enter 13
press 'Client Authenticator *: Client Id and Secret'
press 'Signed JWT'
saved
press 'Client Authenticator *: Signed JWT'
press 'Client Id and Secret'
saved
press Roles
press 'Create role'
await_text '^textbox.*Name'
shots role-create 565
fill Name librarian
saved
await_text '^button.*librarian'
shots roles 565
press librarian
await_text '^button.*Associated roles'
shots role 565
press 'Associated roles'
await_text '^button.*Add associated roles'
shots composites 565
press 'Add associated roles'
press 'Assign role: students'
await_text '^StaticText.*saved'
press Back
press 'Service account roles'
await_text '^button.*Assign role'
shots service 565
press 'Assign role'
press 'Assign role: students'
await_text '^button.*Unassign: students'
press 'Unassign: students'
press Confirm
await_text '^StaticText.*saved'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == saml ]]; then
clients
press 'Create client'
press 'Client type *: OpenID Connect'
press SAML
fill 'Client ID' catalogue
press Next
await_text '^textbox.*Master SAML'
shots saml-login 165
fill 'Master SAML' https://catalogue.example.org/saml
saved
client catalogue
shots saml-settings 520
scroll_by 1700
press 'Client signature required'
saved
press Keys
await_text '^button.*Encryption'
shots saml-keys 520
press Encryption
await_text '^heading.*Encryption'
press Advanced
await_text '^heading.*Advanced'
shots saml-advanced 520
press 'Client scopes'
press Evaluate
press 'User: Select an option'
press ada
press 'Generated SAML response'
await_text '^StaticText.*(Response|Assertion)'
shots saml-response 735
clients
fi
if [[ ${AREA:-all} == all || ${AREA:-} == import ]]; then
printf '%s\n' '{"clientId":"imported","protocol":"openid-connect","publicClient":true}' >"$run/client.json"
clients
press 'Import client'
await_text '^button.*Import file'
press 'Import file'
choose_file "$run/client.json"
submit_dialog
await_text '^button.*Import$|^StaticText.*imported'
shots import 165
press Import
await_text '^button.*imported'
press 'Delete imported'
press Confirm
await_text '^button.*archive'
open client-scopes '^button.*cataloguing'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == scopes ]]; then
open client-scopes '^button.*cataloguing'
shots scopes 365
press 'Assigned type: None: cataloguing'
press Default
await_text '^button.*Assigned type: Default: cataloguing'
press 'Select cataloguing'
press 'Select ordering'
press 'Assigned type (2)'
await_text '^button.*Optional'
shots scope-types 160
press Optional
await_text '^button.*Assigned type: Optional: ordering'
await_text '^button.*Assigned type: Optional: cataloguing'
press 'Select cataloguing'
press 'Select ordering'
press 'Assigned type (2)'
press None
await_text '^button.*Assigned type: None: ordering'
await_text '^button.*Assigned type: None: cataloguing'
press 'Create client scope'
await_text '^textbox.*Name'
shots scope-create 160
fill Name circulation-read
saved
press circulation-read
await_text '^textbox.*Name'
shots scope-settings 520
press 'Type *: None'
press Default
saved
await_text '^button.*Type \*: Default'
press 'Type *: Default'
press Optional
press 'Display on consent screen'
saved
await_text '^button.*Type \*: Optional'
press 'Type *: Optional'
press None
saved
await_text '^button.*Type \*: None'
press Scope
press 'Assign role'
press 'Assign role: students'
await_text '^button.*Unassign: students'
shots scope-roles 365
press 'Unassign: students'
press Confirm
await_text '^StaticText.*saved'
if [[ ${AREA:-all} == all ]]; then client circulation; else client archive; fi
press 'Client scopes'
await_text '^button.*Add client scope'
shots assigned 565
press 'Add client scope'
await_text '^button.*Optional: circulation-read'
shots available 565
press 'Optional: circulation-read'
press 'Remove: circulation-read'
press Confirm
await_text '^StaticText.*saved'
press 'Add client scope'
press 'Default: circulation-read'
await_text '^button.*Remove: circulation-read'
press Evaluate
await_text '^button.*Effective protocol mappers'
shots evaluation 565
press 'Effective protocol mappers'
await_text '^StaticText.*\['
press 'Effective role scope mappings'
press 'User: Select an option'
press ada
for kind in 'Generated access token' 'Generated ID token' 'Generated user info'; do
    press "$kind"
    await_text '^StaticText.*\{'
    shots "${kind// /-}" 6000
done
press Back
press Scope
press 'Assign role'
press 'Assign role: students'
await_text '^button.*Unassign: students'
shots dedicated 565
press 'Unassign: students'
press Confirm
await_text '^StaticText.*saved'
open client-scopes '^button.*circulation-read'
press circulation-read
press Mappers
await_text '^heading.*Mappers'
shots mappers 365
if [[ ${AREA:-all} == scopes ]]; then exit 0; fi
press 'By configuration'
await_text '^button.*Hardcoded claim'
shots mapper-types 365
press 'Hardcoded claim'
await_text '^textbox.*Token Claim Name'
shots mapper 365
await_text '^StaticText.*Hardcoded claim'
fill Name cards
fill 'Token Claim Name' cards
fill 'Claim value' library
saved
press cards
fill 'Claim value' renew
saved
press 'Delete: cards'
press Confirm
await_text '^StaticText.*saved'
if [[ ${AREA:-all} == all ]]; then client circulation; else client archive; fi
press Keys
await_text '^button.*Generate RSA keys'
shots keys 565
call Browser.setDownloadBehavior "{\"behavior\":\"allow\",\"downloadPath\":\"$run/files\"}"
press 'Generate RSA keys'
node 'dialog input[name=keyPassword]'
replace_text "$password"
node 'dialog input[name=storePassword]'
replace_text "$password"
submit_dialog
await_text '^StaticText.*saved'
press Export
node 'dialog input[name=storePassword]'
replace_text "$password"
submit_dialog
await_text '^StaticText.*saved'
press 'Import keys'
choose_file "$run/files/keystore.p12"
node 'dialog select'
key ArrowDown 40
key ArrowDown 40
key ArrowDown 40
node 'dialog input[name=keyPassword]'
replace_text "$password"
node 'dialog input[name=storePassword]'
replace_text "$password"
submit_dialog
await_text '^StaticText.*saved'
press 'Download adapter config'
await_text '^button.*Download:'
shots installation 565
node "#access button[aria-label^='Download:']"
key Enter 13
press Credentials
press Show
secret
fi
attach
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/clients\"}"
await_text '^button.*archive'
shot admin-console-clients/rtl-dark
printf 'Clients and client scopes passed\n'
