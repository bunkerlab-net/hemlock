#!/usr/bin/env bash
# Use the native editors and the accessibility tree of a disposable server.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-28736}
declare run url password page session reply
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
mkdir -p .tmp/shots/admin-orgs
part() { [[ ${AREA:-all} == all || ${AREA:-} == "$1" ]]; }
mailpit=$(docker run --detach --rm --init --memory 256m --no-healthcheck \
    -p 127.0.0.1::1025 -p 127.0.0.1::8025 --entrypoint timeout \
    docker.io/axllent/mailpit:v1.35.1@sha256:1f1a10999bb1ff72519f4d2693b1e08d878dd90f3beeb6abb5ecf1889f960721 \
    1500 /mailpit --smtp 0.0.0.0:1025 --listen 0.0.0.0:8025 --smtp-disable-rdns)
trap 'docker stop -t 1 "$mailpit" >/dev/null || true; cleanup' EXIT
smtp=$(docker port "$mailpit" 1025/tcp)
inbox="http://$(docker port "$mailpit" 8025/tcp)"
curl --retry 5 --retry-all-errors --retry-delay 1 -fsS -o /dev/null "$inbox/readyz"
PASSWORD="$password" jq -n --arg smtp "${smtp##*:}" '
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     organizationsEnabled:true,adminEventsEnabled:true,registrationAllowed:true,
     smtpServer:{host:"127.0.0.1",port:$smtp,from:"admin@campus.test"},
     identityProviders:[{alias:"research",providerId:"oidc",displayName:"Research",enabled:true,config:{}}],
     users:([{username:"viewer",clientRoles:{"realm-management":["view-organizations","view-users","view-identity-providers","view-clients","view-realm"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},{username:"ada"},{username:"jan"}] +
            [range(0;1000) | {username:("student" + tostring)}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner"} +
                (if .username|startswith("student") then {} else {credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} end) + .))
    }' >"$run/import/campus-realm.json"
export HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=$password
BROWSER_TIMEOUT=1350 SERVER_TIMEOUT=1450 START_TIMEOUT=120 launch campus
page=${url%/realms}/admin/campus/console/
admin() {
    local token
    token=$(curl -fsS "$url/campus/protocol/openid-connect/token" -d grant_type=password -d client_id=admin-cli -d username=wilson --data-urlencode "password=$password" | jq -er .access_token)
    curl -fsS -H "Authorization: Bearer $token" "${url%/realms}/admin/realms/campus/$1" "${@:2}"
}
shots() {
    [[ ${SHOTS:-yes} == yes ]] || return 0
    local name=admin-orgs/$1 offset=${2:-320}
    size 1440 900 1; scroll_by -60000
    shot "$name-wide"
    size 1024 820 1; scroll_by -60000; shot "$name-1024"
    if [[ $1 == members || $1 == invitations ]]; then size 1200 900 1; scroll_by -60000; shot "$name-1200"; fi
    size 720 450 2; scroll_by -60000; scroll_by $((offset/3)); shot "$name-200"
    size 320 225 4; scroll_by -60000; scroll_by "$offset"; shot "$name-400"
    size 390 844 1; scroll_by -60000; scroll_by $((offset/2)); shot "$name-phone"
    scroll_by -60000; tall
}
reload() {
    # A control from the previous document can have the same label.
    local previous start=$SECONDS
    call Page.getFrameTree
    previous=$(field frameTree.frame.loaderId)
    call Page.reload
    call Page.getFrameTree
    while [[ $(field frameTree.frame.loaderId) == "$previous" ]]; do
        if (( SECONDS - start >= 10 )); then echo 'The page did not reload' >&2; return 1; fi
        call Page.getFrameTree
    done
    await_text "$1"
}
click() { press "$1"; await_text "$2"; }
choose() { node "#access button[aria-label^='$1']"; key Enter 13; press "$2"; }
saved() { await_text '^StaticText.*Changes saved'; }
save() { press Save; saved; }
confirm() { press Confirm; saved; }
readonly_page() {
    tree >"$run/tree"
    if grep -Eq $'^(button|switch)\t(Save\t|Delete|Create |Add member|Edit:|Invite |Link identity provider|Workflows\t)' "$run/tree"; then shot failure; exit 1; fi
}
attach
tall
sign_in "$page" wilson
await_text '^heading.*Welcome to campus'
if part organizations; then
    open organizations '^button.*Create organization'
    click 'Create organization' '^textbox.*Name'
    fill Name Foundry
    fill Alias foundry
    fill Domain foundry.test
    shots create
    save
    reload '^textbox.*Foundry'
    fill 'Redirect URL' invalid
    click Save '^textbox.*Redirect URL.*not valid'
    shots refusal
    fill 'Redirect URL' https://foundry.test
    save
    reload '^textbox.*https://foundry.test'
    shots settings
    org=$(admin organizations | jq -er '.[0].id')
    root=organizations/$org
    open organizations '^button.*Foundry'
    fill 'Search for organization' absent
    await_text 'No results found'
    fill 'Search for organization' foundry
    await_text '^button.*Foundry'
    shots organizations
    click Foundry '^textbox.*Foundry'
    click Attributes '^textbox.*Key'
    fill Key region; fill Value west
    click Add '^textbox.*region'
    save
    reload '^textbox.*west'
    shots attributes
    open "$root/identityProviders" '^button.*Link identity provider'
    click 'Link identity provider' '^button.*research'
    click research 'Auto membership'
    shots link
    save
    reload '^button.*Edit: research'
    click 'Edit: research' 'Auto membership'
    choose 'Membership type' Managed
    save
    reload 'Managed'
    shots organization-providers
    open "$root/domains" '^button.*foundry.test'
    click 'Add domain' '^textbox.*Domain'
    fill Domain works.test
    choose 'Identity provider:' research
    press 'Auto redirect'
    shots domain
    save
    reload '^button.*works.test'
    click works.test 'Auto redirect'
    press 'Auto redirect'
    save
    reload '^button.*works.test'
    shots domains
    click 'Delete: works.test' '^button.*Confirm'
    confirm
    open "$root/identityProviders" '^button.*research'
    click 'Unlink provider: research' '^button.*Confirm'
    confirm
    open "$root/members" '^button.*Add member'
    click 'Add member' '^button.*Username'
    node '#access button[aria-label^="Username"]'; key Enter 13
    await_text '^textbox.*Search'
    fill Search absent
    await_text 'No results found'
    fill Search ada
    click ada '^button.*Username.*ada'
    shots add-member
    save
    reload '^button.*ada'
    click 'Unmanaged: ada' '^button.*Confirm'
    confirm
    reload '^button.*Managed: ada'
    click 'Managed: ada' '^button.*Confirm'
    confirm
    reload '^button.*Unmanaged: ada'
    fill 'Search members' ada
    await_text '^button.*ada'
    shots members
    click Managed 'No results found'
    click All '^button.*Groups: ada'
    open "$root/invitations" '^button.*Invite new user'
    click 'Invite new user' '^textbox.*Email'
    fill Email guest@example.org; fill 'First name' Jean; fill 'Last name' Smith
    shots invite
    save
    reload 'guest@example.org'
    shots invitations
    click 'Resend invitation: guest@example.org' '^StaticText.*Changes saved'
    reload 'guest@example.org'
    click 'Delete invitation: guest@example.org' '^button.*Confirm'
    confirm
    click 'Invite realm user' '^button.*Username'
    choose Username jan
    save
    reload 'jan@example.org'
    mail=$(curl -fsS "$inbox/api/v1/message/latest" | jq -er 'select(.To[0].Address=="jan@example.org") | .Text | capture("(?<url>http://[^\\s]+/login-actions/action-token[^\\s]+)").url')
    previous=$session
    session=
    call Target.createBrowserContext
    call Target.createTarget "{\"url\":\"about:blank\",\"browserContextId\":\"$(field browserContextId)\"}"
    call Target.attachToTarget "{\"targetId\":\"$(field targetId)\",\"flatten\":true}"
    session=",\"sessionId\":\"$(field sessionId)\""
    call Page.bringToFront
    call Page.navigate "{\"url\":\"$mail\"}"
    await_text '^link.*[Pp]roceed'
    node '#kc-info-message a'
    key Enter 13
    await_text 'Personal info|Sign in|Username or email'
    session=$previous
    call Page.bringToFront
    open "$root/members" '^button.*jan'
    open "$root/groups" '^button.*Create group'
    click 'Create group' '^textbox.*Name'
    fill Name Smiths
    save
    reload '^button.*Smiths'
    shots groups
    click Smiths '^button.*Create child group'
    shots group
    click 'Create child group' '^textbox.*Name'
    fill Name Apprentices
    save
    click 'Child groups' '^button.*Apprentices'
    reload '^button.*Apprentices'
    shots children
    click Apprentices '^button.*Create child group'
    node "#access button[aria-label='Members']"; key Enter 13
    click 'Add member' '^button.*Add member: ada'
    click 'Add member: ada' '^button.*Confirm'
    confirm
    reload '^button.*Remove member: ada'
    shots group-members
    click 'Remove member: ada' '^button.*Confirm'
    confirm
    click 'Role mapping' '^button.*Assign role'
    shots group-roles
    click 'Admin events' '^button.*Membership events'
    shots events
    open "$root/members" '^button.*Remove: ada'
    click 'Remove: ada' '^button.*Confirm'
    confirm
    call Network.clearBrowserCookies
    attach; tall
    sign_in "$page#/campus/$root/settings" viewer
    await_text '^heading.*Foundry'
    readonly_page
    shots viewer
    open "$root/invitations" 'Access denied'
    readonly_page
    call Network.clearBrowserCookies
    attach; tall
    sign_in "$page" wilson
    await_text '^heading.*Welcome to campus'
    open "$root/settings" '^textbox.*Foundry'
    click Delete '^button.*Confirm'
    confirm
    reload 'No results found'
fi

if part workflows; then
    open workflows '^button.*Create workflow'
    click 'Create workflow' '^textbox.*Name'
    fill Name 'Close trial'
    fill Events user-created
    choose 'Step *:' disable-user
    click 'Add step' 'Step 2'
    choose 'Step *:' delete-user
    click '↑ Step 2' '^button.*↓ Step 1'
    press 'Remove: Step 1'
    shots workflow-form 220
    shots workflow-steps 780
    save
    reload '^button.*Close trial'
    shots workflows
    admin users -H 'Content-Type: application/json' -d '{"username":"trial","enabled":true}'
    for _ in {1..60}; do
        if admin 'users?username=trial' | jq -e '.[0].enabled == false' >/dev/null; then break; fi
    done
    admin 'users?username=trial' | jq -e '.[0].enabled == false' >/dev/null
    click 'Close trial' '^button.*disable-user'
    shots workflow-edit 660
    fill Name 'End trial'
    save
    reload '^button.*End trial'
    click 'Enabled: End trial' '^button.*Disabled: End trial'
    reload '^button.*Disabled: End trial'
    click 'Copy: End trial' '^textbox.*Name'
    fill Name 'Copy trial'
    save
    reload '^button.*Copy trial'
    click 'Delete: Copy trial' '^button.*Confirm'
    confirm
    click 'End trial' '^button.*Workflow YAML'
    press 'Workflow YAML'
    node 'dialog textarea'
    replace_text $'name: Expire\nenabled: false\non: user-created\nsteps:\n  - uses: disable-user\n'
    node 'dialog button:first-of-type'; key Enter 13
    await_text 'Edit: Workflow YAML'
    shots workflow-yaml
    save
    reload '^button.*Expire'
    click 'Delete: Expire' '^button.*Confirm'
    confirm
fi

if part registration; then
    open clients '^button.*Initial access token'
    click 'Initial access token' '^button.*Create initial access token'
    click 'Create initial access token' '^textbox.*Count'
    fill Expiration 3600
    fill Count 2
    fill 'Web origins' https://shop.example.org
    shots create-token
    press Save
    node 'dialog input[readonly]'
    # The native dialog is the only recipient. Pipe its value directly to curl.
    call Accessibility.getFullAXTree
    jq -er '.result.nodes[]|select(.role.value=="textbox" and .name.value=="Initial access token")|"Authorization: Bearer " + .value.value' <<<"$reply" |
        curl -fsS -H @- -H 'Content-Type: application/json' "$url/campus/clients-registrations/default" \
            -d '{"clientId":"shop","publicClient":true,"redirectUris":["https://shop.example.org/"]}' | jq -e '.clientId=="shop"' >/dev/null
    node 'dialog button:last-of-type'; key Enter 13
    saved
    reload 'Remaining count'
    shots tokens
    admin clients-initial-access | jq -e '.[0].remainingCount==1' >/dev/null
    token_id=$(admin clients-initial-access | jq -er '.[0].id')
    click "Delete: $token_id" '^button.*Confirm'
    confirm
    reload 'No results found'
    click 'Client registration' '^button.*Create client policy'
    shots policies
    click 'Create client policy' '^button.*max-clients'
    shots policy-providers
    click max-clients 'Max Clients Per Realm'
    fill Name Capacity
    fill 'Max Clients Per Realm' 101
    shots policy
    save
    reload '^button.*Capacity'
    click Capacity '^textbox.*101'
    fill 'Max Clients Per Realm' 102
    save
    click Capacity '^textbox.*102'
    reload '^textbox.*102'
    click Cancel '^button.*Capacity'
    click 'Delete: Capacity' '^button.*Confirm'
    confirm
    click 'Authenticated access polices' '^button.*Create client policy'
    shots authenticated
fi

if part dashboard; then
    open welcome 'Documentation'
    shots dashboard
    click 'Server info' 'Enabled features'
    shots info
    press Next
    await_text '^button.*Previous'
    shots features 540
    fill 'Search by name' organizations
    await_text '^StaticText.*organizations'
    click 'Provider info' 'Search for provider'
    shots providers
    fill 'Search for provider' workflow-step
    await_text '^StaticText.*disable-user'
    shots provider-search
    call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"},{"name":"prefers-reduced-motion","value":"reduce"}]}'
    call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/info\"}"
    await_text 'العربية'
    shots rtl-dark
fi

if part realms; then
    call Network.clearBrowserCookies
    page=${url%/realms}/admin/master/console/
    attach; tall
    sign_in "$page" admin
    click 'Manage realms' '^button.*Create realm'
    shots realms
    click 'Create realm' '^textbox.*Realm name'
    fill 'Realm name' meadow
    shots create-realm
    save
    reload 'meadow .*Current realm'
    click 'Create realm' '^textbox.*Realm name'
    printf '%s\n' '{"realm":"arboretum","displayName":"The trees","enabled":true,"users":[{"username":"planter","enabled":true}]}' >"$run/trees.json"
    press Import
    node 'dialog input[type=file]'
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"dialog input[type=file]\"}"
    input=$(field nodeId)
    call DOM.setFileInputFiles "{\"nodeId\":$input,\"files\":[\"$run/trees.json\"]}"
    node 'dialog button:first-of-type'; key Enter 13
    await_text '^textbox.*arboretum'
    shots import
    save
    reload 'The trees'
    click Users '^button.*planter'
    shots imported-users
    click 'Manage realms' '^button.*Create realm'
    fill 'Search by name' absent
    await_text 'No results found'
    fill 'Search by name' meadow
    await_text '^button.*meadow'
    click 'Delete: meadow' '^button.*Confirm'
    confirm
    reload 'The trees'
    click 'Delete: arboretum' '^button.*Confirm'
    confirm
    reload 'master .*Current realm'
fi
