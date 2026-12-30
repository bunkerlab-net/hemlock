#!/usr/bin/env bash
# Open the native route tables in Chromium. Never read IDs from an old database.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-18963}
declare run url password session
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh

mailpit=$(docker run --detach --rm --init --memory 256m --no-healthcheck \
    -p 127.0.0.1::1025 -p 127.0.0.1::8025 --entrypoint timeout \
    docker.io/axllent/mailpit:v1.35.1@sha256:1f1a10999bb1ff72519f4d2693b1e08d878dd90f3beeb6abb5ecf1889f960721 \
    1500 /mailpit --smtp 0.0.0.0:1025 --listen 0.0.0.0:8025 --smtp-disable-rdns)
trap 'docker stop -t 1 "$mailpit" >/dev/null || true; cleanup' EXIT
smtp=$(docker port "$mailpit" 1025/tcp)
inbox="http://$(docker port "$mailpit" 8025/tcp)"
curl --retry 5 --retry-all-errors --retry-delay 1 -fsS -o /dev/null "$inbox/readyz"
PASSWORD="$password" jq -n --arg smtp "${smtp##*:}" '
    {realm:"campus",enabled:true,sslRequired:"none",eventsEnabled:true,adminEventsEnabled:true,
     organizationsEnabled:true,userManagedAccessAllowed:true,
     smtpServer:{host:"127.0.0.1",port:$smtp,from:"admin@campus.test"},
     roles:{realm:[{name:"reader"}]},groups:[{name:"Garden",subGroups:[{name:"Seeds"}]}],
     users:([{username:"ada",groups:["/Garden"],clientRoles:{"realm-management":["realm-admin"],account:["manage-account"]}},
             {username:"viewer",clientRoles:{"realm-management":["view-clients","view-realm","view-users","view-events","view-organizations","view-authorization","view-identity-providers"]}},
             {username:"visitor"}] | map({enabled:true,email:(.username+"@example.org"),emailVerified:true,
                 firstName:(.username|ascii_upcase),lastName:"Gardner",credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))}' >"$run/import/campus-realm.json"
HEMLOCK_FEATURES=spiffe BROWSER_TIMEOUT=1200 SERVER_TIMEOUT=1350 START_TIMEOUT=120 launch campus
page=${url%/realms}/admin/campus/console/
api=${url%/realms}/admin/realms/campus
manager=$(curl -fsS "$url/campus/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=password -d username=ada --data-urlencode "password=$password" | jq -er .access_token)
admin() {
    local path=$1
    shift
    curl -fsS -H "Authorization: Bearer $manager" -H 'Content-Type: application/json' "$api$path" "$@" || { echo "Fixture failed: $path" >&2; return 1; }
}
create() {
    admin "/$1" -D "$run/headers" -d "$2" >"$run/object"
    if [[ -s $run/object ]]; then jq -er '.id // ._id' "$run/object"
    else awk -F/ 'tolower($1) ~ /^location:/ {sub(/\r$/, "", $NF); print $NF; found=1} END{exit !found}' "$run/headers"; fi
}
declare -A ids
ids[USER]=$(admin '/users?username=ada' | jq -er '.[0].id')
ids[GROUP]=$(admin /groups | jq -er '.[0].id')
ids[LEAF]=$(admin "/groups/${ids[GROUP]}/children" | jq -er '.[0].id')
ids[ROLE]=$(admin /roles/reader | jq -er .id)
ids[FLOW]=$(admin /authentication/flows | jq -er '.[]|select(.alias=="browser").id')
ids[CLIENT]=$(create clients '{"clientId":"books","authorizationServicesEnabled":true,"serviceAccountsEnabled":true,"protocol":"openid-connect"}')
client=clients/${ids[CLIENT]}
admin "/$client/roles" -d '{"name":"editor"}'
ids[CHILD]=$(admin "/$client/roles/editor" | jq -er .id)
ids[SCOPE]=$(create client-scopes '{"name":"cataloguing","protocol":"openid-connect"}')
mapper='{"name":"tag","protocol":"openid-connect","protocolMapper":"oidc-hardcoded-claim-mapper","config":{"claim.name":"tag","claim.value":"library"}}'
ids[DEDICATED]=$(create "$client/protocol-mappers/models" "$mapper")
ids[MAPPER]=$(create "client-scopes/${ids[SCOPE]}/protocol-mappers/models" "$mapper")
server=$client/authz/resource-server
ids[AUTHSCOPE]=$(create "$server/scope" '{"name":"borrow"}')
ids[RESOURCE]=$(create "$server/resource" '{"name":"catalogue","uris":["/catalogue"]}')
policy='{"name":"readers","roles":[{"id":"reader"}]}'
ids[POLICY]=$(create "$server/policy/role" "$policy")
ids[PERM]=$(create "$server/permission/resource" '{"name":"access","policies":["readers"],"resources":["catalogue"]}')
admin '' -X PUT -d '{"adminPermissionsEnabled":true}'
ids[ADMIN]=$(admin '' | jq -er .adminPermissionsClient.id)
server=clients/${ids[ADMIN]}/authz/resource-server
ids[RULE]=$(create "$server/policy/role" "$policy")
ids[GRANT]=$(create "$server/permission/scope" '{"name":"see-groups","resourceType":"Groups","policies":["readers"],"scopes":["view"]}')
ids[ORG]=$(create organizations '{"name":"Gardeners","alias":"gardeners","enabled":true}')
ids[ORGGROUP]=$(create "organizations/${ids[ORG]}/groups" '{"name":"Team"}')
admin '/identity-provider/instances' -d '{"providerId":"oidc","alias":"partner","enabled":true,"config":{"clientId":"partner","authorizationUrl":"https://partner.test/auth","tokenUrl":"https://partner.test/token","clientSecret":"test"}}'
ids[BROKERMAP]=$(create identity-provider/instances/partner/mappers '{"name":"tag","identityProviderAlias":"partner","identityProviderMapper":"hardcoded-attribute-idp-mapper","config":{"attribute":"tag","attribute.value":"partner"}}')
ids[LDAP]=$(create components '{"name":"Hall","providerId":"ldap","providerType":"org.keycloak.storage.UserStorageProvider","config":{"enabled":["false"],"editMode":["READ_ONLY"],"connectionUrl":["ldap://127.0.0.1:1"],"usersDn":["ou=people,dc=example,dc=org"],"uuidLDAPAttribute":["entryUUID"],"usernameLDAPAttribute":["uid"],"rdnLDAPAttribute":["uid"],"userObjectClasses":["inetOrgPerson"]}}')
ids[LDAPMAP]=$(admin "/components?parent=${ids[LDAP]}" | jq -er '.[0].id')
ids[KERBEROS]=$(create components '{"name":"Tickets","providerId":"kerberos","providerType":"org.keycloak.storage.UserStorageProvider","config":{"enabled":["false"],"kerberosRealm":["CAMPUS.TEST"],"serverPrincipal":["HTTP/localhost@CAMPUS.TEST"],"keyTab":["/keytab"]}}')
keys=$(admin '/components?type=org.keycloak.keys.KeyProvider')
ids[KEY]=$(jq -er '.[0].id' <<<"$keys")
ids[KEYTYPE]=$(jq -er '.[0].providerId' <<<"$keys")
reg=$(admin '/components?type=org.keycloak.services.clientregistration.policy.ClientRegistrationPolicy' | jq -ec 'map(select(.subType=="anonymous"))[0]')
ids[REG]=$(jq -er .id <<<"$reg")
ids[REGTYPE]=$(jq -er .providerId <<<"$reg")
profile=$(admin /users/profile | jq '.unmanagedAttributePolicy="ADMIN_EDIT" | .groups+=[{name:"membership",displayHeader:"Membership"}]')
admin /users/profile -X PUT -d "$profile" >/dev/null
ids[GROUPNAME]=membership
admin /client-policies/profiles -X PUT -d '{"profiles":[{"name":"quiet profile","executors":[{"executor":"pkce-enforcer","configuration":{}}]}]}'
admin /client-policies/policies -X PUT -d '{"policies":[{"name":"library","enabled":false,"profiles":["quiet profile"],"conditions":[{"condition":"any-client","configuration":{}}]}]}'
ids[EXECUTOR]=pkce-enforcer
ids[CONDITION]=any-client
ids[FLOWDEF]=$(create workflows '{"name":"Trial","on":"user-created","steps":[{"uses":"disable-user","after":"1d"}]}')
admin "/workflows/${ids[FLOWDEF]}/activate/USERS/${ids[USER]}" -X POST
mkdir -p .tmp/shots/admin-routes

# A new target cannot satisfy an assertion with the previous document's heading.
current=
new_tab() {
    if [[ -n $current && -n $session ]]; then
        session=
        call Target.closeTarget "{\"targetId\":\"$current\"}"
    fi
    attach
    call Target.getTargetInfo
    current=$(field targetInfo.targetId)
    tall
}
failures=()
count=0
check_page() {
    local title=$1 tab=$2 start=$SECONDS actual
    ((++count))
    while (( SECONDS - start < 8 )); do
        tree >"$run/tree"
        if grep -Fq $'heading\t'"$title"$'\t' "$run/tree" && { [[ $tab == - ]] || grep -Fq $'heading\t'"$tab"$'\t' "$run/tree" || { [[ $tab == 'Access denied' ]] && grep -q 'Access denied' "$run/tree"; }; }; then
            if [[ $title == 'Access denied' || $tab == 'Access denied' ]] || ! grep -Eq '^(heading|StaticText).*Access denied' "$run/tree"; then return 0; fi
        fi
        if grep -q '^heading' "$run/tree" && (( SECONDS - start >= 2 )); then break; fi
    done
    actual=$(awk -F '\t' '$1=="heading" || ($1=="StaticText" && $2~/denied|failed|not found/) {print $2}' "$run/tree" | paste -sd,)
    failures+=("$who: $address wanted [$title, $tab], got [$actual]")
    printf 'Mismatch: %s\n' "${failures[-1]}"
}
visit() {
    address=$1
    new_tab
    call Page.navigate "{\"url\":\"$address\"}"
    check_page "$2" "$3"
}
resolve() {
    local part path=$1
    while [[ $path =~ (^|/)([A-Z]+)(/|$) ]]; do
        part=${BASH_REMATCH[2]}
        path=${path/\/$part\//\/${ids[$part]}\/}
        if [[ $path == */"$part" ]]; then path=${path%/*}/${ids[$part]}; fi
    done
    printf '%s' "$path"
}
login() {
    who=$1
    address=$page#/campus/$2
    new_tab
    call Network.clearBrowserCookies
    sign_in "$address" "$who"
    check_page "$3" "$4"
}
shots() {
    [[ ${SHOTS:-yes} == yes ]] || return 0
    local name=admin-routes/$1 offset=${2:-220}
    size 1440 900 1; scroll_by -60000; shot "$name-wide"
    size 720 450 2; scroll_by -60000; scroll_by $((offset/3)); shot "$name-200"
    size 320 225 4; scroll_by -60000; scroll_by "$offset"; shot "$name-400"
    size 390 844 1; scroll_by -60000; scroll_by $((offset/2)); shot "$name-phone"
    scroll_by -60000; tall
}

# Keep optional action failures in the same report as bad addresses.
choose_action() {
    local start=$SECONDS
    if grep -Fq $'button\t'"$1"$'\t' "$run/tree"; then
        press "$1"
        while (( SECONDS - start < 6 )); do
            tree >"$run/tree"
            if grep -Eq "$2" "$run/tree"; then return 0; fi
        done
    fi
    failures+=("$who: $address, $1 did not lead to $2")
    grep -E '^(button|StaticText|heading)' "$run/tree" | tail -n 32 >&2
    printf 'Mismatch: %s\n' "${failures[-1]}"
    return 1
}

inspect_tab() {
    case "$1" in
        users/USER/organizations)
            if choose_action 'Join organization' '^button.*Gardeners' && choose_action Gardeners '^button.*Remove: Gardeners'; then
                shots memberships 345
                if choose_action 'Show group memberships: Gardeners' '^button.*Cancel'; then
                    choose_action Cancel '^button.*Remove: Gardeners' || return 0
                fi
                if choose_action 'Remove: Gardeners' '^button.*Confirm' && choose_action Confirm 'No results found' &&
                    choose_action 'Send invite' '^button.*Gardeners' && choose_action Gardeners 'Changes saved'; then
                    if ! curl -fsS "$inbox/api/v1/message/latest" | jq -e '.To[0].Address=="ada@example.org"' >/dev/null; then failures+=('User invitation did not arrive'); fi
                fi
            fi ;;
        users/USER/workflows)
            if choose_action Details '^button.*Workflow YAML'; then
                choose_action 'Workflow YAML' 'user-created' || return 0
                shots user-workflows 420
            fi ;;
        users/USER/events|clients/CLIENT/events)
            if choose_action 'Admin events' '^heading.*Admin events'; then shots "${1%%/*}-events" 300; fi ;;
        client-scopes/SCOPE/events|roles/ROLE/events) shots "${1%%/*}-events" 300 ;;
        groups/GROUP/events|organizations/ORG/groups/ORGGROUP/events)
            if choose_action 'Membership events' '^heading.*Membership events' && choose_action 'Child group events' '^heading.*Child group events'; then
                shots "${1%%/*}-group-events" 390
            fi ;;
    esac
}

login ada "users/${ids[USER]}/credentials" ada Credentials
call Page.getNavigationHistory
[[ $(field 'entries[.result.currentIndex].url') == "$address" ]] || failures+=("Sign-in lost $address")
press Clients
check_page Clients Clients
call Page.getNavigationHistory
prior=$(field 'entries[.result.currentIndex-1].id')
next=$(field 'entries[.result.currentIndex].id')
call Page.navigateToHistoryEntry "{\"entryId\":$prior}"
check_page ada Credentials
call Page.navigateToHistoryEntry "{\"entryId\":$next}"
check_page Clients Clients
call Page.getFrameTree
previous=$(field frameTree.frame.loaderId)
call Page.reload
start=$SECONDS
while (( SECONDS - start < 8 )); do
    call Page.getFrameTree
    [[ $(field frameTree.frame.loaderId) != "$previous" ]] && break
done
[[ $(field frameTree.frame.loaderId) != "$previous" ]] || failures+=('Reload kept old document')
check_page Clients Clients
visit "$page#/" 'Welcome to campus' Welcome
visit "$page#/campus/us%65rs/${ids[USER]}/set%74ings/" ada Details
visit "$page#/campus/users/missing/settings" Users -
visit "$page#/campus/users/${ids[USER]}" 'Access denied' -
visit "$page#/campus/users/${ids[USER]}/unknown" Users 'Access denied'
visit "$page#/campus/users/%ZZ/settings" 'Access denied' -

while IFS=$'\t' read -r pattern title selected; do
    if [[ ${AREA:-all} == tabs && ! $pattern =~ ^(clients|users|client-scopes|roles|groups|organizations)/[^/]+/(events|organizations|workflows)$ ]]; then continue; fi
    path=$(resolve "$pattern")
    visit "$page#/campus/${path#/}" "$title" "$selected"
    inspect_tab "$pattern"
done < <(awk -F ' ; ' 'NF==6 {print $1"\t"$5"\t"$6}' console/office/src/routes_tests.blood)
while IFS=$'\t' read -r path title; do
    visit "$url/campus/account$path" "$title" -
done < <(awk -F ' ; ' 'NF==4 {print $1"\t"$4}' console/account/src/routes_tests.blood)

# One listing per area, then a representative action that a viewer lacks.
for who in viewer visitor; do
    if [[ $who == viewer ]]; then login viewer users Users -; else login visitor users 'Access denied' -; fi
    while IFS=$'\t' read -r pattern title selected; do
        if [[ $who == visitor ]]; then title='Access denied'; selected=-; fi
        if [[ $who == viewer && $pattern == users/USER/workflows ]]; then title=Users; selected='Access denied'; fi
        visit "$page#/campus/$(resolve "$pattern")" "$title" "$selected"
        if grep -Eq '^button[[:space:]]+(Join organization|Send invite|Remove: Gardeners)' "$run/tree"; then failures+=("$who: can change memberships"); fi
    done < <(awk -F ' ; ' 'NF==6 && ($1 ~ /\/events$/ && $1 !~ /^realm-settings/ || $1 ~ /^users\/USER\/(organizations|workflows)$/) {print $1"\t"$5"\t"$6}' console/office/src/routes_tests.blood)
    while IFS=$'\t' read -r path title selected; do
        if [[ $who == visitor || $path == workflows ]]; then title='Access denied'; selected=-; fi
        visit "$page#/campus/$path" "$title" "$selected"
        if [[ $who == visitor ]] && grep -Eq '^button[[:space:]]+(Clients|Realm settings|Organizations|Users|Roles|Groups|Sessions|Authentication|Events|Workflows|Identity providers|User federation)[[:space:]]' "$run/tree"; then
            failures+=("$who: restricted menu at $path")
        fi
    done < <(awk -F ' ; ' 'NF==6 && $1 !~ /\// && $1 !~ /^(welcome|info|providers|realms)$/ {print $1"\t"$5"\t"$6}' console/office/src/routes_tests.blood)
done
printf '%d browser routes, %d failures\n' "$count" "${#failures[@]}"
if (( ${#failures[@]} )); then printf '%s\n' "${failures[@]}" >&2; exit 1; fi
