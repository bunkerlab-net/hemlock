#!/usr/bin/env bash
# Drive the console through Chromium's accessibility controls against a local SQLite realm.
set -euo pipefail
cd "$(dirname "$0")/.."

# A loopback SMTP recipient. Don't write the message (it contains an action link).
if [[ ${1:-} == smtp ]]; then
    printf '220 localhost\r\n'
    while IFS= read -r line; do
        case "$line" in
            DATA*)
                printf '354 End with a dot\r\n'
                while IFS= read -r line && [[ $line != $'.\r' ]]; do :; done
                touch "$RECEIPT" ;;
            QUIT*) printf '221 Bye\r\n'; break ;;
        esac
        printf '250 OK\r\n'
    done
    exit 0
fi

PORT=${PORT:-18947}
declare run url password
# shellcheck disable=SC1091
. scripts/console-browser.sh
export RECEIPT="$run/delivered"
smtp=$((PORT + 2))
socat "TCP4-LISTEN:$smtp,bind=127.0.0.1,reuseaddr,fork" 'EXEC:bash scripts/admin-details-browser.sh smtp' &
listener=$!
trap 'kill "$listener" || :; cleanup' EXIT
PASSWORD="$password" jq -n --arg smtp "$smtp" --slurpfile seed packages/stem/testdata/master.json \
    --slurpfile keys packages/heart/testdata/walks/keys.json '
    {view:["admin"],edit:["admin"]} as $admin |
    "org.keycloak.userprofile.UserProfileProvider" as $provider |
    ($seed[0].components[$provider][0].config["kc.user.profile.config"][0] | fromjson |
        .unmanagedAttributePolicy="ADMIN_EDIT" | .groups=[{name:"work",displayHeader:"Work",displayDescription:"Office directory"}] |
        .attributes += [{name:"department",group:"work",displayName:"Department",permissions:$admin,validations:{options:{options:["Finance","Research"]}},annotations:{inputType:"select"}},
            {name:"notes",group:"work",displayName:"Notes",permissions:$admin,annotations:{inputType:"textarea"}},
            {name:"joined",group:"work",displayName:"Joined",permissions:$admin,annotations:{inputType:"html5-date"}},
            {name:"areas",group:"work",displayName:"Areas",multivalued:true,permissions:$admin,validations:{options:{options:["North","South"]}},annotations:{inputType:"multiselect-checkboxes"}}]) as $profile |
    ($keys[0].realm.users | map(.credentials[] | select(.userLabel == "Blue" or .userLabel == "Red"))) as $keys |
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     components:{($provider):[{providerId:"declarative-user-profile",config:{"kc.user.profile.config":[($profile|tojson)]}}]},
     smtpServer:{host:"127.0.0.1",port:$smtp,from:"admin@example.org"},
     roles:{realm:[{name:"students"},{name:"teachers"}],client:{catalogue:[{name:"editor"}]}},
     clients:[{clientId:"catalogue",enabled:true,publicClient:true,protocol:"openid-connect",consentRequired:true}],
     groups:[{name:"College",subGroups:[{name:"Math"}],realmRoles:["students"]},{name:"Library"}],
     identityProviders:[{alias:"school",providerId:"oidc",enabled:true,config:{}},{alias:"lab",providerId:"oidc",enabled:true,config:{}}],
     users:([ {username:"viewer",realmRoles:["students"],clientRoles:{"realm-management":["view-users"]}},
              {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},
              {username:"ada",requiredActions:["VERIFY_EMAIL"],groups:["/College"],firstName:"Ada",lastName:"Lovelace",attributes:{office:["West"]},
               clientConsents:[{clientId:"catalogue",grantedClientScopes:["email","profile"]}],
               federatedIdentities:[{identityProvider:"school",userId:"a1",userName:"ada.school"}]} ] |
             map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                  credentials:([{type:"password",value:env.PASSWORD,temporary:false}] + (if .username=="ada" then $keys else [] end))} + .))
    }' >"$run/import/campus-realm.json"
BROWSER_TIMEOUT=420 SERVER_TIMEOUT=560 START_TIMEOUT=120 launch campus
page=${url%/realms}/admin/campus/console/

node() {
    local root selector=$1 start=$SECONDS n
    while (( SECONDS - start < 8 )); do
        call DOM.getDocument
        root=$(field root.nodeId)
        call DOM.querySelectorAll "$(jq -nc --argjson id "$root" --arg selector "$selector" '{nodeId:$id,selector:$selector}')" || continue
        n=$(field 'nodeIds[-1] // 0')
        if [[ $n != 0 ]]; then call DOM.focus "{\"nodeId\":$n}"; return; fi
    done
    printf 'Cannot focus %s\n' "$selector" >&2
    shot failure
    exit 1
}
press() {
    printf 'Press %s\n' "$1"
    node "#access button[aria-label='$1']"
    key Enter 13
}
fill() {
    node "#access input[aria-label^='$1']"
    replace_text "$2"
}
open() {
    attach
    tall
    call Page.navigate "{\"url\":\"$page#/campus/$1\"}"
    await_text "$2"
}
size() {
    scale=$3
    call Emulation.setDeviceMetricsOverride "{\"width\":$1,\"height\":$2,\"deviceScaleFactor\":$3,\"mobile\":false}"
    # Wait for a compositor frame after resizing, not a timer.
    call Page.captureScreenshot '{"format":"jpeg","quality":5}'
}
scroll_by() {
    call Input.dispatchMouseEvent "{\"type\":\"mouseWheel\",\"x\":160,\"y\":105,\"deltaX\":0,\"deltaY\":$((scale * $1))}"
    call Page.captureScreenshot '{"format":"jpeg","quality":5}'
}

# Read the actual native overlay. The browser must clip a full-height
# input, not fit its text into the visible fragment of the field.
email_rect() {
    local root n
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"#access input[aria-label^='Email']\"}"
    n=$(field nodeId)
    [[ $n != 0 ]] || { shot failure; return 1; }
    call DOM.getBoxModel "{\"nodeId\":$n}"
    top=$(field 'model.border[1] | round')
    height=$(field 'model.height')
    printf 'Email top=%s height=%s\n' "$top" "$height"
    if (( height != 46 )); then shot failure; return 1; fi
}

check_overlay() {
    local top height initial
    size 720 780 2
    email_rect
    initial=$top
    size 720 "$((initial+21))" 2
    email_rect
    (( top == initial )) || { shot failure; return 1; }
    shot editor-bottom
    scroll_by 83
    email_rect
    (( top == initial-83 )) || { shot failure; return 1; }
    shot editor-visible
    scroll_by "$((top+18))"
    email_rect
    (( top == -18 )) || { shot failure; return 1; }
    shot editor-top
    scroll_by -4000
    tall
}

shots() {
    printf 'Inspect %s\n' "$1"
    local address
    call Page.getNavigationHistory
    address=$(field 'entries[.result.currentIndex].url')
    printf '%s\t%s\n' "$1" "$address" >>"$run/addresses"
    size 1440 900 1
    shot "$1-wide"
    size 720 450 2
    shot "$1-zoom"
    size 320 225 4
    # The zoomed viewport is shorter than the menus and the tab strip.
    case "$1" in
        user-*|reset-mail) scroll_by 426 ;;
        group-tree|group-defaults|group-create|roles|role-create) scroll_by 130 ;;
        group-*) scroll_by 368 ;;
        role-*) scroll_by 298 ;;
    esac
    shot "$1-400"
    scroll_by -4000
    size 390 844 1
    shot "$1-phone"
    tall
}
users() { open users '^button.*ada'; press ada; await_text '^heading.*ada'; }
saved() { press Save; await_text '^StaticText.*(has been saved|Changes saved|updated|created)'; }
confirm() { await_text '^button.*Confirm'; press Confirm; await_text '^StaticText.*saved'; }

attach
tall
sign_in "${page}#/campus/users" viewer
await_text '^button.*ada'
press ada
await_text '^heading.*ada'
readonly_page() {
    if grep -Eq '^(button|switch).*(Save|Delete|Impersonate|Unassign|Assign role|Create |Join Group|Set password|Send Email|Revoke|Unlink account|Add member|Remove member|Move to|Sign out)' "$run/tree"; then shot failure; exit 1; fi
}
readonly_page
shot viewer-user
for tab in Attributes Credentials 'Role mapping' Groups Consents 'Identity provider links' Sessions; do
    press "$tab"
    await_text "^heading.*$tab"
    readonly_page
done
open groups '^button.*College'
readonly_page
press College
await_text '^heading.*/College'
readonly_page
press Members
await_text '^heading.*Members'
readonly_page
shot viewer-members
open roles 'Access denied'
readonly_page
call Network.clearBrowserCookies
attach
tall
sign_in "${page}#/campus/users" wilson
await_text '^switch.*Select ada'
if [[ ${AREA:-all} == all || ${AREA:-} == users ]]; then
    press ada
    await_text '^textbox.*First name'
    shots user-details
    check_overlay
    fill Email bad
    press Save
    await_text '^StaticText.*Invalid email'
    shot profile-error
    fill Email ada@example.org
    fill 'First name' Augusta
    press 'Department: Select an option'
    press Research
    press 'Edit: Notes'
    node 'dialog textarea'
    call Input.insertText '{"text":"Desk 4"}'
    node 'dialog button:first-of-type'
    key Enter 13
    await_text '^button.*Desk 4'
    press North
    press 'Verify Email'
    press Enabled
    press 'Email verified'
    saved
    press Enabled
    press 'Email verified'
    saved
    press Attributes
    await_text '^textbox.*office'
    shots user-attributes
    fill Key campus
    fill Value East
    saved
    press Credentials
    await_text '^button.*Set password'
    shots user-credentials
    press 'Set password'
    node 'dialog label:first-child input'
    shot password-dialog
    call Input.insertText "{\"text\":\"$password\"}"
    key Tab 9
    call Input.insertText "{\"text\":\"$password\"}"
    node 'dialog button:first-of-type'
    key Enter 13
    await_text '^StaticText.*saved'
    press 'User label'
    fill 'User label' Study
    saved
    press Reorder
    press 2
    await_text '^StaticText.*saved'
    press Delete
    confirm
    press 'Send Email'
    await_text '^heading.*Credential'
    shots reset-mail
    press 'Send Email'
    await_text '^StaticText.*Email sent'
    [[ -f $RECEIPT ]]
    press 'Role mapping'
    await_text '^button.*Assign role'
    shots user-roles
    press 'Assign role'
    fill 'Search role' teachers
    press 'Assign role: teachers'
    await_text '^button.*Unassign: teachers'
    press 'Unassign: teachers'
    confirm
    press 'Client roles'
    fill 'Search for client' notacatalogue
    await_text '^StaticText.*No results found'
    fill 'Search for client' catalogue
    press 'Select: catalogue'
    press 'Assign role'
    press 'Assign role: editor'
    await_text '^button.*Unassign: editor'
    press 'Unassign: editor'
    confirm
    press Groups
    await_text '^button.*Join Group'
    shots user-groups
    press 'Join Group'
    press 'Join Group: Library'
    confirm
    press 'Leave: Library'
    confirm
    press Consents
    await_text '^button.*Revoke'
    shots user-consents
    press Revoke
    confirm
    press 'Identity provider links'
    await_text '^button.*Unlink account'
    shots user-links
    press 'Unlink account'
    confirm
    press 'Link account'
    press lab
    fill 'User ID' person
    fill Username ada.lab
    saved
    open users '^button.*viewer'
    press viewer
    press Sessions
    await_text '^button.*Sign out all'
    shots user-sessions
    press 'Sign out'
    confirm
fi
if [[ ${AREA:-all} == all || ${AREA:-} == groups ]]; then
    open groups '^button.*College'
    press 'Show Child groups: College'
    await_text '^button.*Math'
    shots group-tree
    press 'Create group'
    await_text '^textbox.*Name'
    shots group-create
    fill Name Physics
    saved
    press Physics
    await_text '^textbox.*Name'
    shots group-details
    fill Name Sciences
    saved
    press 'Move to'
    await_text '^button.*Move to: College'
    shots group-move
    press 'Move to: College'
    confirm
    press 'Create child group'
    fill Name Chemistry
    saved
    await_text '^button.*Chemistry'
    shots group-children
    press Attributes
    await_text '^textbox.*Key'
    shots group-attributes
    fill Key floor
    fill Value third
    saved
    press Members
    await_text '^button.*Add member'
    press 'Add member'
    press 'Add member: ada'
    confirm
    shots group-members
    press 'Remove member: ada'
    confirm
    press 'Role mapping'
    await_text '^button.*Assign role'
    shots group-roles
    press 'Assign role'
    press 'Assign role: teachers'
    await_text '^button.*Unassign: teachers'
    press 'Unassign: teachers'
    confirm
    open groups '^button.*Default groups'
    press 'Default groups'
    await_text '^button.*Add'
    press Add
    press 'Add: Library'
    confirm
    shots group-defaults
    press 'Remove: Library'
    confirm
fi
if [[ ${AREA:-all} == all || ${AREA:-} == roles ]]; then
    open roles '^button.*Create role'
    shots roles
    press 'Create role'
    await_text '^textbox.*Name'
    shots role-create
    fill Name tutors
    fill Description 'Teach seminars'
    saved
    press tutors
    await_text '^textbox.*Name'
    shots role-details
    fill Description 'Lead seminars'
    saved
    press Attributes
    await_text '^textbox.*Key'
    shots role-attributes
    fill Key faculty
    fill Value East
    saved
    press 'Associated roles'
    await_text '^button.*Add associated roles'
    press 'Add associated roles'
    press 'Assign role: teachers'
    await_text '^button.*Unassign: teachers'
    shots role-composites
    press 'Unassign: teachers'
    confirm
    open roles '^button.*students'
    press students
    press 'Users in role'
    await_text '^button.*viewer'
    shots role-users
    open roles '^button.*Default roles'
    press 'Default roles'
    await_text '^button.*Add associated roles'
    shots role-defaults
    press 'Add associated roles'
    press 'Assign role: tutors'
    await_text '^button.*Unassign: tutors'
    press 'Unassign: tutors'
    confirm
fi
while IFS=$'\t' read -r name address; do
    attach
    call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
    size 390 844 1
    call Page.navigate "{\"url\":\"${page}?kc_locale=ar#${address#*#}\"}"
    await_text '^heading'
    shot "$name-rtl-dark"
done <"$run/addresses"
if [[ ${AREA:-all} == all || ${AREA:-} == users ]]; then
    users
    press Impersonate
    await_text '^button.*Confirm'
    press Confirm
    # The password set above is temporary, even for this new SSO session.
    await_text '^heading.*Update password'
    shot impersonated
fi
