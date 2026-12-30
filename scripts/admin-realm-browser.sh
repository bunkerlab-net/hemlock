#!/usr/bin/env bash
# Walk the settings, sessions and event logs of a disposable realm through Chromium's accessibility tree.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-28706}
declare run url password reply page
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
mkdir -p .tmp/shots/admin-realm "$run/files"
start_inbox() {
    mail_password=$(openssl rand -hex 20)
    mailpit=$(docker run --detach --rm --init --memory 256m --no-healthcheck \
        -p 127.0.0.1::1025 -p 127.0.0.1::8025 -e "MP_SMTP_AUTH=mailer:$mail_password" \
        --entrypoint timeout docker.io/axllent/mailpit:v1.35.1@sha256:1f1a10999bb1ff72519f4d2693b1e08d878dd90f3beeb6abb5ecf1889f960721 \
        1200 /mailpit --smtp 0.0.0.0:1025 --listen 0.0.0.0:8025 --smtp-auth-allow-insecure --smtp-disable-rdns)
    trap 'docker stop -t 1 "$mailpit" >/dev/null || true; cleanup' EXIT
    smtp=$(docker port "$mailpit" 1025/tcp)
    inbox="http://$(docker port "$mailpit" 8025/tcp)"
    curl --retry 5 --retry-all-errors --retry-delay 1 -fs -o /dev/null "$inbox/readyz" || {
        echo 'Mailpit did not start' >&2
        exit 1
    }
}

# Chromium's tree includes both the canvas controls and their text mirror.
secret_absent() {
    tree >"$run/tree"
    if grep -Fq -- "$1" "$run/tree"; then
        echo 'A secret escaped the native dialog' >&2
        exit 1
    fi
}

send_test_mail() {
    scroll_by 20000
    press 'Test connection'
    scroll_by -20000
    await_text '^StaticText.*SMTP connection successful'
    curl -fsS "$inbox/api/v1/messages" | jq -e --argjson count "$1" '
        .messages | length == $count and all(.[]; .To[0].Address == "wilson@example.org" and .From.Address == "admin@example.org")
    ' >/dev/null
    secret_absent "$mail_password"
}

PASSWORD="$password" jq -n '
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     eventsEnabled:true,adminEventsEnabled:true,eventsListeners:["jboss-logging"],
     groups:[{name:"Readers"}],roles:{realm:[{name:"reader"}]},
     users:([{username:"viewer",clientRoles:{"realm-management":["view-realm","view-events","view-users","view-clients"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},{username:"ada"}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))
    }' >"$run/import/campus-realm.json"
BROWSER_TIMEOUT=1200 SERVER_TIMEOUT=1300 START_TIMEOUT=120 launch campus
page=${url%/realms}/admin/campus/console/
shots() {
    [[ ${SHOTS:-yes} == yes ]] || return 0
    local name=admin-realm/$1 offset=${2:-615}
    size 1440 900 1
    scroll_by -20000
    if [[ $1 == validation ]]; then scroll_by 20000; fi
    shot "$name-wide"
    size 720 450 2
    scroll_by $((offset/3))
    if [[ $1 == validation ]]; then scroll_by 20000; fi
    shot "$name-200"
    size 320 225 4
    scroll_by -20000
    if [[ $1 == validation ]]; then scroll_by 20000; else scroll_by "$offset"; fi
    shot "$name-400"
    size 390 844 1
    scroll_by -20000
    if [[ $1 == validation ]]; then scroll_by 20000; fi
    scroll_by $((offset/2))
    shot "$name-phone"
    scroll_by -20000
    tall
}
settings() { open "realm-settings/$1" "$2"; }
readonly_page() {
    if grep -Eq '^(button|switch)[[:space:]]+(Save$|Save[[:space:]]|Delete|Create |Partial |Edit:|Add provider|Test connection|Revocation|Sign out all|Clear (user|admin) events)' "$run/tree"; then shot failure; exit 1; fi
}
first_button() {
    local root n
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "$(jq -nc --argjson id "$root" --arg selector "#access button[aria-label^='$1']" '{nodeId:$id,selector:$selector}')"
    n=$(field nodeId)
    call DOM.focus "{\"nodeId\":$n}"
    key Enter 13
}
save() {
    scroll_by 20000
    press Save
    await_text '^StaticText.*Changes saved'
    scroll_by -20000
}
edit_native() {
    node "dialog $1"
    replace_text "$(printf '%s' "$2" | jq -Rrs '@json | .[1:-1]')"
    node 'dialog button:first-of-type'
    key Enter 13
}
change() {
    settings "$1" "^textbox.*$2"
    node "#access input[aria-label='$2']"
    replace_text "$3"
    save
    settings "$1" "^textbox[[:space:]]+$2[[:space:]]+$3"
    shots "$4"
}
if [[ ${AREA:-all} == all || ${AREA:-} == activity ]]; then
attach
tall
sign_in "${page}#/campus/realm-settings/general" viewer
await_text 'Display name'
readonly_page
shots viewer
for area in login email themes keys/providers events/user localization/locales security-defenses/headers sessions tokens client-policies/profiles user-profile/attributes user-registration; do
    settings "$area" '^button.*General'
    readonly_page
done
open sessions 'Search session'
readonly_page
open events/user-events '^button.*Admin events'
readonly_page
call Network.clearBrowserCookies
fi
attach
tall
sign_in "${page}#/campus/realm-settings/general" wilson
await_text '^button.*Partial export'
call Browser.setDownloadBehavior "{\"behavior\":\"allow\",\"downloadPath\":\"$run/files\"}"
if [[ ${AREA:-all} == all || ${AREA:-} == settings ]]; then
    fill 'Display name' Campus
    save
    settings general '^textbox.*Display name.*Campus'
    shots general
    press 'Partial export'
    await_text '^button.*Export'
    shots export
    press Export
    await_text '^StaticText.*Changes saved'
    printf '%s\n' '{"groups":[{"name":"Visitors"}]}' >"$run/partial.json"
    press 'Partial import'
    node 'dialog input[type=file]'
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"dialog input[type=file]\"}"
    input=$(field nodeId)
    call DOM.setFileInputFiles "{\"nodeId\":$input,\"files\":[\"$run/partial.json\"]}"
    node 'dialog button:first-of-type'
    key Enter 13
    await_text '^button.*Import'
    shots import
    press Import
    await_text 'Visitors'
    press Close
    settings login '^switch.*Remember me'
    press 'Remember me'
    save
    settings login '^switch.*Remember me'
    call Accessibility.getFullAXTree
    jq -e '.result.nodes[] | select(.name.value=="Remember me" and any(.properties[]?; .name=="checked" and .value.value=="true"))' <<<"$reply" >/dev/null
    shots login
    start_inbox
    settings email '^textbox.*From'
    fill 'From *' admin@example.org
    fill Host 127.0.0.1
    fill Port "${smtp##*:}"
    press Authentication
    fill Username mailer
    press 'Edit: Password'
    edit_native 'input[type=password]' "$mail_password"
    secret_absent "$mail_password"
    send_test_mail 1
    fill 'From *' not-an-address
    scroll_by 20000
    press Save
    scroll_by -20000
    await_text 'Invalid sender address'
    secret_absent "$mail_password"
    fill 'From *' admin@example.org
    save
    settings email '^textbox.*Host.*127.0.0.1'
    secret_absent "$mail_password"
    send_test_mail 2
    shots email
    settings themes '^button.*Login theme:'
    first_button 'Login theme:'
    await_text '^button.*Hemlock.v2'
    press Hemlock.v2
    save
    settings themes '^button.*Login theme: Hemlock.v2'
    shots themes
    change security-defenses/headers 'X-Frame-Options' DENY headers
    change security-defenses/brute-force 'Max login failures' 7 brute-force
    settings sessions '^textbox.*Login timeout'
    fill 'Login timeout' 0
    press Save
    await_text '^textbox.*Login timeout.*cannot be 0'
    shots validation 1960
    fill 'Login timeout' 900
    save
    change sessions 'SSO Session Idle' 1801 sessions-settings
    change tokens 'Access Token Lifespan' 301 tokens
    settings user-registration '^button.*Default groups'
    shots registration
    press 'Default groups'
    await_text '^button.*Add'
    press Add
    press 'Add: Readers'
    press Confirm
    await_text '^button.*Remove: Readers'
    open groups/defaults '^button.*Remove: Readers'
    shots registration-groups 200
    press 'Remove: Readers'
    press Confirm
    await_text '^StaticText.*saved'
    settings user-registration '^button.*Default roles'
    press 'Default roles'
    await_text '^button.*Add associated roles'
    press 'Add associated roles'
    press 'Assign role: reader'
    await_text '^button.*Unassign: reader'
    open roles/defaults '^button.*Unassign: reader'
    shots registration-roles 200
    press 'Unassign: reader'
    press Confirm
    await_text '^StaticText.*saved'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == keys ]]; then
    settings keys/list '^button.*Passive keys'
    shots keys
    press 'Public key'
    await_text '^button.*Back'
    shots public-key 600
    press Back
    await_text '^button.*Certificate'
    press Certificate
    await_text '^button.*Back'
    shots certificate 600
    press Back
    await_text '^button.*Passive keys'
    press 'Passive keys'
    press 'Disabled keys'
    press 'Active keys'
    press Providers
    await_text '^button.*Add provider'
    shots providers
    press 'Add provider'
    await_text '^button.*aes-generated'
    shots provider-types
    openssl req -x509 -newkey rsa:2048 -noenc -days 1 -subj '/CN=campus-browser' \
        -keyout "$run/private-material" -out "$run/public-certificate" 2>/dev/null
    certificate=$(openssl x509 -in "$run/public-certificate" -outform DER | openssl base64 -A)
    private_sample=$(sed -n '3p' "$run/private-material")
    press rsa
    fill Name campus-browser
    fill Priority 150
    press 'Edit: Private RSA Key'
    edit_native textarea "$(<"$run/private-material")"
    secret_absent "$private_sample"
    first_button 'Edit: X509 Certificate'
    edit_native textarea invalid
    press Save
    await_text 'Failed to decode certificate'
    secret_absent "$private_sample"
    first_button 'Edit: X509 Certificate'
    edit_native textarea "$(<"$run/public-certificate")"
    save
    settings keys/list '^button.*campus-browser'
    secret_absent "$private_sample"
    curl -fsS "$url/campus/protocol/openid-connect/certs" | jq -e --arg cert "$certificate" '
        any(.keys[]; .kty == "RSA" and .use == "sig" and .x5c[0] == $cert and .d == null)
    ' >/dev/null
    shots imported-key
    settings keys/providers '^button.*campus-browser'
    press campus-browser
    await_text '^textbox.*Priority.*150'
    secret_absent "$private_sample"
    shots imported-provider
    press Revert
    press 'Add provider'

    press aes-generated
    await_text '^textbox.*Name'
    fill Name circulation
    fill Priority 15
    shots provider
    save
    settings keys/providers '^button.*circulation'
    press circulation
    await_text '^textbox.*Priority.*15'
    fill Priority 16
    save
    press 'Delete: circulation'
    press Confirm
    await_text '^StaticText.*Changes saved'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == language ]]; then
    settings localization/locales '^switch.*Internationalization'
    shots locales
    press 'Add: Supported locales'
    first_button 'Supported locales 3:'
    press de
    save
    settings localization/locales '^button.*Supported locales.*de'
    settings localization/overrides '^button.*Add translation'
    shots overrides
    press 'Add translation'
    fill Key greeting
    press 'Edit: Value *'
    edit_native textarea Welcome
    shots translation
    save
    settings localization/overrides Welcome
    press Edit
    first_button 'Edit: Value'
    edit_native textarea Hello
    save
    await_text Hello
    settings localization/bundles '^button.*Theme'
    first_button 'Theme *:'
    press Hemlock
    press Search
    await_text '^heading.*auth-'
    fill 'Has words' greeting
    await_text '^StaticText.*Hello'
    shots bundles
    settings localization/overrides Hello
    press Delete
    press Confirm
    await_text '^StaticText.*Changes saved'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == policies ]]; then
    settings client-policies/profiles '^button.*Create client profile'
    shots profiles
    press 'Create client profile'
    fill Name reader-profile
    fill Description Readers
    shots profile
    save
    settings client-policies/profiles '^button.*reader-profile'
    press reader-profile
    press 'Add executor'
    await_text '^button.*pkce-enforcer'
    shots executors
    press pkce-enforcer
    shots executor
    save
    settings client-policies/policies '^button.*Create client policy'
    shots policies
    press 'Create client policy'
    fill Name readers
    first_button 'Client profiles:'
    press reader-profile
    shots policy
    save
    settings client-policies/policies '^button.*readers'
    press readers
    press 'Add condition'
    await_text '^button.*any-client'
    shots conditions
    press any-client
    shots condition
    save
    press readers
    await_text '^button.*any-client'
    press Revert
    press 'JSON editor'
    await_text '^button.*Edit: JSON editor'
    shots policies-json 585
    first_button 'Edit: JSON editor'
    edit_native textarea '{"policies":[{"name":"readers","description":"Approved readers","conditions":[{"condition":"any-client","configuration":{}}],"profiles":["reader-profile"],"enabled":false}]}'
    save
    settings client-policies/policies 'Approved readers'
    press 'Delete: readers'
    press Confirm
    await_text '^StaticText.*Changes saved'
    settings client-policies/profiles '^button.*reader-profile'
    press 'Delete: reader-profile'
    press Confirm
    await_text '^StaticText.*Changes saved'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == profile ]]; then
    settings user-profile/attributes-group '^button.*Create attributes group'
    shots attribute-groups
    press 'Create attributes group'
    fill Name membership
    fill 'Display name' Membership
    shots attribute-group
    save
    settings user-profile/attributes '^button.*Create attribute'
    shots attributes
    press 'Create attribute'
    fill Name membershipCode
    fill 'Display name' Membership
    first_button 'Attribute group:'
    press membership
    shots attribute
    save
    settings user-profile/attributes '^button.*membershipCode'
    press membershipCode
    await_text '^textbox.*membershipCode'
    scroll_by 20000
    await_text '^button.*Add validator'
    press 'Add validator'
    scroll_by -20000
    await_text '^button.*length'
    shots validators
    press length
    fill 'Minimum length' 1
    fill 'Maximum length' 24
    shots validator
    save
    settings user-profile/json-editor '^button.*Edit: JSON editor'
    shots profile-json 585
    first_button 'Edit: JSON editor'
    node 'dialog textarea'
    call Accessibility.getFullAXTree
    jq -e '.result.nodes[] | select(.role.value=="textbox" and (.value.value // "" | contains("membershipCode") and contains("length") and contains("24")))' <<<"$reply" >/dev/null
    node 'dialog button:first-of-type'
    key Enter 13
    save
    settings user-profile/attributes '^button.*membershipCode'
    press 'Delete: membershipCode'
    press Confirm
    await_text '^StaticText.*Changes saved'
    settings user-profile/attributes-group '^button.*membership'
    press 'Delete: membership'
    press Confirm
    await_text '^StaticText.*Changes saved'
fi
if [[ ${AREA:-all} == all || ${AREA:-} == activity ]]; then
    settings events/listeners '^button.*Event listeners:'
    press 'Add: Event listeners'
    first_button 'Event listeners 2:'
    await_text '^button.*Email'
    if grep -Fq 'workflow-event-listener' "$run/tree"; then exit 1; fi
    press Email
    save
    settings events/listeners '^button.*Event listeners.*Email'
    shots listeners
    press 'Remove Event listeners 2'
    save
    change events/user Expiration 3600 user-event-settings
    settings events/admin '^switch.*Include representation'
    press 'Include representation'
    save
    settings events/admin '^switch.*Include representation'
    call Accessibility.getFullAXTree
    jq -e '.result.nodes[] | select(.name.value=="Include representation" and any(.properties[]?; .name=="checked" and .value.value=="true"))' <<<"$reply" >/dev/null
    shots admin-event-settings
    open events/user-events '^button.*Details'
    first_button Details
    shots user-events 440
    press Search
    await_text '^textbox.*User ID'
    shots user-event-search 430
    fill 'IP address' 127.0.0.1
    press Search
    open events/admin-events '^button.*Details'
    first_button Details
    shots admin-events 440
    press Search
    await_text '^textbox.*Resource path'
    shots admin-event-search 430
    open users '^button.*wilson'
    press wilson
    press Events
    await_text '^button.*Admin events'
    shots user-history 590
    press 'Admin events'
    await_text '^button.*User events'
    shots user-admin-history 590
    open sessions 'Search session'
    shots sessions 412
    press viewer
    await_text '^heading.*viewer'
    open sessions 'Search session'
    fill 'Search session' viewer
    start=$SECONDS
    while tree >"$run/tree" && grep -Eq '^button.*wilson' "$run/tree"; do
        if (( SECONDS - start >= 12 )); then shot failure; exit 1; fi
    done
    await_text '^button.*viewer'
    if grep -Eq '^button[[:space:]]+User[[:space:]]' "$run/tree"; then exit 1; fi
    press 'Offline'
    await_text 'No results'
    press 'Regular SSO'
    await_text '^button.*viewer'
    press 'Sign out'
    press Confirm
    await_text '^StaticText.*Changes saved'
    press Revocation
    await_text '^button.*Set to now'
    shots revocation 490
    press Push
    press Confirm
    await_text '^StaticText.*Changes saved'
    press Revocation
    await_text '^button.*Set to now'
    press Clear
    press Confirm
    await_text '^StaticText.*Changes saved'
    for kind in user admin; do
        settings "events/$kind" '^switch.*Save events'
        scroll_by 100000
        await_text "^button.*Clear $kind events"
        press "Clear $kind events"
        press Confirm
        await_text '^StaticText.*Changes saved'
    done
fi
attach
if [[ ${AREA:-all} == all ]]; then
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/realm-settings/general\"}"
await_text '^textbox.*campus'
scroll_by 300
shot admin-realm/rtl-dark
fi
printf 'Realm settings, sessions and events passed\n'
