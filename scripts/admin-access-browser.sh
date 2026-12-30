#!/usr/bin/env bash
# Drive the admin controls with Chromium's accessibility tree. Log in through the resulting realm, not a test double.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck disable=SC1091
. scripts/clean-settings.sh
PORT=${PORT:-28716}
declare page run url password ldap_port session
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
# shellcheck disable=SC1091
. scripts/directory-fixture.sh
ldap=
trap 'if [[ -n $ldap ]]; then stop_directory; fi; cleanup' EXIT
trap 'exit 130' INT TERM
mkdir -p .tmp/shots/admin-access
part() { [[ ${AREA:-all} == all || ${AREA:-} == "$1" ]]; }
if part stores; then start_directory 40; fi

page=${url%/realms}/admin/campus/console/
callback=$url/campus
peer_secret=$(openssl rand -hex 20)
PASSWORD="$password" jq -n --arg redirect "$callback" '
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     eventsEnabled:true,adminEventsEnabled:true,organizationsEnabled:true,
     clients:[{clientId:"walk",enabled:true,protocol:"openid-connect",publicClient:true,redirectUris:[$redirect]}],
     users:([{username:"viewer",clientRoles:{"realm-management":["view-realm","view-identity-providers","view-events","view-users","view-clients","view-authorization"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},{username:"ada"}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))
    }' >"$run/import/campus-realm.json"
PASSWORD="$password" PEER_SECRET="$peer_secret" jq -n --arg redirect "$url/campus/broker/partner/endpoint" '
    {realm:"colleague",enabled:true,sslRequired:"none",
     clients:[{clientId:"campus",secret:env.PEER_SECRET,protocol:"openid-connect",enabled:true,redirectUris:[$redirect]}],
     users:[{username:"visitor",enabled:true,email:"visitor@example.org",emailVerified:true,firstName:"Jean",lastName:"King",
             credentials:[{type:"password",value:env.PASSWORD,temporary:false}]}]}' >"$run/import/colleague-realm.json"
BROWSER_TIMEOUT=1500 SERVER_TIMEOUT=1600 START_TIMEOUT=120 launch campus

shots() {
    [[ ${SHOTS:-yes} == yes ]] || return 0
    local name=admin-access/$1 offset=${2:-620}
    size 1440 900 1
    scroll_by -60000
    if (( offset > 850 )); then scroll_by $((offset/2)); fi
    shot "$name-wide"
    size 720 450 2
    scroll_by -60000
    scroll_by $((offset > 850 ? 3*offset/4 : offset/3))
    shot "$name-200"
    size 320 225 4
    scroll_by -60000
    scroll_by "$offset"
    shot "$name-400"
    size 390 844 1
    scroll_by -60000
    scroll_by $((offset > 850 ? 3*offset/4 : offset/2))
    shot "$name-phone"
    scroll_by -60000
    tall
}

# The controls of a tall form enter the mirror as they come into view.
reach() {
    local selector=$1 root n after last=0
    for after in {0..20}; do
        call DOM.getDocument
        root=$(field root.nodeId)
        call DOM.querySelector "$(jq -nc --argjson root "$root" --arg s "#access $selector" '{nodeId:$root,selector:$s}')" || continue
        n=$(field nodeId)
        if [[ $n != 0 ]]; then
            call DOM.focus "{\"nodeId\":$n}" || continue
            return
        fi
        if (( after == 0 )); then scroll_by -60000; else scroll_by 1100; fi
        tree >"$run/seen"
        if (( after > 1 )) && cmp -s "$run/seen" "$run/last"; then last=$((last+1)); else last=0; fi
        cp "$run/seen" "$run/last"
        if (( last >= 2 )); then break; fi
    done
    node "#access $selector"
}
click() { printf 'Choose %s\n' "$1"; reach "button[aria-label='$1']"; key Enter 13; }
prefix() { reach "button[aria-label^='$1']"; key Enter 13; }
button_like() { reach "button[aria-label*='$1'][aria-label$='$2']"; key Enter 13; }
write_input() { reach "input[aria-label^='$1']"; replace_text "$2"; }
choose() { prefix "$1"; press "$2"; }
submit_dialog() { node 'dialog button:first-of-type'; key Enter 13; }
no_secret() {
    tree >"$run/tree"
    if grep -Fq -- "$1" "$run/tree"; then echo 'Secret escaped the native dialog' >&2; exit 1; fi
}
# Frontend node IDs expire on DOM.getDocument. Backend IDs identify the element itself.
focused() {
    local root n
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"$1:focus\"}"
    n=$(field nodeId)
    if [[ $n == 0 ]]; then
        echo "Lost focus on $1 at ${3:-entry}" >&2
        if [[ $1 != 'dialog input' ]]; then shot failure; fi
        exit 1
    fi
    call DOM.describeNode "{\"nodeId\":$n}"
    if [[ -n ${2:-} && $(field node.backendNodeId) != "$2" ]]; then echo "Replaced $1" >&2; exit 1; fi
}
resize_typing() {
    local selector=$1 value=$2 original
    focused "$selector"
    original=$(field node.backendNodeId)
    # Insert at the start after a resize. Replace the marker after zooming.
    replace_text "!${value:2}"
    key Home 36
    focused "$selector" "$original" editing
    size 390 460 1
    focused "$selector" "$original" phone
    call Input.insertText "{\"text\":\"${value:0:1}\"}"
    call Input.dispatchKeyEvent '{"type":"rawKeyDown","key":"ArrowRight","code":"ArrowRight","windowsVirtualKeyCode":39,"modifiers":8}'
    call Input.dispatchKeyEvent '{"type":"keyUp","key":"ArrowRight","code":"ArrowRight","windowsVirtualKeyCode":39}'
    size 320 225 4
    focused "$selector" "$original" zoom
    call Input.insertText "{\"text\":\"${value:1:1}\"}"
    tall
    focused "$selector" "$original" tall
}
seal() {
    prefix "Edit: $1"
    node 'dialog input[type=password]'
    if [[ $1 == 'Client Secret' ]]; then resize_typing 'dialog input' "$2"; else replace_text "$2"; fi
    submit_dialog
    no_secret "$2"
}
select_file() {
    local root input
    node 'dialog input[type=file]'
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"dialog input[type=file]\"}"
    input=$(field nodeId)
    call DOM.setFileInputFiles "{\"nodeId\":$input,\"files\":[\"$1\"]}"
    submit_dialog
}
saved() { await_text '^StaticText.*Changes saved'; scroll_by -60000; }
save() { click Save; saved; }
confirm() { press Confirm; saved; }
readonly_page() {
    tree >"$run/tree"
    if grep -Eq $'^(button|switch)\t(Save\t|Delete\t|Create |Edit:|Add provider|Add execution|Add sub-flow|Add policy|Add mapper|Bind flow|Test connection|Test authentication|Sync all users|Manage priority|Manage display)' "$run/tree"; then shot failure; exit 1; fi
}
admin() {
    local token
    token=$(curl -fsS "$url/campus/protocol/openid-connect/token" -d grant_type=password -d client_id=admin-cli -d username=wilson --data-urlencode "password=$password" | jq -er .access_token)
    curl -fsS -H "Authorization: Bearer $token" "${url%/realms}/admin/$1" "${@:2}"
}
# Each login has its own cookie jar. A successful code exchange and userinfo prove who signed in.
login_through() {
    local who=$1 password=$2 hint=${3:-} previous=$session context target start=$SECONDS returned code auth token
    session=
    call Target.createBrowserContext
    context=$(field browserContextId)
    call Target.createTarget "{\"url\":\"about:blank\",\"browserContextId\":\"$context\"}"
    target=$(field targetId)
    call Target.attachToTarget "{\"targetId\":\"$target\",\"flatten\":true}"
    session=",\"sessionId\":\"$(field sessionId)\""
    call Page.bringToFront
    auth="$url/campus/protocol/openid-connect/auth?client_id=walk&response_type=code&redirect_uri=$callback&scope=openid%20profile&state=returning"
    printf 'Signing in: %s\n' "$who"
    sign_in "$auth$hint" "$who"
    while :; do
        call Target.getTargetInfo "{\"targetId\":\"$target\"}"
        returned=$(field targetInfo.url)
        if [[ $returned == "$callback?"* && $returned == *'code='* ]]; then break; fi
        if (( SECONDS-start >= 16 )); then shot failure; echo "No code for $who" >&2; exit 1; fi
    done
    code=${returned#*code=}
    token=$(curl -fsS "$url/campus/protocol/openid-connect/token" -d client_id=walk -d grant_type=authorization_code --data-urlencode "redirect_uri=$callback" --data-urlencode "code=${code%%&*}" | jq -er .access_token)
    curl -fsS "$url/campus/protocol/openid-connect/userinfo" -H "Authorization: Bearer $token" | jq -e --arg who "$who" '.preferred_username==$who' >/dev/null
    session=
    call Target.disposeBrowserContext "{\"browserContextId\":\"$context\"}"
    session=$previous
    call Page.bringToFront
    printf 'Signed in: %s\n' "$who"
}

attach
tall
sign_in "${page}#/campus/authentication" viewer
await_text '^button.*browser'
readonly_page
shots viewer
for location in 'authentication/required-actions' 'authentication/policies' identity-providers user-federation; do
    open "$location" 'Search for provider|Update Password|Password policy'
    readonly_page
done
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/authentication" wilson
await_text '^button.*Create flow'

flows() { open authentication '^button.*Create flow'; }
flow() { flows; click "$1"; await_text '^button.*Duplicate flow'; }
add_execution() {
    click 'Add execution'
    await_text 'Search'
    node "#access input[aria-label^='Search']"
    resize_typing '#access input' "$1"
    await_text "^textbox.*Search.*$1"
    click "$1"
    saved
}
requirement() {
    button_like "$1:" "$2"
    choose Requirement "$3"
    save
}
if part flows; then
    shots flows
    click browser
    await_text '^button.*Duplicate flow'
    if grep -Eq '^button[[:space:]]+(Delete|Edit flow|Add execution|Add sub-flow)' "$run/tree"; then exit 1; fi
    shots built-in
    click 'Duplicate flow'
    write_input 'Flow name' Garden
    shots duplicate
    save
    flow Garden
    click 'Edit flow'
    write_input Description Temporary
    save
    flow Garden
    await_text Temporary
    click Delete
    shots delete-flow
    confirm
    flows
    click 'Create flow'
    await_text '^textbox.*Flow name'
    node '#reading h1'
    focused '#reading h1'
    heading=$(field node.backendNodeId)
    size 320 225 4
    focused '#reading h1' "$heading"
    tall
    focused '#reading h1' "$heading"
    write_input 'Flow name' browser
    click Create
    await_text '^textbox.*Flow name.*already exists'
    shots flow-error
    reach "input[aria-label^='Flow name']"
    resize_typing '#access input' MainGate
    await_text '^textbox.*Flow name.*MainGate'
    write_input Description 'Password and cookie'
    shots create-flow
    click Create
    saved
    click 'Add sub-flow'
    write_input Name Passwords
    shots add-subflow
    save
    requirement Disabled Passwords Alternative
    add_execution Cookie
    requirement Disabled Cookie Alternative
    button_like '↑:' Cookie
    saved
    flow MainGate
    await_text '^button.*1 +Cookie'
    button_like '2 ' Passwords
    shots subflow
    click 'Edit info'
    write_input Description 'Password challenge'
    save
    add_execution 'Username Password Form'
    button_like '3 ' 'Username Password Form'
    click 'Move to'
    choose 'Flow name' Passwords
    shots nest
    save
    flow MainGate
    await_text '^button.*2\.1 +Username Password Form'
    shots steps
    click 'Diagram view'
    shots diagram
    click 'Table view'
    button_like '2.1 ' 'Username Password Form'
    click Configure
    write_input Alias Challenge
    reach "input[aria-label='Authenticator Reference']"
    replace_text pwd
    shots step-settings
    save
    flow MainGate
    button_like '2.1 ' 'Username Password Form'
    click Configure
    await_text '^textbox.*Challenge'
    click Clear
    confirm
    click 'Add execution'
    await_text '^button.*Cookie'
    shots add-step
    click Cookie
    saved
    button_like '3 ' Cookie
    click Delete
    confirm
    click 'Add sub-flow'
    write_input Name Check
    save
    requirement Disabled Check Conditional
    button_like '3 ' Check
    click 'Add condition'
    await_text '^button.*Condition - user configured'
    shots add-condition
    click 'Condition - user configured'
    saved
    flow MainGate
    await_text '^button.*3\.1 +Condition - user configured'
    shots conditional
    button_like '3 ' Check
    click Delete
    confirm
    click 'Bind flow'
    choose 'Choose binding type' 'Browser flow: browser'
    shots bind
    save
    admin realms/campus | jq -e '.browserFlow=="MainGate"' >/dev/null
    flow MainGate
    if grep -Eq '^button[[:space:]]+Delete' "$run/tree"; then exit 1; fi
    login_through ada "$password"
    flow browser
    click 'Bind flow'
    choose 'Choose binding type' 'Browser flow: MainGate'
    save
fi
if part policies; then
    open authentication/required-actions '^button.*Update Password'
    shots actions
    click 'Update Password'
    write_input 'Maximum Age of Authentication' 420
    shots action-settings
    save
    click 'Update Password'
    await_text '^textbox.*420'
    click Clear
    confirm
    button_like '↓:' 'Update Password'
    saved
    button_like '↑:' 'Update Password'
    saved
    button_like 'Set as default action:' 'Update Password'
    saved
    button_like 'Set as default action:' 'Update Password'
    saved
    button_like 'Enabled:' 'Update Password'
    saved
    button_like 'Enabled:' 'Update Password'
    saved
    open authentication/policies '^button.*Add policy'
    click 'Add policy'
    shots password-types
    click Digits
    write_input Digits 2
    save
    open authentication/policies '^textbox.*Digits.*2'
    shots passwords
    click 'Remove: Digits *'
    save
    open 'authentication/policies?tab=otpPolicy' '^button.*OTP type'
    choose 'OTP type' 'Counter based'
    write_input 'Initial counter' 8
    save
    open 'authentication/policies?tab=otpPolicy' '^textbox.*Initial counter.*8'
    shots hotp
    choose 'OTP type' 'Time based'
    write_input 'OTP Token period' 40
    save
    open 'authentication/policies?tab=otpPolicy' '^textbox.*OTP Token period.*40'
    shots totp
    for policy in webauthnPolicy webauthnPasswordlessPolicy; do
        open "authentication/policies?tab=$policy" '^textbox.*Relying party entity name'
        write_input 'Relying party entity name' Campus
        if [[ $policy == webauthnPasswordlessPolicy ]]; then click 'Enable Passkeys'; fi
        save
        open "authentication/policies?tab=$policy" '^textbox.*Relying party entity name.*Campus'
        shots "$policy"
    done
    open 'authentication/policies?tab=cibaPolicy' '^textbox.*Interval'
    write_input Interval 15
    save
    open 'authentication/policies?tab=cibaPolicy' '^textbox.*Interval.*15'
    shots ciba
fi

if part brokers; then
    open identity-providers '^button.*Add provider'
    click 'Add provider'
    shots catalog
    click 'OpenID Connect v1.0'
    await_text '^textbox.*Alias'
    shots oidc-create
    write_input Alias partner
    write_input 'Client ID' campus
    write_input 'Discovery endpoint' "$url/colleague/.well-known/openid-configuration"
    click Import
    await_text '^textbox.*Authorization URL.*colleague'
    curl -fsS "$url/colleague/.well-known/openid-configuration" >"$run/issuer.json"
    write_input 'Token URL' invalid
    click 'Import file'
    select_file "$run/issuer.json"
    await_text '^textbox.*Token URL.*colleague'
    seal 'Client Secret' "$peer_secret"
    write_input Alias 'bad alias'
    click Save
    await_text 'Empty Space not allowed'
    scroll_by -60000
    await_text '^textbox.*Alias.*Empty Space'
    no_secret "$peer_secret"
    shots provider-error
    write_input Alias partner
    save
    open 'identity-providers/oidc/partner/settings' '^textbox.*Client ID.*campus'
    no_secret "$peer_secret"
    shots oidc
    write_input 'Display name' Colleague
    save
    open 'identity-providers/oidc/partner/settings' '^textbox.*Display name.*Colleague'
    click 'Reload keys'
    await_text 'Keys successfully reloaded'
    login_through visitor "$password" '&kc_idp_hint=partner'
    admin realms/campus/organizations -H 'Content-Type: application/json' -d '{"name":"Scholars"}'
    org=$(admin realms/campus/organizations | jq -er '.[0].id')
    admin "realms/campus/organizations/$org/identity-providers" -H 'Content-Type: application/json' -d '"partner"'
    open 'identity-providers/oidc/partner/organizations' '^button.*Scholars'
    shots provider-organizations
    click Scholars
    click 'Auto membership'
    shots provider-organization
    save
    open 'identity-providers/oidc/partner/organizations' '^button.*Scholars'
    await_text '^StaticText.*Off'
    admin "realms/campus/organizations/$org/identity-providers/partner" | jq -e '.organizationLinks[0].autoMembership==false' >/dev/null
    click Scholars
    click 'Unlink provider'
    confirm
    admin "realms/campus/organizations/$org/identity-providers" | jq -e 'length==0' >/dev/null
    if part flows; then
        open 'identity-providers/oidc/partner/settings' '^textbox.*Display name.*Colleague'
        choose 'Post login flow' MainGate
        save
        flow MainGate
        click 'Specific providers'
        await_text '^button.*partner'
        shots provider-use
        click partner
        await_text '^textbox.*Display name.*Colleague'
    fi
    open 'identity-providers/oidc/partner/mappers' '^button.*Add mapper'
    click 'Add mapper'
    write_input Name region
    choose 'Mapper type' 'Hardcoded User Session Attribute'
    write_input 'User Session Attribute' zone
    write_input 'User Session Attribute Value' north
    shots broker-mapper-create
    save
    open 'identity-providers/oidc/partner/mappers' '^button.*region'
    shots broker-mappers
    click region
    await_text '^textbox.*north'
    write_input 'User Session Attribute Value' south
    save
    click region
    await_text '^textbox.*south'
    shots broker-mapper
    click Delete
    confirm
    open 'identity-providers/oidc/partner/events' '^button.*Refresh'
    # An audit time is already in milliseconds. A second conversion puts it millennia ahead.
    await_text "^StaticText.*\\b$(date +%Y)\\b"
    shots provider-events
    while IFS= read -r kind; do
        [[ $kind != oidc ]] || continue
        open "identity-providers/$kind/add" '^textbox.*Alias'
        shots "add-$kind"
        if [[ $kind == github ]]; then
            write_input Alias repository
            write_input 'Client ID' repo
            seal 'Client Secret' "$peer_secret"
            save
        fi
    done < <(admin serverinfo | jq -r '.identityProviders[].id')
    open identity-providers '^button.*repository'
    shots providers
    click 'Manage display order'
    button_like '↑:' repository
    shots broker-order
    save
    admin realms/campus/identity-provider/instances/repository | jq -e '.config.guiOrder=="0"' >/dev/null
    click repository
    click Delete
    confirm
fi

if part stores; then
    open user-federation '^button.*Add provider'
    click 'Add provider'
    shots stores-catalog
    click LDAP
    await_text '^textbox.*UI display name'
    write_input 'UI display name' Hall
    choose Vendor Other
    write_input 'Connection URL' "ldap://127.0.0.1:$ldap_port"
    click 'Test connection'
    await_text 'Successfully connected to LDAP'
    write_input 'Bind DN' 'cn=service,dc=example,dc=org'
    seal 'Bind credentials' denied-password
    click 'Test authentication'
    await_text 'AuthenticationFailure'
    no_secret denied-password
    shots bind-error 1100
    seal 'Bind credentials' service-password
    click 'Test authentication'
    await_text 'Successfully connected to LDAP'
    no_secret service-password
    click 'Query Supported Extensions'
    await_text 'EXTENSION: [0-9]'
    shots capabilities 1320
    write_input 'Users DN' 'ou=people,dc=example,dc=org'
    write_input 'User object classes' inetOrgPerson
    write_input 'Batch size' 21
    click 'Remove invalid users during searches'
    write_input 'Connection timeout' broken
    click Save
    await_text 'must be a number'
    scroll_by -60000
    await_text '^textbox.*Connection [Tt]imeout.*must be a number'
    no_secret service-password
    write_input 'Connection timeout' 5000
    shots ldap-create 930
    save
    open user-federation '^button.*Hall'
    click Hall
    await_text '^button.*Sync all users'
    shots ldap
    no_secret service-password
    hall=$(admin 'realms/campus/components?name=Hall' | jq -er '.[0]|select(.config.batchSizeForSync==["21"] and .config.removeInvalidUsersEnabled==["false"])|.id')
    click 'Sync all users'
    await_text '44 imported users'
    shots synchronized
    click 'Sync changed users'
    await_text '0 imported users'
    login_through user1 pw-user1
    open "user-federation/ldap/$hall/mappers" '^button.*Add mapper'
    shots store-mappers
    click 'Add mapper'
    write_input Name location
    choose 'Mapper type' hardcoded-attribute-mapper
    write_input 'User Model Attribute Name' building
    write_input 'Attribute Value' West
    shots store-mapper-create
    save
    open "user-federation/ldap/$hall/mappers" '^button.*location'
    click location
    await_text '^textbox.*West'
    write_input 'Attribute Value' East
    save
    click location
    await_text '^textbox.*East'
    shots store-mapper
    click Delete
    confirm
    open user-federation/kerberos/new '^textbox.*Server principal'
    write_input 'UI display name' Tickets
    write_input 'Kerberos realm' CAMPUS.EXAMPLE
    write_input 'Server principal' HTTP/campus.example@CAMPUS.EXAMPLE
    seal 'Key tab' /private/campus.keytab
    shots kerberos-create
    save
    open user-federation '^button.*Tickets'
    shots federation
    click 'Manage priority order'
    button_like '↑:' Tickets
    shots priority
    save
    click Tickets
    await_text '^textbox.*CAMPUS.EXAMPLE'
    no_secret /private/campus.keytab
    shots kerberos
    click Delete
    confirm
fi
if [[ ${AREA:-all} == all ]]; then
    attach
    call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"},{"name":"prefers-reduced-motion","value":"reduce"}]}'
    size 390 844 2
    call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/authentication\"}"
    await_text 'MainGate'
    scroll_by 350
    shot admin-access/rtl-dark
    call Network.clearBrowserCookies
    attach
    tall
    sign_in "${page}#/campus/identity-providers/oidc/partner/settings" viewer
    await_text 'Colleague'
    readonly_page
    no_secret "$peer_secret"
    shots broker-viewer
    open "user-federation/ldap/$hall/settings" 'Hall'
    readonly_page
    no_secret service-password
    shots store-viewer
    open authentication '^button.*MainGate'
    click MainGate
    await_text 'Username Password Form'
    readonly_page
fi
printf 'Authentication, identity providers and user federation passed (%s)\n' "${AREA:-all}"
