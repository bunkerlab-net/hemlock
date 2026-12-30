#!/usr/bin/env bash
# Exercise authorization through the text mirror, then ask the token endpoint
# and the admin API for the same decisions.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-28738}
declare page run url password
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
mkdir -p .tmp/shots/admin-rights
page=${url%/realms}/admin/campus/console/
issuer=$url/campus
token=$issuer/protocol/openid-connect/token
api=${url%/realms}/admin/realms/campus
secret=$(openssl rand -hex 20)
PASSWORD=$password SECRET=$secret jq -n '
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     groups:[{name:"library"},{name:"garden"}],roles:{realm:[{name:"librarian"}]},
     clients:[{clientId:"books",protocol:"openid-connect",publicClient:false,enabled:true,secret:env.SECRET}],
     users:([{username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},
        {username:"viewer",clientRoles:{"realm-management":["view-clients","view-users","view-realm","view-authorization"]}},
             {username:"policymaker",clientRoles:{"realm-management":["view-clients","manage-authorization","view-realm"]}},
             {username:"clerk",clientRoles:{"realm-management":["query-users","query-groups"]}},
             {username:"ada",groups:["/library"]},{username:"ben",groups:["/garden"]}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))}' >"$run/import/campus-realm.json"
BROWSER_TIMEOUT=1200 SERVER_TIMEOUT=1300 START_TIMEOUT=120 launch campus

shots() {
    [[ ${SHOTS:-yes} == yes ]] || return 0
    local name=admin-rights/$1 offset=${2:-1050}
    size 1440 900 1
    scroll_by -60000
    if (( offset > 1200 )); then scroll_by $((offset/3)); fi
    shot "$name-wide"
    size 720 450 2
    scroll_by -60000
    scroll_by $((offset/2))
    shot "$name-200"
    size 320 225 4
    scroll_by -60000
    scroll_by "$offset"
    shot "$name-400"
    size 390 844 1
    scroll_by -60000
    scroll_by $((offset/2))
    shot "$name-phone"
    scroll_by -60000
    tall
}
user_token() { curl -fsS "$token" -d grant_type=password -d client_id=admin-cli -d "username=$1" --data-urlencode "password=$password" | jq -er .access_token; }
admin() { curl -fsS -H "Authorization: Bearer $manager" "$api/$1" "${@:2}"; }
login() {
    call Network.clearBrowserCookies
    attach
    tall
    sign_in "${page}#/campus/$2" "$1"
    await_text "$3"
}
prefix() { node "#access button[aria-label^='$1']"; key Enter 13; }
focused_name() {
    local root n
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"#access input[aria-label^='Name']:focus\"}"
    n=$(field nodeId)
    [[ $n != 0 ]]
    call DOM.describeNode "{\"nodeId\":$n}"
    focused_id=$(field node.backendNodeId)
}
choose() { prefix "$1"; press "$2"; }
saved() { await_text '^StaticText.*Changes saved'; scroll_by -60000; }
save() { press Save; saved; }
confirm() { press Confirm; saved; }
readonly_page() {
    tree >"$run/tree"
    if grep -Eq $'^(button|switch)\t(Save\t|Delete|Create |Edit:|Add |Import|Export)' "$run/tree"; then shot failure; exit 1; fi
}
policy() {
    open "$auth/policies" '^button.*Create client policy'
    press 'Create client policy'
    await_text '^button.*Aggregated'
    if [[ $1 == User ]]; then shots providers; fi
    press "$1"
    fill Name "$2"
}
finish_policy() {
    if [[ $1 == time ]]; then shots time-policy 1480; else shots "$1-policy" 940; fi
    save
    press "$2"
    await_text "$3"
    fill Description "Changed $2"
    save
    open "$auth/policies" "^button.*$2"
    press "$2"
    await_text "^textbox.*Changed $2"
}
issue_ticket() {
    local bearer ticket status
    bearer=$(user_token "$1")
    ticket=$(curl -fsS -H "Authorization: Bearer $pat" -H 'Content-Type: application/json' "$issuer/authz/protection/permission" \
        -d "[{\"resource_id\":\"$resource\",\"resource_scopes\":[\"read\"]}]" | jq -er .ticket)
    status=$(curl -sS -o "$run/decision" -w '%{http_code}' -H "Authorization: Bearer $bearer" "$token" \
        -d grant_type=urn:ietf:params:oauth:grant-type:uma-ticket --data-urlencode "ticket=$ticket" -d submit_request=false)
    [[ $status == "$2" ]]
    if [[ $status == 200 ]]; then
        curl -fsS -u "books:$secret" "$token/introspect" --data-urlencode "token=$(jq -er .access_token "$run/decision")" -d token_type_hint=requesting_party_token |
            jq -e --arg id "$resource" '.active and any(.permissions[]; .rsid==$id and (.scopes|index("read")))'
    else jq -e '.error == "access_denied"' "$run/decision"; fi
    printf 'UMA ticket: %s %s\n' "$1" "$status"
}

manager=$(user_token wilson)
client=$(admin 'clients?clientId=books' | jq -er '.[0].id')
auth=clients/$client/authorization
server_path=clients/$client/authz/resource-server
attach
tall
sign_in "${page}#/campus/clients/$client/settings" wilson
await_text '^textbox.*Client ID'
press Authorization
scroll_by 1800
save
open "$auth/settings" '^button.*Policy enforcement mode'
choose 'Decision strategy' Affirmative
press 'Remote resource management'
save
open "$auth/settings" '^button.*Decision strategy.*Affirmative'
shots settings
press 'Remote resource management'
save
press 'Authorization scopes'
await_text '^button.*Create authorization scope'
shots scopes
press 'Create authorization scope'
fill Name read
fill 'Display name' Reading
shots scope
save
press read
await_text '^textbox.*Reading'
fill 'Display name' 'Read a book'
save
open "$auth/scopes" '^button.*read'
press read
await_text '^textbox.*Read a book'
open "$auth/resources" '^button.*Create resource'
shots resources
press 'Create resource'
fill Name catalogue
fill Type shelves
fill URIs /catalogue
prefix 'Authorization scopes:'
await_text '^button.*read'
shots scope-picker 520
press read
prefix 'Add '
fill Key floor
fill Value ground
shots resource
save
press catalogue
await_text '^textbox.*ground'
fill 'Display name' Catalogue
save
open "$auth/resources" '^button.*catalogue'
press catalogue
await_text '^textbox.*Catalogue'
resource=$(admin "$server_path/resource?name=catalogue" | jq -er '.[0]._id')
open "$auth/resource/new" '^textbox.*Name'
fill Name catalogue
press Save
await_text '^textbox.*Name.*already exists'
shots refusal 825
node "#access input[aria-label^='Name']"
focused_name
original=$focused_id
replace_text brow
size 390 844 1
focused_name
[[ $original == "$focused_id" ]]
size 320 225 4
focused_name
[[ $original == "$focused_id" ]]
call Input.insertText '{"text":"se"}'
tall
await_text '^textbox.*Name.*browse'
save
press 'Delete: browse'
confirm

policy User Reader
prefix 'Users *:'
await_text '^button.*ada'
shots user-picker 550
press ada
finish_policy user Reader '^button.*Users.*ada'
policy Group Library
choose 'Groups *:' library
press '/library'
finish_policy group Library '^button.*Groups.*library'
policy Role Staff
choose 'Roles *:' librarian
press librarian
press 'Fetch Roles'
finish_policy role Staff '^button.*Roles.*librarian'
policy Client Books
choose 'Clients *:' books
finish_policy client Books '^button.*Clients.*books'
policy 'Client Scope' Profile
choose 'Client scopes *:' profile
press profile
finish_policy client-scope Profile '^button.*Client scopes.*profile'
policy Regex Mail
fill 'Target claim' email
fill 'Regex pattern' '.*@example.org'
finish_policy regex Mail '^textbox.*example.org'
policy Time Opening
choose 'Hour: Select' 8
choose 'Hour: Expire time:' 17
finish_policy time Opening '^button.*Hour: 8'
policy Aggregated Admission
choose 'Apply policy *:' Reader
finish_policy aggregate Admission '^button.*Apply policy.*Reader'
open "$auth/policies" '^button.*Admission'
shots policies 1070
press Reader
await_text Admission
shots dependent 1310

open "$auth/permissions" '^button.*Create permission'
shots permissions
press 'Create permission'
press 'Create resource-based permission'
fill Name Stacks
press 'Apply to resource type'
fill 'Resource type' shelves
choose 'Policies:' Reader
shots resource-permission 1320
save
press Stacks
await_text '^textbox.*shelves'
fill Description Shelving
save
open "$auth/permissions" '^button.*Stacks'
press Stacks
await_text '^textbox.*Shelving'
press Delete
confirm
press 'Create permission'
press 'Create scope-based permission'
fill Name Borrow
choose 'Resources:' catalogue
choose 'Authorization scopes *:' read
choose 'Policies:' Reader
shots scope-permission 1370
save
press Borrow
await_text '^button.*Policies.*Reader'
fill Description Reading
save
open "$auth/permissions" '^button.*Borrow'
press Borrow
await_text '^textbox.*Reading'

pat=$(curl -fsS -u "books:$secret" "$token" -d grant_type=client_credentials | jq -er .access_token)
for who in ada ben; do
    open "$auth/evaluate" '^button.*User .*:'
    choose 'User *:' "$who"
    choose 'Roles:' librarian
    choose 'Resources:' catalogue
    choose 'Authorization scopes:' read
    press 'Add Attribute'
    fill Key floor
    fill Value ground
    shots "evaluate-$who" 1340
    press Evaluate
    if [[ $who == ada ]]; then await_text 'Granted scopes'; await_text 'Result-Permit'
    else await_text 'Denied scopes'; await_text 'Result-Deny'; fi
    await_text Reader
    shots "result-$who" 1140
    press 'Show authorization data'
    node 'dialog textarea[readonly]'
    key Escape 27
    press 'Re-evaluate'
    await_text Reader
    press Back
    await_text "^button.*User.*$who"
    if [[ $who == ada ]]; then issue_ticket ada 200; else issue_ticket ben 403; fi
done

open "$auth/export" '^button.*Download'
shots export
press Copy
node 'dialog textarea[readonly]'
key Escape 27
call Browser.setDownloadBehavior "{\"behavior\":\"allow\",\"downloadPath\":\"$run\"}"
press Download
start=$SECONDS
until [[ -s $run/authorization.json ]]; do
    if (( SECONDS-start > 10 )); then exit 1; fi
    call Page.getFrameTree
done
jq -e 'any(.policies[]; .name=="Borrow")' "$run/authorization.json"
press Settings
choose 'Decision strategy' Unanimous
save
press Import
node 'dialog input[type=file]'
call DOM.getDocument
call DOM.querySelector "{\"nodeId\":$(field root.nodeId),\"selector\":\"dialog input[type=file]\"}"
call DOM.setFileInputFiles "{\"nodeId\":$(field nodeId),\"files\":[\"$run/authorization.json\"]}"
node 'dialog button:first-of-type'
key Enter 13
await_text 'overwrite'
shots import
confirm
open "$auth/settings" '^button.*Decision strategy.*Affirmative'
issue_ticket ada 200

# Make paging necessary. Search from a later page must reset the offset.
jq -n '{scopes:[range(24)|{name:("zone-"+tostring)}],resources:[range(24)|{name:("shelf-"+tostring),type:"stack"}]}' |
    admin "$server_path/import" -H 'Content-Type: application/json' --data-binary @-
for tab in resources scopes; do
    if [[ $tab == resources ]]; then word=shelf; else word=zone; fi
    open "$auth/$tab" "^button.*$word-0"
    press Next
    await_text '^button.*Previous'
    shots "$tab-page"
    fill 'Search by name' "$word-13"
    await_text "^button.*$word-13"
    if grep -Eq '^button.*Previous' "$run/tree"; then exit 1; fi
done
open "$auth/resources" '^button.*catalogue'
press Advanced
fill Type shelves
press Search
await_text '^button.*catalogue'
shots resource-filters
press Clear
await_text '^button.*shelf-0'
open "$auth/policies" '^button.*Admission'
press 'Delete: Admission'
confirm
open "$auth/scopes" '^button.*zone-0'
press 'Delete: zone-0'
confirm

open realm-settings/general '^switch.*Admin Permissions'
press 'Admin Permissions'
save
open permissions '^button.*Create permission'
shots admin-permissions 540
press Policies
press 'Create policy'
press User
fill Name Clerks
choose 'Users *:' clerk
shots admin-policy 650
choose 'Logic *:' Negative
choose 'Logic *:' Positive
save
press Clerks
await_text '^button.*Users.*clerk'
open permissions '^button.*Create permission'
press 'Create permission'
await_text 'Choose a resource type'
shots types 600
press Groups
fill Name Librarians
await_text '^radio.*All Groups'
node "#access [role=radio][aria-label='All Groups'][aria-checked=true]"
key ArrowDown 40
await_text '^button.*Groups \*:'
node "#access [role=radio][aria-label='Specific Groups'][aria-checked=true]"
await_text $'^switch\tmanage\t'
choose 'Groups *:' library
press view
press view-members
press manage-members
choose 'Policies *:' Clerks
shots group-permission 700
shots group-scopes 1210
save
press Librarians
await_text '^button.*Groups.*library'
fill Description 'Library staff'
save
open permissions '^button.*Librarians'
press Librarians
await_text '^textbox.*Library staff'
open permissions '^button.*Librarians'
shots grants 570
press Policies
await_text '^button.*Clerks'
shots admin-policies 570
for group in library garden; do
    open permissions '^button.*Librarians'
    press Evaluation
    choose 'User *:' clerk
    choose 'Resource type *:' Groups
    choose 'Groups:' "$group"
    press manage-members
    shots "admin-evaluate-$group" 650
    press Evaluate
    if [[ $group == library ]]; then await_text 'Result-Permit'; await_text Clerks; await_text 'Granted scopes'
    else await_text 'Result-Deny'; await_text 'Denied scopes'; fi
    await_text "/$group"
    shots "admin-result-$group" 740
done

attach
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"},{"name":"prefers-reduced-motion","value":"reduce"}]}'
size 390 844 2
call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/permissions\"}"
await_text Librarians
scroll_by 350
shot admin-rights/rtl-dark
login viewer "$auth/settings" 'Decision strategy'
readonly_page
shots viewer
open "$auth/policies" '^button.*Reader'
press Reader
await_text ada
readonly_page
open permissions '^button.*Librarians'
press Librarians
await_text 'Library staff'
readonly_page
login policymaker permissions '^button.*Librarians'
readonly_page
open "$auth/policies" '^button.*Create client policy'
await_text '^button.*Reader'

ada=$(admin 'users?username=ada' | jq -er '.[0].id')
ben=$(admin 'users?username=ben' | jq -er '.[0].id')
clerk=$(user_token clerk)
limited() { curl -sS -o "$run/limited" -w '%{http_code}' -H "Authorization: Bearer $clerk" -H 'Content-Type: application/json' "$api/users/$1" "${@:2}"; }
[[ $(limited "$ada" -X PUT -d '{"firstName":"Ada"}') == 204 ]]
[[ $(limited "$ben" -X PUT -d '{"firstName":"Ben"}') == 403 ]]
login clerk users '^button.*ada'
if grep -Eq $'^button\t(ben|Permissions|Create new user)\t' "$run/tree"; then exit 1; fi
shots limited-users 440
press ada
await_text '^textbox.*Ada'
fill 'First name' Adelaide
press Save
await_text 'The user has been saved'
open "users/$ada/settings" '^textbox.*Adelaide'
shots member 620
open "users/$ben/settings" 'Access denied'
readonly_page
[[ $(limited "$ada") == 200 ]]
jq -e '.firstName=="Adelaide"' "$run/limited"
admin "users/$ben" | jq -e '.firstName=="BEN"'
printf 'Authorization, UMA and admin permissions passed\n'
