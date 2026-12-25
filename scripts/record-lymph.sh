#!/usr/bin/env bash
# Records what Keycloak 26.8.4 decides, for the tests of `lymph`. Run it again when the reference
# version changes, and read the difference. Needs Docker, curl and jq.
#
# `wards.json` and `lab.json` in packages/lymph/testdata are realms, and this script imports them. It
# writes the answers next to them. All ids are chosen there, but for those of two clients that
# Keycloak makes itself. They become `client-management` and `client-permissions`.
#
# Without arguments it records everything. Otherwise name the parts: wards, matrix, lab, mistakes.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=$PWD/packages/lymph/testdata
name="hemlock-record-lymph-$$"
work=$(mktemp -d)

cleanup() {
    docker rm --force --volumes "$name" > /dev/null 2>&1 || true
    rm -r "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The container's own time limit removes it if this script is killed.
docker run --detach --rm --name "$name" --memory 1g --publish 127.0.0.1::8080 \
    --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
    --entrypoint timeout "$image" 1700 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false > /dev/null
url="http://$(docker port "$name" 8080)"
tries=0
until curl --fail --silent --max-time 2 --output /dev/null "$url/realms/master"; do
    tries=$((tries + 1))
    if [ "$tries" -gt 180 ]; then
        docker logs --tail 30 "$name" >&2
        exit 1
    fi
    sleep 1
done

new_token() {
    token=$(curl --fail --silent --show-error "$url/realms/master/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
}

# send METHOD URL [JSON] [TOKEN]. Sets `status` and `answer`.
send() {
    printf '%s' "${3:-}" > "$work/request.json"
    status=$(curl --silent --show-error --globoff --request "$1" "$2" --output "$work/answer" --write-out '%{http_code}' \
        --header "Authorization: Bearer ${4:-$token}" --header "Accept: application/json" \
        ${3:+--header "Content-Type: application/json" --data-binary "@$work/request.json"})
    answer=$(tr -d '\0' < "$work/answer")
}

# admin METHOD PATH [JSON], for what has to succeed.
admin() {
    send "$1" "$url/admin/realms/$realm$2" "${3:-}"
    case $status in 2*) ;; *) echo "$realm: $1 $2 gave $status: $answer" >&2; docker logs --tail 30 "$name" >&2; exit 1 ;; esac
}

# plant REALM. Imports the realm of that name, and finds the ids that Keycloak chose.
plant() {
    realm=$1
    new_token
    send POST "$url/admin/realms" "$(jq --compact-output . "$out/$realm.json")"
    [ "$status" = 201 ] || { echo "$realm gave $status: $answer" >&2; exit 1; }
    # Its page would interrupt every login.
    admin PUT /authentication/required-actions/VERIFY_PROFILE '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
    admin GET "/clients?clientId=realm-management"
    management=$(jq --raw-output '.[0].id' <<< "$answer")
}

# Tokens of the people in the realm, by username or by username and client.
declare -A tokens
token_of() {
    [ -n "${tokens[$1]:-}" ] || tokens[$1]=$(curl --fail --silent --show-error "$url/realms/$realm/protocol/openid-connect/token" --data grant_type=password \
        --data "client_id=${2:-door}" --data "username=${1%@*}" --data password=pw | jq --raw-output .access_token)
}

# ---------------------------------------------------------------- admin permissions

# permit NAME TYPE SCOPES RESOURCES POLICIES. `-` stands for all resources of the type.
permit() {
    admin POST "$guard/permission/scope" "$(jq --null-input --compact-output --arg name "$1" --arg type "$2" --arg scopes "$3" --arg resources "$4" --arg policies "$5" \
        '{id: "permission-\($name)", name: $name, resourceType: $type, scopes: ($scopes / ","), policies: ($policies / ",")} + if $resources == "-" then {} else {resources: ($resources / ",")} end')"
}

# ask WHO PATH FILTER. Adds what somebody gets, cut down by a filter for jq.
ask() {
    token_of "$1"
    send GET "$url/admin/realms/$realm${2//client-management/$management}" "" "${tokens[$1]}"
    if [ "$status" = 200 ]; then answer=$(jq --compact-output "$3" <<< "$answer"); else answer=null; fi
    jq --null-input --compact-output --arg who "$1" --arg path "$2" --argjson status "$status" --argjson answer "$answer" \
        '[$who, $path, $status] + if $answer == null then [] else [$answer] end' >> "$work/asked"
}

# wonder WHO TYPE RESOURCE. Adds what the evaluation page says about an administrator.
wonder() {
    admin POST "$guard/policy/evaluate" "{\"userId\":\"user-$1\",\"clientId\":\"client-door\",\"resourceType\":\"$2\",\"resources\":[{\"name\":\"$3\"}],\"roleIds\":[],\"context\":{\"attributes\":{}}}"
    jq --compact-output --arg who "$1" --arg about "evaluate $2 $3" 'def names: map(.name) | sort;
        [$who, $about, 200, {status, results: [.results[] | {status, resource: .resource.name, allowed: (.allowedScopes | names), denied: (.deniedScopes | names),
        policies: ([.policies[] | {name: .policy.name, status, scopes: ((.scopes // []) | sort), within: ([.associatedPolicies[] | {name: .policy.name, status}] | sort_by(.name))}] | sort_by(.name))}]}]' <<< "$answer" >> "$work/asked"
}

finish_scenario() {
    jq --slurp --compact-output --arg name "$scenario" --argjson permissions "$permissions" '{name: $name, permissions: $permissions, asked: .}' "$work/asked" >> "$work/scenarios"
    : > "$work/asked"
    local own
    for own in $(jq --raw-output '.[][0]' <<< "$permissions"); do admin DELETE "$guard/permission/scope/permission-$own"; done
}

# begin NAME PERMISSION... Each permission is `TYPE SCOPES RESOURCES POLICIES`.
begin() {
    scenario=$1
    shift
    permissions='[]'
    : > "$work/asked"
    new_token
    local own type scopes resources policies place=0
    for own in "$@"; do
        place=$((place + 1))
        read -r type scopes resources policies <<< "$own"
        permit "$place" "$type" "$scopes" "$resources" "$policies"
        permissions=$(jq --compact-output --arg name "$place" --arg type "$type" --arg scopes "$scopes" --arg resources "$resources" --arg policies "$policies" \
            '. + [[$name, $type, $scopes, $resources, $policies]]' <<< "$permissions")
    done
}

# Whether lists are asked for too. They are where a permission is about all objects of a type, or about
# single ones.
lists=yes
list() { [ "$lists" = no ] || ask "$@"; }

ask_users() {
    list "$1" "/users?max=100" 'map(.username) | sort'
    list "$1" "/users?first=1&max=2" 'map(.username)'
    list "$1" "/users?username=a" 'map(.username) | sort'
    list "$1" "/users/count" .
    local who
    for who in ann bob cat dan eve fay; do ask "$1" "/users/user-$who" .access; done
}

ask_groups() {
    list "$1" "/groups?populateHierarchy=false&search=" 'map(.name) | sort'
    list "$1" "/groups?populateHierarchy=false" 'map(.name) | sort'
    list "$1" "/groups/count" .count
    list "$1" "/groups/group-a/children" 'map(.name) | sort'
    list "$1" "/groups/group-a/members" 'map(.username) | sort'
    local which
    for which in a child b; do ask "$1" "/groups/group-$which" .access; done
}

ask_clients() {
    list "$1" "/clients?max=100" 'map(.clientId) | map(select(IN("shop", "lab", "door", "gate", "admin-permissions", "realm-management"))) | sort'
    list "$1" "/clients?clientId=o&search=true&first=0&max=3" 'map(.clientId)'
    ask "$1" "/clients/client-shop" .access
    ask "$1" "/clients/client-lab" .access
    ask "$1" "/clients/client-management" .access
}

ask_roles() {
    local names='map(.name) | sort'
    ask "$1" "/users/user-dan/role-mappings/realm/available" "$names"
    ask "$1" "/users/user-dan/role-mappings/clients/client-shop/available" "$names"
    ask "$1" "/users/user-dan/role-mappings/clients/client-management/available" "$names"
    ask "$1" "/clients/client-lab/scope-mappings/realm/available" "$names"
    ask "$1" "/clients/client-lab/scope-mappings/clients/client-shop/available" "$names"
    ask "$1" "/roles-by-id/role-nurse" .name
    ask "$1" "/roles-by-id/role-buyer" .name
}

ask_organizations() {
    list "$1" /organizations 'map(.name) | sort'
    list "$1" /organizations/count .
    ask "$1" /organizations/org-red .name
    ask "$1" /organizations/org-blue .name
}

prepare_wards() {
    plant wards
    admin GET "/clients?clientId=admin-permissions"
    guard=/clients/$(jq --raw-output '.[0].id' <<< "$answer")/authz/resource-server
    # Without this scope a token is not good for the admin API.
    admin GET /client-scopes
    local api client
    api=$(jq --raw-output '.[] | select(.name == "kc-admin-api") | .id' <<< "$answer")
    for client in door gate; do admin PUT "/clients/client-$client/default-client-scopes/$api"; done
    while read -r type policy; do admin POST "$guard/policy/$type" "$policy"; done < <(jq --raw-output '.[] | "\(.type) \(tojson)"' "$out/wards-policies.json")
    : > "$work/scenarios"
}

record_wards() {
    prepare_wards
    begin none
    for who in una nil max ivy kim top; do ask_users $who; ask_groups $who; ask_clients $who; ask_roles $who; ask_organizations $who; done
    finish_scenario

    # One permission of each kind, asked by somebody who has it.
    while read -r title type scopes resources; do
        case $title in members-* | all-of-a) lists=no ;; *) lists=yes ;; esac
        begin "$title" "$type $scopes $resources una"
        ask_users una; ask_groups una; ask_clients una; ask_roles una; ask_organizations una
        case $type in
            Users) wonder una Users user-ann; wonder una Users user-dan; wonder una Users Users ;;
            Groups) wonder una Groups group-a; wonder una Groups group-child; wonder una Users user-ann; wonder una Users user-dan ;;
            Clients) wonder una Clients client-shop; wonder una Clients client-lab ;;
            Roles) wonder una Roles role-nurse; wonder una Roles role-buyer ;;
            Organizations) wonder una Organizations org-red; wonder una Organizations org-blue ;;
        esac
        finish_scenario
    done << 'END'
view-users Users view -
manage-users Users manage -
view-manage-users Users view,manage -
view-ann Users view user-ann
all-of-ann Users view,manage,impersonate,delegate,map-roles,manage-group-membership,reset-password user-ann
all-of-users Users view,manage,impersonate,delegate,map-roles,manage-group-membership,reset-password -
reset-users Users view,reset-password -
map-users Users view,map-roles -
view-groups Groups view -
manage-groups Groups manage -
all-of-groups Groups view,manage,view-members,manage-members,manage-membership,manage-membership-of-members,impersonate-members,delegate-members -
view-a Groups view group-a
members-a Groups view,view-members group-a
all-of-a Groups view,manage,view-members,manage-members,manage-membership,manage-membership-of-members,impersonate-members,delegate-members group-a
members-child Groups view,view-members group-child
view-clients Clients view -
manage-clients Clients manage -
map-clients Clients view,map-roles,map-roles-client-scope,map-roles-composite -
view-shop Clients view client-shop
manage-shop Clients manage client-shop
map-shop Clients map-roles,map-roles-client-scope,map-roles-composite client-shop
map-roles Roles map-role,map-role-client-scope,map-role-composite -
map-nurse Roles map-role role-nurse
map-nurse-scope Roles map-role-client-scope role-nurse
map-wrapper Roles map-role,map-role-composite role-wrapper,role-buyer
view-organizations Organizations view -
manage-organizations Organizations manage -
view-red Organizations view org-red
manage-red Organizations view,manage org-red
END

    lists=no
    # What the policies of a permission decide, for people who are and are not meant.
    while read -r title policies; do
        begin "$title" "Users view,manage - $policies" "Groups view group-a $policies"
        for who in una rex gil; do
            ask_users $who
            for which in a b; do ask $who "/groups/group-$which" .access; done
            wonder $who Users user-ann
        done
        finish_scenario
    done << 'END'
by-user una
by-not-user not-una
by-two-users una,rex
by-both-users pair
by-role warden
by-role-of-another nurse
by-required-roles warden-and-nurse
by-any-role warden-or-nurse
by-not-role not-warden
by-group night
by-parent-group wardens
by-group-tree wardens-tree
by-not-group not-wardens-tree
by-client door
by-other-client shop
by-client-and-user door,una
by-time always
by-past never
by-past-and-user never,una
by-not-past not-never,una
by-regex named-una
by-scope mail
by-all-of una-always
by-any-of una-or-rex
by-most-of most
by-none-of not-una-or-rex
by-nested nested
by-group-tree-or-user wardens-tree,una
by-parent-group-and-user wardens,una
by-user-in-both una,una-or-rex
END

    # Permissions that meet each other.
    while read -r title list; do
        IFS=';' read -ra parts <<< "$list"
        begin "$title" "${parts[@]}"
        ask_users una; ask_groups una; ask_clients una; ask_organizations una
        wonder una Users user-ann; wonder una Users user-eve; wonder una Users user-cat; wonder una Groups group-a
        finish_scenario
    done << 'END'
others-see-all Users view - una;Users view - rex
others-manage-all Users view - una;Users manage - rex
others-see-ann Users view - una;Users view user-ann rex
others-manage-ann Users view - una;Users manage user-ann rex
others-see-a Users view - una;Groups view-members group-a rex
others-see-group-a Users view - una;Groups view group-a rex
others-see-child Groups view,view-members group-a una;Groups view,view-members group-child rex
others-see-members Users view - una;Groups view-members - rex
others-see-client Clients view - una;Clients view client-shop rex
others-manage-client Clients view - una;Clients manage client-shop rex
others-see-red Organizations view - una;Organizations view org-red rex
others-see-one-group Groups view - una;Groups view group-a rex
two-of-ann Users view user-ann una;Users view user-ann rex
two-of-ann-and-bob Users view user-ann,user-bob una;Users view user-ann not-una
not-ann-but-all Users view - una;Users view user-ann not-una
ann-but-not-all Users view - not-una;Users view user-ann una
child-under-refused-parent Users view - una;Groups view-members group-a not-una;Groups view-members group-child una
deep-under-refused-parent Users view - una;Groups view-members group-a not-una;Groups view-members group-deep una
refused-child-under-parent Groups view-members group-a una;Groups view-members group-child not-una
other-scope-at-child Groups view-members,manage-members group-a una;Groups view-members group-child not-una
manage-at-child Groups view-members group-a una;Groups manage-members group-child una
manage-refused-at-child Groups view-members,manage-members group-a una;Groups manage-members group-child not-una
members-of-both Groups view-members group-a una;Groups view-members group-b una
members-of-one Groups view-members group-a una;Groups view-members group-b not-una
members-all-but-b Groups view-members - una;Groups view-members group-b not-una
no-members-but-a Users view - una;Groups view-members - not-una;Groups view-members group-a una
no-members-but-ann Users view - una;Groups view-members - not-una;Users view user-ann una
reset-refused Users view,manage - una;Users reset-password - not-una
reset-refused-for-ann Users view,manage - una;Users reset-password user-ann not-una
manage-without-view Users manage - una;Users view - not-una
wide-and-narrow Users view - una;Users manage user-ann una;Groups manage-members group-b una
roles-of-shop Users view,map-roles - una;Clients map-roles client-shop una;Roles map-role role-nurse una
END

    # A client that may only ask for some roles, and roles that count in full.
    begin narrow-client "Users view - warden-and-nurse,una-or-rex" "Users view user-dan full-warden"
    token_of rex@gate gate
    for who in rex rex@gate; do ask $who "/users?max=100" 'map(.username) | sort'; ask $who /users/user-ann .access; ask $who /users/user-dan .access; done
    finish_scenario

    # Whether somebody can put a role into another one.
    begin composites "Roles map-role-composite role-warden una" "Clients map-roles-composite client-shop una"
    for who in una max kim top; do
        token_of $who
        for child in role-warden role-buyer role-wrapper role-matron; do
            send POST "$url/admin/realms/wards/roles-by-id/role-nurse/composites" "[{\"id\":\"$child\"}]" "${tokens[$who]}"
            jq --null-input --compact-output --arg who "$who" --arg path "compose $child" --argjson status "$status" '[$who, $path, $status]' >> "$work/asked"
            [ "$status" != 204 ] || admin DELETE /roles-by-id/role-nurse/composites "[{\"id\":\"$child\"}]"
        done
    done
    finish_scenario

    # The same people while the realm has no fine-grained permissions.
    begin switched-off "Users view,manage - una" "Users map-roles user-dan max"
    admin PUT "" '{"adminPermissionsEnabled":false}'
    for who in una max ivy top; do ask_users $who; ask_groups $who; ask_roles $who; done
    admin PUT "" '{"adminPermissionsEnabled":true}'
    finish_scenario
    write_scenarios wards-answers
}

# Every combination of permissions on a user, a group of the user, all groups and all users. Each is
# absent, for una, against her, or for somebody else.
record_matrix() {
    prepare_wards
    local policies=(- una not-una rex) one group groups all parts
    for one in "${policies[@]}"; do for group in "${policies[@]}"; do for groups in "${policies[@]}"; do for all in "${policies[@]}"; do
        parts=()
        [ "$one" = - ] || parts+=("Users view user-ann $one")
        [ "$group" = - ] || parts+=("Groups view-members group-a $group")
        [ "$groups" = - ] || parts+=("Groups view-members - $groups")
        [ "$all" = - ] || parts+=("Users view - $all")
        begin "$one $group $groups $all" "${parts[@]}"
        for who in ann bob cat dan eve; do ask una "/users/user-$who" .access.view; done
        finish_scenario
    done; done; done; done
    write_scenarios matrix-answers
}

# ---------------------------------------------------------------- permissions of other clients

# Settings that follow from the number `$n`. Every choice is a throw of dice that depends on it.
# shellcheck disable=SC2016 # The variables are for jq.
server_program='
def dice($i; $sides): ((($n * 7919 + $i * 104729 + 17) * 16807 % 2147483647) * 48271 % 2147483647) / 7 | floor % $sides;
def some($i; $from): [$from | to_entries[] | select(dice($i * 10 + .key; 3) > 0) | .value];
def config($values): $values | with_entries(select(.value != null) | .value |= if type == "array" then tojson else . end);
# Only what the server owns is found by name.
def called: if .owner then ._id else .name end;
def strategy($i): ["UNANIMOUS", "UNANIMOUS", "AFFIRMATIVE", "CONSENSUS"][dice($i; 4)];
[range(5) | {
    _id: "resource-\($n)-\(.)", name: "r\(.)",
    type: [null, "t1", "t1", "t2"][dice(100 + .; 4)],
    owner: [null, null, {name: "una"}, {name: "rex"}][dice(110 + .; 4)],
    ownerManagedAccess: (dice(120 + .; 3) == 0),
    uris: [],
    scopes: [some(130 + .; ["s1", "s2", "s3"])[] | {name: .}]
} | with_entries(select(.value != null))] as $resources
| ["una", "rex", "buyer", "seller", "not-rex", "either", "most"] as $policies
| {
    allowRemoteResourceManagement: true,
    policyEnforcementMode: ["ENFORCING", "ENFORCING", "ENFORCING", "PERMISSIVE", "DISABLED"][if $n % 10 == 9 then 4 else dice(1; 4) end],
    decisionStrategy: ["UNANIMOUS", "AFFIRMATIVE"][dice(2; 2)],
    scopes: [range(1; 4) | {id: "scope-\($n)-\(.)", name: "s\(.)"}],
    resources: $resources,
    policies: ([
        {name: "una", type: "user", config: config({users: ["una"]})},
        {name: "rex", type: "user", config: config({users: ["rex"]})},
        {name: "buyer", type: "role", config: config({roles: [{id: "buyer", required: false}]})},
        {name: "seller", type: "role", config: config({roles: [{id: "seller", required: true}]})},
        {name: "not-rex", type: "user", logic: "NEGATIVE", config: config({users: ["rex"]})},
        {name: "either", type: "aggregate", decisionStrategy: strategy(3), logic: ["POSITIVE", "NEGATIVE"][dice(4; 2)], config: config({applyPolicies: ["una", "seller"]})},
        {name: "most", type: "aggregate", decisionStrategy: strategy(5), config: config({applyPolicies: ["una", "rex", "either"]})}
    ] + [range(5) | . as $p
        | $resources[dice(200 + $p; 5)] as $one
        | some(210 + $p; [$one.scopes[].name]) as $picked
        | [dice(220 + $p; 5), ($picked | length)] as [$kind, $count]
        | (if $kind == 1 and $count > 0 then {type: "scope", resources: [$one | called], scopes: $picked}
            elif $kind == 2 then {type: "resource", defaultResourceType: ["t1", "t2"][dice(230 + $p; 2)]}
            elif $kind == 3 then {type: "scope", scopes: ["s\(1 + dice(240 + $p; 3))"]}
            elif $kind == 4 then {type: "scope", scopes: ["s\(1 + dice(240 + $p; 3))"], defaultResourceType: ["t1", "t2"][dice(230 + $p; 2)]}
            else {type: "resource", resources: ([$one, $resources[dice(250 + $p; 5)] | called] | unique)} end)
        | {name: "p\($p)", type, decisionStrategy: strategy(260 + $p), logic: ["POSITIVE", "POSITIVE", "POSITIVE", "NEGATIVE"][dice(270 + $p; 4)],
            config: config({resources, scopes, defaultResourceType, applyPolicies: ([range(1 + dice(280 + $p; 3)) | $policies[dice(290 + $p * 3 + .; 7)]] | unique)})}
    ] | map(.id = "policy-\($n)-\(.name)"))
}'

# demand WHO PERMISSION... Adds the permissions that somebody gets with a request at the token
# endpoint. `uri:` and `like:` before a permission stand for the two ways to ask for a URI, and
# `claims` pushes a claim. The service account of the client is called `itself`.
demand() {
    local who=$1 own fields=()
    shift
    if [ "$who" = itself ]; then
        tokens[itself]=$(curl --fail --silent --show-error "$url/realms/$realm/protocol/openid-connect/token" --data grant_type=client_credentials \
            --data "client_id=$bench" --data client_secret=s | jq --raw-output .access_token)
    else
        token_of "$who"
    fi
    for own in "$@"; do
        case $own in
            claims) fields+=(--data-urlencode "claim_token=$(printf '{"colour":["green"],"kc.time.year":["1999"]}' | base64 -w0)" --data claim_token_format=urn:ietf:params:oauth:token-type:jwt) ;;
            uri:*) fields+=(--data permission_resource_format=uri --data-urlencode "permission=${own#uri:}") ;;
            like:*) fields+=(--data permission_resource_format=uri --data permission_resource_matching_uri=true --data-urlencode "permission=${own#like:}") ;;
            *) fields+=(--data-urlencode "permission=$own") ;;
        esac
    done
    status=$(curl --silent --show-error --output "$work/answer" --write-out '%{http_code}' "$url/realms/$realm/protocol/openid-connect/token" \
        --header "Authorization: Bearer ${tokens[$who]}" --data-urlencode grant_type=urn:ietf:params:oauth:grant-type:uma-ticket \
        --data "audience=$bench" --data response_mode=permissions "${fields[@]}")
    jq --compact-output --arg who "$who" --arg path "$*" --argjson status "$status" \
        '[$who, $path, $status, if type == "array" then map(if .scopes then .scopes |= sort else . end) | sort_by([.rsid, .scopes]) else . end]' "$work/answer" >> "$work/asked"
}

# reveal WHO. Adds the claims of the token that somebody asks with.
reveal() {
    local claims
    claims=$(cut -d. -f2 <<< "${tokens[$1]}" | tr _- /+)
    while [ $((${#claims} % 4)) != 0 ]; do claims+='='; done
    base64 -d <<< "$claims" | jq --compact-output --arg who "$1" '[$who, "reveal", 200, .]' >> "$work/asked"
}

# examine WHO RESOURCE [ATTRIBUTES] [ROLES]. Adds what the evaluation page says. `-` stands for all
# resources, and `name#scope` asks for one scope.
examine() {
    admin POST "$guard/policy/evaluate" "$(jq --null-input --compact-output --arg who "$1" --arg about "$2" --argjson attributes "${3:-{\}}" --argjson roles "${4:-[]}" \
        '{userId: "user-\($who)", clientId: "client-door", roleIds: $roles, context: {attributes: $attributes},
        resources: (if $about == "-" then [] else [$about / "#" | {name: .[0], scopes: (.[1:] | map({name: .}))}] end)}')"
    jq --compact-output --arg who "$1" --arg about "evaluate $2" --argjson attributes "${3:-{\}}" --argjson roles "${4:-[]}" 'def names: map(.name) | sort;
        [$who, $about, 200, {status, results: ([.results[] | {status, resource: .resource.name, scopes: ((.scopes // []) | names), allowed: ((.allowedScopes // []) | names),
        policies: ([.policies[] | {name: .policy.name, status, scopes: ((.scopes // []) | sort), within: ([.associatedPolicies[]? | {name: .policy.name, status}] | sort_by(.name))}] | sort_by(.name))}]
        | sort_by(.resource)), permissions: ([.rpt.authorization.permissions[]? | {rsname, scopes: ((.scopes // []) | sort)}] | sort_by([.rsname, .scopes]))}, $attributes, $roles]' <<< "$answer" >> "$work/asked"
}

# Adds the server, some with what they export, and the answers so far.
finish_server() {
    answer=null
    [ "${1:-0}" -gt 5 ] || admin GET "$guard/settings"
    jq --slurp --compact-output --arg name "$bench" --slurpfile settings "$work/settings" --argjson export "$answer" \
        '{name: $name, settings: $settings[0], export: $export, asked: .}' "$work/asked" >> "$work/scenarios"
    : > "$work/asked"
}

record_lab() {
    plant lab
    local who own n api
    : > "$work/scenarios"
    : > "$work/asked"

    bench=bench guard=/clients/client-bench/authz/resource-server
    jq '.clients[] | select(.clientId == "bench") | .authorizationSettings' "$out/lab.json" > "$work/settings"
    for who in una rex nil itself; do
        demand $who
        for own in one two new pages bare of-una resource-one resource-missing nothing one#read one#read,write one#burn two#write two#burn two#read,burn '#lone' '#read' '#read,lone' '#nothing' \
            one#nothing one#read,nothing resource-type:urn:lab:paper resource-type-any:urn:lab:paper resource-type-any:urn:lab:paper#read resource-type-owner:urn:lab:paper \
            resource-type-instance:urn:lab:paper resource-type:nothing uri:/one/* uri:/first uri:/one/deep like:/one/deep like:/two/7 like:/two/new like:/two/new/ like:/two/a.html \
            like:/elsewhere like:/one/x#read uri: bare#read claims; do
            demand $who "$own"
        done
        demand $who one two#burn
        demand $who one#read one#write
        demand $who one nothing
        demand $who claims one
        reveal $who
    done
    # Each policy on its own, seen through a permission for a resource without anything else.
    for own in una people buyer buyer-keeper seller staff staff-tree teams door mail address from office day riga red rooms mail-text from-context both deep; do
        new_token
        admin POST "$guard/permission/resource" "{\"id\":\"permission-probe\",\"name\":\"probe $own\",\"resources\":[\"bare\"],\"policies\":[\"$own\"]}"
        for who in una rex nil; do
            demand $who bare
            examine $who bare
            examine $who bare '{"kc.time.date_time":"2030-04-05 16:20:00","colour":"red,blue"}'
            examine $who bare '{"kc.time.date_time":"2031-01-01 08:50:00","kc.client.id":"gate","colour":"green"}'
        done
        examine nil bare '{}' '["buyer"]'
        # The clock has these parts too.
        examine nil bare '{"kc.time.date_time":"2030-03-05 09:15:00"}'
        examine nil bare '{"kc.time.date_time":"2030-12-31 12:00:00"}'
        examine nil bare '{"kc.time.date_time":"2030-06-05 17:45:59"}'
        examine nil bare '{"kc.time.date_time":"2030-01-01 00:00:00"}'
        admin DELETE "$guard/permission/resource/permission-probe"
    done
    new_token
    for who in una rex nil; do examine $who -; examine $who one#read; examine $who two; done
    finish_server

    bench=spare guard=/clients/client-spare/authz/resource-server
    echo null > "$work/settings"
    demand una
    examine una -
    finish_server

    for n in $(seq 1 28); do
        new_token
        bench=bench-$n guard=/clients/client-bench-$n/authz/resource-server
        jq --null-input --compact-output --argjson n "$n" "$server_program" > "$work/settings"
        admin POST /clients "$(jq --compact-output --arg name "$bench" '{id: "client-\($name)", clientId: $name, secret: "s", serviceAccountsEnabled: true, authorizationServicesEnabled: true, authorizationSettings: .}' "$work/settings")"
        for who in una rex; do
            demand $who
            for own in r0 r1 r2 r3 r4 r1#s1 r2#s2,s3 '#s1' '#s2,s3' resource-type:t1 resource-type-any:t1#s2 resource-type-owner:t1; do demand $who "$own"; done
            demand $who r0#s1 r3
            examine $who -
            [ "$n" -gt 10 ] || { examine $who r2; examine $who r1#s1; }
        done
        demand itself
        reveal itself
        finish_server "$n"
    done
    write_scenarios lab-answers
}

record_mistakes() {
    plant lab
    local target method path body bench=/clients/client-bench/authz/resource-server guard
    admin GET "/clients?clientId=admin-permissions"
    guard=/clients/$(jq --raw-output '.[0].id' <<< "$answer")/authz/resource-server
    local permissions
    permissions=$(jq --raw-output '.[0].id' <<< "$answer")
    : > "$work/scenarios"
    while IFS= read -r own; do
        target=$(jq --raw-output '.[0]' <<< "$own")
        method=$(jq --raw-output '.[1]' <<< "$own")
        path=$(jq --raw-output '.[2]' <<< "$own")
        body=$(jq --compact-output '.[3] // empty' <<< "$own")
        new_token
        send "$method" "$url/admin/realms/lab${!target}$path" "$body"
        # Ids that Keycloak chose become `new`.
        jq --null-input --compact-output --argjson own "$own" --argjson status "$status" --arg answer "$answer" \
            '$own[:3] + [$status, (if $answer == "" then null else ($answer | fromjson? // $answer) end)]' \
            | sed --regexp-extended "s/$permissions/client-permissions/g; s/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/new/g" >> "$work/scenarios"
    done < <(jq --compact-output '.[]' "$out/mistakes.json")
    write_scenarios mistakes-answers
}

# One scenario on each line, so that a difference is easy to read.
write_scenarios() {
    jq --slurp --raw-output '"[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' "$work/scenarios" | sed "s/$management/client-management/g" > "$out/$1.json"
    echo "$1: $(wc -l < "$work/scenarios") scenarios"
    new_token
    send DELETE "$url/admin/realms/$realm"
    tokens=()
}

parts=("$@")
[ $# -gt 0 ] || parts=(wards matrix lab mistakes)
for part in "${parts[@]}"; do "record_$part"; done
