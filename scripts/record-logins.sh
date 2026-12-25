#!/usr/bin/env bash
# `door` prints several arguments, `do` is an argument of `note`, and the programs for jq have dollars.
# shellcheck disable=SC2046,SC1010,SC2016
# Records how people log in to Keycloak 26.8.4 with a browser, for the tests of `heart`.
# Run it again when the reference version changes, and read the difference. Needs Docker, curl, jq 1.7
# and OpenSSL.
#
# It writes one file for each walk to packages/heart/testdata/walks. A walk has the realm in which it
# happened, and the steps that a browser took there, each with what came back: the status, the
# address, the cookies, what the page asks for, and the events. Values that differ each time are `*`,
# an id is `id-` and a name, and an execution is the id of its authenticator. The tests take the same
# steps and compare.
#
#   scripts/record-logins.sh           Records everything
#   scripts/record-logins.sh WALK...   Records only these
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=$PWD/packages/heart/testdata/walks
name="hemlock-record-logins-$$"
work=$(mktemp -d)
host=http://localhost:8080
wanted=" $* "
mkdir -p "$out"

cleanup() {
    docker rm --force --volumes "$name" "$name-mail" > /dev/null 2>&1 || true
    rm -r "${work:?}"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The mail server runs beside Keycloak in one container. Its image only gives the binary.
docker create --name "$name-mail" "docker.io/axllent/mailpit:v1.35.1@sha256:1f1a10999bb1ff72519f4d2693b1e08d878dd90f3beeb6abb5ecf1889f960721" > /dev/null
docker cp --quiet "$name-mail:/mailpit" "$work/mailpit"
docker rm "$name-mail" > /dev/null

# The container's own time limit removes it if this script is killed.
docker create --rm --name "$name" --memory 1200m --publish 127.0.0.1::8080 --publish 127.0.0.1::8025 \
    --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener --env MP_MAX_MESSAGES=50 \
    --entrypoint timeout "$image" 1800 bash -c '/opt/mailpit --smtp 127.0.0.1:1025 --listen 0.0.0.0:8025 --smtp-disable-rdns > /dev/null 2>&1 &
        exec /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false' > /dev/null
docker cp --quiet "$work/mailpit" "$name:/opt/mailpit"
docker start "$name" > /dev/null
port=$(docker port "$name" 8080)
port=${port##*:}
inbox=$(docker port "$name" 8025)
inbox=http://127.0.0.1:${inbox##*:}/api/v1
browse() { curl --silent --show-error --globoff --connect-to "::127.0.0.1:$port" "$@"; }
tries=0
until browse --fail --max-time 2 --output /dev/null "$host/realms/master" 2> /dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -gt 180 ]; then
        docker logs --tail 30 "$name" >&2
        exit 1
    fi
    sleep 1
done

# ---------------------------------------------------------------- the administrator

token_until=0
# admin METHOD PATH [JSON]. It has to succeed. Sets `answer`.
admin() {
    if [ "$(date +%s)" -gt "$token_until" ]; then
        token=$(browse --fail "$host/realms/master/protocol/openid-connect/token" \
            --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
        token_until=$(($(date +%s) + 40))
    fi
    local status
    printf '%s' "${3:-}" > "$work/request.json"
    status=$(browse --request "$1" "$host/admin/realms$2" --output "$work/admin" --write-out '%{http_code}' \
        --header "Authorization: Bearer $token" ${3:+--header "Content-Type: application/json" --data-binary "@$work/request.json"})
    answer=$(< "$work/admin")
    case $status in 2*) ;; *) echo "$walk: $1 $2 gave $status: $answer" >&2; exit 1 ;; esac
}

walk=start
admin POST "" '{"realm":"plain","enabled":true}'
admin POST "/plain/partial-export?exportClients=false&exportGroupsAndRoles=false"
# The flows of a new realm, because a realm that brings flows has to bring all of them.
usual=$(jq '{authenticationFlows, authenticatorConfig, requiredActions: [.requiredActions[] | if .alias == "VERIFY_PROFILE" then .enabled = false else . end]}' <<< "$answer")
admin DELETE /plain

# Turns our short form of a flow into Keycloak's. A step has `flow` if it runs another one.
flows_of='
def parts: . as $own
  | ({alias, description: "", providerId: "basic-flow", topLevel: (.top // false), builtIn: false, authenticationExecutions: [
        .steps | to_entries[] | .key as $at | .value
        | {requirement: (.is // "REQUIRED"), priority: (.at // (($at + 1) * 10)), userSetupAllowed: false}
          + (if .flow then {flowAlias: .flow, authenticatorFlow: true} else {authenticator: .step, authenticatorFlow: false} end)
          + (if .config then {authenticatorConfig: .config.alias} else {} end)]}),
    (.steps[] | select(.steps) | {alias: .flow, steps} | parts);
def settings: (.steps[] | (select(.config) | .config | {alias, config: (del(.alias) | map_values(tostring))}), (select(.steps) | settings));
'

# begin WALK REALM. The realm has the fields of Keycloak, `flows` in the short form, `actions` with changes to
# the required actions by alias, and `profile` with the document of the user profile.
begin() {
    walk=$1
    case $wanted in "  " | *" $walk "*) ;; *) return 1 ;; esac
    realm=$walk
    settings=$(jq '{enabled: true, sslRequired: "none", eventsEnabled: true, eventsListeners: [], accessTokenLifespan: 300} + .' <<< "$2")
    : > "$work/steps"
    rm -f "$work"/jar-* "$work"/tab-* "$work"/letter-*
    jq "$flows_of"' $usual[0] as $usual
        | . as $own | ($own.flows // []) as $flows | ($own.actions // {}) as $actions | del(.flows, .actions, .profile)
        | . + {realm: $realm, requiredActions: [$usual.requiredActions[] | . + ($actions[.alias] // {})],
               authenticationFlows: ($usual.authenticationFlows + [$flows[] | .top = true | parts]),
               authenticatorConfig: ($usual.authenticatorConfig + [$flows[] | settings])}
        | if $own.profile then .components = {"org.keycloak.userprofile.UserProfileProvider": [
            {providerId: "declarative-user-profile", config: {"kc.user.profile.config": [$own.profile | tojson]}}]} else . end
        | .clients |= [.[]? | del(.flow)]' \
        --arg realm "$realm" --slurpfile usual <(printf '%s' "$usual") <<< "$settings" > "$work/realm.json"
    admin POST "" "$(< "$work/realm.json")"
    # A client names its own flow by id, which only exists now.
    admin GET "/$realm/authentication/flows"
    local flows=$answer client
    while read -r client; do
        [ -n "$client" ] || continue
        admin GET "/$realm/clients?clientId=$(jq --raw-output .clientId <<< "$client")"
        admin PUT "/$realm/clients/$(jq --raw-output '.[0].id' <<< "$answer")" \
            "$(jq --argjson flows "$flows" --arg flow "$(jq --raw-output .flow <<< "$client")" '.[0] + {authenticationFlowBindingOverrides: {browser: ($flows[] | select(.alias == $flow) | .id)}}' <<< "$answer")"
    done < <(jq --compact-output '.clients[]? | select(.flow)' <<< "$settings")
    : > "$work/names"
    learn_names
    local alias
    while read -r alias; do
        admin GET "/$realm/authentication/flows/$(jq --null-input --raw-output --arg alias "$alias" '$alias | @uri')/executions"
        jq --raw-output '.[] | select(.providerId) | "s/\(.id)/\(.providerId)/g"' <<< "$answer" >> "$work/names"
        cp "$work/admin" "$work/flow-$alias"
    done < <(jq --raw-output '"browser", "reset credentials", "registration", (.flows[]?.alias)' <<< "$settings")
    admin GET "/$realm/users?max=100"
    local id
    for id in $(jq --raw-output '.[].id' <<< "$answer"); do
        admin GET "/$realm/users/$id/credentials"
        jq --raw-output 'to_entries[] | "s/\(.value.id)/credential-\(.key)/g"' <<< "$answer" >> "$work/names"
    done
    admin DELETE "/$realm/events"
}

finish() {
    jq --slurp --argjson realm "$settings" '{realm: $realm, steps: .}' "$work/steps" |
        jq --compact-output '"{\"realm\":" + (.realm | tojson) + ",\"steps\":[", (.steps | to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]}"' |
        jq --raw-output . > "$out/$walk.json"
    admin DELETE "/$realm"
    echo "$walk: $(wc -l < "$work/steps") steps"
}

# Adds the ids of all users to the names. A registration makes new ones.
learn_names() {
    admin GET "/$realm/users?max=100"
    jq --raw-output '.[] | "s/\(.id)/id-\(.username | gsub("[^a-z0-9]"; "-"))/g"' <<< "$answer" >> "$work/names"
}

# ---------------------------------------------------------------- what came back

read_page='
def entities: gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&quot;"; "\"") | gsub("&#39;"; "\u0027") | gsub("&nbsp;"; " ") | gsub("&amp;"; "&");
def attribute($name): ([scan("[ \"]" + $name + "=\"([^\"]*)\"")] | .[0][0]? | select(. != null) | entities) // null;
def plain: gsub("<[^>]*>"; "") | entities | gsub("\\s+"; " ") | gsub("^ | $"; "");
def hidden: ["session_code", "tab_id", "code", "session_state", "id_token", "access_token", "auth_session_id", "response", "kc_state_checker",
    "totpSecret", "generatedRecoveryAuthnCodes", "generatedAt"];
def client_data: try (gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson | tojson) catch "?";
# What a link in a mail is signed for. The time is in minutes. Keycloak writes the first login twice.
def claims: try (split(".")[1] | gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson
    | . + {life: ((.exp - .iat + 30) / 60 | floor)} | del(.exp, .iat, .jti, .nonce, .compoundOriginalAuthenticationSessionId) | if .asid then .asid = "*" else . end | if .oasid then .oasid = "*" else . end
    | to_entries | sort_by(.key) | from_entries | tojson) catch "?";
def pairs: [split("&")[] | select(. != "") | . as $pair | (index("=") // length) as $at | [($pair[:$at] | gsub("\\+"; " ") | @urid), ($pair[$at + 1:] // "" | gsub("\\+"; " ") | @urid)]
    | .[0] as $name | if (hidden | index($name)) then [$name, "*"] elif $name == "client_data" then [$name, (.[1] | client_data)] elif $name == "key" then [$name, (.[1] | claims)] else . end];
def address: . as $all | (index("#") // length) as $hash | .[:$hash] as $start | ($start | index("?") // length) as $ask
    | {to: ($start[:$ask] | ltrimstr("http://localhost:8080"))}
      + (if $ask < ($start | length) then {query: ($start[$ask + 1:] | pairs)} else {} end)
      + (if $hash < ($all | length) then {fragment: ($all[$hash + 1:] | pairs)} else {} end);
def page: gsub("\\s+"; " ") | (index("<body") // 0) as $body | .[$body:] as $all | {
    id: ($all | attribute("data-page-id")),
    heading: ([$all | scan("<h1[^>]*>(.*?)</h1>")] | .[0][0]? // "" | plain),
    texts: [$all | scan("<(span|p)[^>]*class=\"[^\"]*(kc-feedback-text|instruction)[^\"]*\"[^>]*>(.*?)</(span|p)>") | .[2] | plain | select(. != "")],
    problems: [$all | scan("id=\"(input-error-(?!container)[^\"]*)\"") | .[0]],
    attempted: ([$all | scan("<input[^>]*kc-attempted-username[^>]*>")] | .[0]? // "" | attribute("value")),
    forms: [$all | scan("<form[^>]*>") | {id: attribute("id")} + ((attribute("action") // "") | address)],
    fields: [$all | scan("<input[^>]*>") | select(attribute("name")) | attribute("name") as $name | attribute("value") as $value | (attribute("type") // "text") as $type
        | {name: $name, type: $type} + (if $type == "checkbox" then {checked: test("checked")} elif $type == "radio" then {value: $value, checked: test("checked")}
            elif (hidden | index($name)) then {value: "*"} else {value: ($value // "")} end)],
    # Fields that are no inputs, and what they are called.
    areas: [$all | scan("<(textarea|select)([^>]*)>(.*?)</(textarea|select)>") | {tag: .[0], name: (.[1] | attribute("name")), value: (if .[0] == "textarea" then (.[2] | entities)
        else ([.[2] | scan("<option([^>]*)>") | .[0] | select(test("selected")) | attribute("value")] | join(",")) end)}],
    disabled: [$all | scan("<(input|textarea|select)([^>]*)>") | .[1] | select(test(" disabled")) | attribute("name") | select(.)],
    labels: [$all | scan("<label([^>]*)>(.*?)</label>") | (.[0] | attribute("for")) as $for | select($for) | "\($for): \(.[1] | plain)"],
    buttons: [$all | scan("<(button|input)([^>]*)>") | .[1] | select(test("type=\"submit\"")) | "\(attribute("id") // "") \(attribute("name") // "") \(attribute("value") // "")"],
    choices: [$all | scan("<button[^>]*name=\"authenticationExecution\"[^>]*>") | attribute("value")],
    links: [$all | scan("<a [^>]*>") | attribute("href") | select(. and (startswith("javascript") | not)) | address]
} | with_entries(select(.value != null and .value != [] and .value != ""));
'

cookies_of='
[split("\r\n")[] | select(ascii_downcase | startswith("set-cookie: ")) | .[12:] | split(";") | (.[0] | index("=")) as $at | {
    name: .[0][:$at],
    value: (.[0][$at + 1:] | if . == "" then "" elif startswith("\"username:") or startswith("username:") then . elif length < 12 then . else "*" end),
    flags: (.[1:] | map(select(startswith("Version") | not)) | join(";") | gsub("/realms/[^/;]*/"; "/realms/R/"))
}] | sort_by(.name)'

# note DO TAB ARGUMENTS. Writes the step with what is in `$work/head` and `$work/body`.
note() {
    local status location
    status=$(sed -n '1s/^HTTP[^ ]* \([0-9]*\).*/\1/p' "$work/head")
    location=$(sed -n 's/^[Ll]ocation: //p' "$work/head" | tr -d '\r')
    admin GET "/$realm/events?max=100"
    local events=$answer
    admin DELETE "/$realm/events"
    [[ $events != *REGISTER* ]] || learn_names
    jq --null-input --compact-output "$read_page"'
        {do: $do, tab: $tab} + (if $with == [] then {} else {with: $with} end) + {
            status: $status,
            type: ($head | [scan("(?i)content-type: ([^\r]*)")] | .[0][0]? // ""),
            cache: ($head | [scan("(?i)cache-control: ([^\r]*)")] | .[0][0]? // ""),
            location: (if $location == "" then null else ($location | address) end),
            cookies: ($head | '"$cookies_of"'),
            page: (if ($body | contains("<html")) then ($body | page) else null end),
            body: (if ($body | contains("<html")) or $body == "" then null else $body end),
            events: ($events | map({type, error, client: .clientId, user: .userId, session: (if .sessionId then "*" else null end),
                details: (.details // {} | with_entries(if .key == "code_id" or .key == "token_id" then .value = "*" else . end))} | with_entries(select(.value != null and .value != {}))) | sort_by(.type, .error))
        } | with_entries(select(.value != null and .value != "" and .value != []))' \
        --arg do "$1" --arg tab "$2" --argjson with "$3" --argjson status "$status" --arg location "$location" \
        --rawfile head "$work/head" --rawfile body "$work/body" --argjson events "$events" | sed --file "$work/names" >> "$work/steps"
}

# fetch TAB CURL-ARGUMENTS. A browser is the first letter of a tab. The status is 0 if the page has no
# such address.
fetch() {
    local tab=$1
    shift
    : > "$work/body"
    if [ -z "$1" ]; then
        printf 'HTTP/1.1 0\r\n' > "$work/head"
        return
    fi
    local address=$1
    if [ "${address:0:1}" = / ]; then
        shift
        set -- "$host$address" "$@"
    fi
    browse --cookie "$work/jar-${tab:0:1}" --cookie-jar "$work/jar-${tab:0:1}" --header 'Accept: text/html' --header 'Accept-Language: en' \
        --dump-header "$work/head" --output "$work/body" "$@"
    # What the tab shows now, unless one can only go back from there.
    if grep -q '<form\|id="loginRestartLink"\|login-actions/\(action-token\|required-action\)' "$work/body"; then
        [ ! -e "$work/tab-$tab" ] || cp "$work/tab-$tab" "$work/tab-$tab-before"
        cp "$work/body" "$work/tab-$tab"
    fi
    sed -n 's/^[Ll]ocation: //p' "$work/head" | tr -d '\r' > "$work/tab-$tab-next"
}

# The address of the main form, or of the form with this id.
action_of() { (tr '\n' ' ' < "$1" | grep -o "<form ${2:+[^>]*id=\"$2\"}[^>]*>" || true) | sed -n -e '1s/.*action="//' -e '1s/".*//' -e '1s/&amp;/\&/g' -e 1p; }

pairs() { local pair; for pair in "$@"; do jq --null-input --compact-output --arg pair "$pair" '$pair | index("=") as $at | [.[:$at], .[$at + 1:]]'; done | jq --slurp --compact-output .; }

# code COUNTER [SECRET]. The one-time code of every device in these walks, or of a new one, by RFC 4226.
code() {
    local mac at secret
    secret=$(printf '%s' "${2:-12345678901234567890}" | od -An -tx1 | tr -d ' \n')
    # The format is the counter as eight bytes, such as \x00\x01.
    mac=$(printf %b "$(printf '%016x' "$1" | sed 's/../\\x&/g')" | openssl dgst -sha1 -mac HMAC -macopt "hexkey:$secret" | sed 's/.*= //')
    at=$((16#${mac: -1} * 2))
    printf '%06d' "$(((16#${mac:at:8} & 0x7fffffff) % 1000000))"
}

# field_of TAB NAME. The value of a hidden field of the page.
field_of() { { tr '\n' ' ' < "$work/tab-$1" | grep -o "<input[^>]*name=\"$2\"[^>]*>" || true; } | sed -n '1s/.*value="\([^"]*\)".*/\1/p' | sed -e 's/&amp;/\&/g'; }

# Fills `fields` with curl arguments. `@code` is a one-time code, `@own` that of the device which the page of `tab`
# sets up, `@=name` the hidden field with this name, and `@credential-1` the second credential.
fields_of() {
    local pair value
    fields=()
    for pair in "$@"; do
        value=${pair#*=}
        case $value in
            @code*) while [ "$((30 - $(date +%s) % 30))" -lt 8 ]; do sleep 1; done; value=$(code $(($(date +%s) / 30 + ${value#@code}))) ;;
            @own) while [ "$((30 - $(date +%s) % 30))" -lt 8 ]; do sleep 1; done; value=$(code $(($(date +%s) / 30)) "$(field_of "$tab" totpSecret)") ;;
            @=*) value=$(field_of "$tab" "${value#@=}") ;;
            *@credential-*) value=${value%%@*}$(sed -n "s/^s.\(.*\).${value#*@}.g\$/\1/p" "$work/names" | sed -n 1p) ;;
        esac
        fields+=(--data-urlencode "${pair%%=*}=$value")
    done
}

# ---------------------------------------------------------------- what a browser does

# go TAB NAME=VALUE...   Opens the authorization endpoint.
go() { local tab=$1; shift; fields_of "$@"; fetch "$tab" --get "$host/realms/$realm/protocol/openid-connect/auth" "${fields[@]}"; note go "$tab" "$(pairs "$@")"; }
# send TAB NAME=VALUE... The same as a form.
send() { local tab=$1; shift; fields_of "$@"; fetch "$tab" "$host/realms/$realm/protocol/openid-connect/auth" "${fields[@]}"; note send "$tab" "$(pairs "$@")"; }
# basic TAB NAME PASSWORD NAME=VALUE... Opens it with a password in a header.
basic() { local tab=$1 user=$2; shift 2; fields_of "$@"; fetch "$tab" --user "$user" --get "$host/realms/$realm/protocol/openid-connect/auth" "${fields[@]}"; note basic "$tab" "$(pairs "user=$user" "$@")"; }
# fill TAB NAME=VALUE... Sends the main form.
fill() { local tab=$1; shift; fields_of "$@"; [ $# -gt 0 ] || fields=(--data ''); action_of "$work/tab-$tab" > "$work/tab-$tab-sent"; printf '%s\n' "${fields[@]}" > "$work/tab-$tab-fields"
    fetch "$tab" "$(< "$work/tab-$tab-sent")" "${fields[@]}"; note fill "$tab" "$(pairs "$@")"; }
# vote TAB NAME=VALUE... Sends the form with the code that is in one of its fields.
vote() { local tab=$1 code; shift; code=$(grep -o 'name="session_code"[^>]*' "$work/tab-$tab" | sed -e 's/.*value="//' -e 's/".*//'); fields_of "session_code=$code" "$@"
    fetch "$tab" "$(action_of "$work/tab-$tab")" "${fields[@]}"; note vote "$tab" "$(pairs "$@")"; }
# again TAB              Sends the last form once more.
again() { local sent; mapfile -t sent < "$work/tab-$1-fields"; fetch "$1" "$(< "$work/tab-$1-sent")" "${sent[@]}"; note again "$1" '[]'; }
# old TAB NAME=VALUE...  Goes back one page and sends the form there.
old() { local tab=$1; shift; fields_of "$@"; fetch "$tab" "$(action_of "$work/tab-$tab-before")" "${fields[@]}"; note old "$tab" "$(pairs "$@")"; }
# other TAB              Asks for another way to log in.
other() { fetch "$1" "$(action_of "$work/tab-$1" kc-select-try-another-way-form)" --data tryAnotherWay=on; note other "$1" '[]'; }
# pick TAB AUTHENTICATOR Chooses one of those on the page. Several flows can have the same authenticator.
pick() { local id; id=$(sed -n "s/^s.\(.*\).$2.g\$/\1/p" "$work/names" | while read -r own; do ! grep -q "$own" "$work/tab-$1" || echo "$own"; done | sed -n 1p)
    fetch "$1" "$(action_of "$work/tab-$1")" --data "authenticationExecution=${id:-$2}"; note pick "$1" "$(pairs "authenticationExecution=$2")"; }
# follow TAB             Goes where the last answer pointed.
follow() { fetch "$1" "$(< "$work/tab-$1-next")"; note follow "$1" '[]'; }
# reload TAB             Loads the page again, which Keycloak's pages do without the code of the form.
reload() { local own; own=$(action_of "$work/tab-$1"); [ -n "$own" ] || own=$(first_link "$1" session_code)
    fetch "$1" "$(printf '%s\n' "$own" | sed -e 's/session_code=[^&]*&//')"; note reload "$1" '[]'; }
# link TAB ID            Follows a link of the page, or presses a button that is one.
link() { fetch "$1" "$(tr '\n' ' ' < "$work/tab-$1" | grep -oE "<(a|button) [^>]*id=\"$2\"[^>]*>" | sed -E -e "s/.*(href=\"|location.href=')//" -e "s/[\"'].*//" -e 's/&amp;/\&/g')"; note link "$1" "$(pairs "id=$2")"; }
# tap TAB PART           Follows the first link of the page whose address has this part.
tap() { fetch "$1" "$(first_link "$1" "$2")"; note tap "$1" "$(pairs "part=$2")"; }
first_link() { tr '\n' ' ' < "$work/tab-$1" | { grep -oE 'href="[^"]*"' || true; } | sed -e 's/^href="//' -e 's/"$//' -e 's/&amp;/\&/g' | { grep -F "$2" || true; } | sed -n 1p; }
# letter NAME            Reads the newest mail, keeps its link under this name, and empties the inbox.
letter() {
    local id link
    sleep 0.3
    id=$(curl --silent --fail "$inbox/messages?limit=1" | jq --raw-output '.messages[0].ID // ""')
    : > "$work/letter-$1"
    if [ -z "$id" ]; then did --arg name "$1" '{do: "letter", name: $name}'; return; fi
    curl --silent --fail "$inbox/message/$id" > "$work/letter"
    curl --silent --fail --request DELETE "$inbox/messages" > /dev/null
    link=$(jq --raw-output .Text "$work/letter" | tr '\r\n' '  ' | { grep -oE 'https?://localhost:8080/realms/[^ >]*' || true; } | sed -n 1p)
    printf '%s' "$link" > "$work/letter-$1"
    jq --compact-output "$read_page"'{do: "letter", name: $name, to: [.To[].Address], subject: .Subject, link: (if $link == "" then null else ($link | address) end)}' \
        --arg name "$1" --arg link "$link" "$work/letter" | sed --file "$work/names" >> "$work/steps"
}
# open TAB NAME          Opens the link of a mail.
open() { fetch "$1" "$(< "$work/letter-$2")"; note open "$1" "$(pairs "letter=$2")"; }
# glance TAB NAME        Looks at the link without opening it, as some mail programs do.
glance() { fetch "$1" "$(< "$work/letter-$2")" --head; : > "$work/body"; note glance "$1" "$(pairs "letter=$2")"; }
# get TAB PATH NAME=VALUE... Opens an address of the realm. `@` stands for the value in the last form.
get() {
    local tab=$1 path=$2 pair value query=()
    shift 2
    for pair in "$@"; do
        value=${pair#*=}
        [ "$value" != @ ] || value=$(action_of "$work/tab-$tab" | tr '?&' '\n' | sed -n "s/^${pair%%=*}=//p")
        query+=("${pair%%=*}=$value")
    done
    fetch "$tab" "$host/realms/$realm/$path?$(IFS='&'; echo "${query[*]}")"
    note get "$tab" "$(pairs "path=$path" "$@")"
}
# order USER PATH QUERY BODY. An administrator has a mail with a link sent.
order() {
    admin GET "/$realm/users?exact=true&username=$1"
    local status id
    id=$(jq --raw-output '.[0].id' <<< "$answer")
    admin DELETE "/$realm/events"
    printf '%s' "$4" > "$work/request.json"
    status=$(browse --request PUT "$host/admin/realms/$realm/users/$id/$2?$3" --output "$work/admin" --write-out '%{http_code}' \
        --header "Authorization: Bearer $token" --header "Content-Type: application/json" ${4:+--data-binary "@$work/request.json"})
    did --arg user "$1" --arg path "$2" --arg query "$3" --arg actions "$4" --argjson status "$status" --arg said "$(jq --raw-output '.errorMessage // ""' "$work/admin" 2> /dev/null)" \
        '{do: "order", user: $user, path: $path, query: $query, actions: $actions, status: $status, said: $said}'
}

did() { jq --null-input --compact-output "$@" >> "$work/steps"; }
# lose BROWSER COOKIE, spoil BROWSER COOKIE
lose() { sed -i "/\t$2\t/d" "$work/jar-$1"; did --arg tab "$1" --arg name "$2" '{do: "lose", tab: $tab, name: $name}'; }
spoil() { sed -i "s/\(\t$2\t\"\{0,1\}.\{8\}\)./\1_/" "$work/jar-$1"; did --arg tab "$1" --arg name "$2" '{do: "spoil", tab: $tab, name: $name}'; }
nap() { sleep "$1"; did --argjson seconds "$1" '{do: "nap", seconds: $seconds}'; }
# change user NAME JSON, change realm "" JSON, change client NAME JSON
change() {
    case $1 in
        realm) admin PUT "/$realm" "$3" ;;
        user) admin GET "/$realm/users?exact=true&username=$2"; admin PUT "/$realm/users/$(jq --raw-output '.[0].id' <<< "$answer")" "$(jq --argjson set "$3" '.[0] + $set' <<< "$answer")" ;;
        client) admin GET "/$realm/clients?clientId=$2"; admin PUT "/$realm/clients/$(jq --raw-output '.[0].id' <<< "$answer")" "$(jq --argjson set "$3" '.[0] + $set' <<< "$answer")" ;;
        action) admin GET "/$realm/authentication/required-actions/$2"; admin PUT "/$realm/authentication/required-actions/$2" "$(jq --argjson set "$3" '. + $set' <<< "$answer")" ;;
    esac
    admin DELETE "/$realm/events"
    did --arg kind "$1" --arg name "$2" --argjson set "$3" '{do: "change", kind: $kind, name: $name, set: $set}'
}
# state NAME. What the server knows about a user.
state() {
    admin GET "/$realm/users?exact=true&username=$1"
    local id sessions
    id=$(jq --raw-output '.[0].id' <<< "$answer")
    if [ "$id" = null ]; then did --arg name "$1" '{do: "state", name: $name}'; return; fi
    local user=$answer
    admin GET "/$realm/users/$id/sessions"
    sessions=$answer
    admin GET "/$realm/attack-detection/brute-force/users/$id"
    did --arg name "$1" --argjson user "$user" --argjson sessions "$sessions" --argjson lock "$answer" '{do: "state", name: $name, enabled: $user[0].enabled,
        reason: ($user[0].attributes.disabledReason[0]? // null), actions: $user[0].requiredActions,
        sessions: ($sessions | map({username, rememberMe, clients: (.clients | [.[]] | sort)}) | sort_by(.clients)),
        failures: $lock.numFailures, lockouts: $lock.numTemporaryLockouts, secondary: $lock.numSecondaryAuthFailures, locked: $lock.disabled}
        | with_entries(select(.value != null and .value != []))'
}
# look NAME. What is stored about a user.
look() {
    admin GET "/$realm/users?exact=true&username=$1"
    local user id=
    user=$(jq '.[0]' <<< "$answer")
    answer='[]'
    if [ "$user" != null ]; then
        id=$(jq --raw-output .id <<< "$user")
        admin GET "/$realm/users/$id/credentials"
    fi
    did --arg name "$1" --argjson user "$user" --argjson credentials "$answer" '{do: "look", name: $name, user: (if $user then
        ($user | {username, email, emailVerified, firstName, lastName, enabled, attributes, requiredActions}
            | if .attributes.terms_and_conditions then .attributes.terms_and_conditions = ["*"] else . end | with_entries(select(.value != null))) else null end),
        credentials: [$credentials[] | "\(.type) \(.userLabel // "")"]}'
}

# ---------------------------------------------------------------- the walks

app='{"clientId":"app","publicClient":true,"redirectUris":["http://app.example/*"],"baseUrl":"http://app.example/home"}'
shop='{"clientId":"shop","publicClient":true,"redirectUris":["http://shop.example/*"]}'
person() { jq --null-input --compact-output --arg name "$1" --argjson more "${2:-{\}}" '{username: $name, email: "\($name)@example.org", firstName: "A", lastName: "B", enabled: true, credentials: [{type: "password", value: "pw"}]} + $more'; }
device='{"type":"otp","secretData":"{\"value\":\"12345678901234567890\"}","credentialData":"{\"subType\":\"totp\",\"digits\":6,\"counter\":0,\"period\":30,\"algorithm\":\"HmacSHA1\"}"}'
paper=$(for own in AAAABBBBCCCC DDDDEEEEFFFF GGGGHHHHIIII; do printf '%s' "$own" | openssl dgst -sha512 -binary | base64 --wrap 0; echo; done |
    jq --raw-input . | jq --slurp --compact-output '{type: "recovery-authn-codes", userLabel: "Recovery codes",
        secretData: ({codes: (to_entries | map({number: (.key + 1), encodedHashedValue: .value}))} | tojson), credentialData: ({algorithm: "RS512", totalCodes: 3, remainingCodes: 3} | tojson)}')
password='{"type":"password","value":"pw"}'
with() { local list; list=$(printf '%s\n' "$@" | jq --slurp --compact-output .); echo "{\"credentials\":$list}"; }
want=(client_id=app redirect_uri=http://app.example/cb response_type=code scope=openid state=s1)
buy=(client_id=shop redirect_uri=http://shop.example/cb response_type=code scope=openid state=s2)
realm_of() { local clients=$1 users=$2 more=${3:-{\}}; jq --null-input --compact-output --argjson clients "$clients" --argjson users "$users" --argjson more "$more" '{clients: $clients, users: $users} + $more'; }

if begin password "$(realm_of "[$app,$shop]" "[$(person ann),$(person bo '{"enabled":false}'),$(person cy '{"credentials":[]}'),$(person dee '{"requiredActions":["UPDATE_PASSWORD"]}')]")"; then
    go a1 "${want[@]}"
    fill a1 username=nobody password=x
    fill a1 username=ann password=x
    fill a1 username=ann password=
    fill a1 username= password=pw
    fill a1 username=ann
    fill a1 username=cy password=pw
    fill a1 username=bo password=x
    fill a1 username=bo password=pw
    fill a1 "username=$(printf 'x%.0s' {1..300})" password=pw
    fill a1 username=ann password=pw rememberMe=on
    state ann
    # A second client, without a page.
    go a2 "${buy[@]}"
    state ann
    go a2 "${buy[@]}" prompt=none
    go a2 "${buy[@]}" prompt=login
    fill a2 password=x
    fill a2 password=
    fill a2 username=bo password=pw
    state ann
    go a3 "${want[@]}" max_age=1000
    nap 2
    go a3 "${want[@]}" max_age=1
    fill a3 password=pw
    go b1 "${want[@]}" prompt=none
    go b1 "${want[@]}" prompt=none response_mode=form_post
    go b1 "${want[@]}" login_hint=ann
    fill b1 "username= ANN@Example.org " password=pw
    go c1 "${want[@]}"
    fill c1 cancel=
    go c1 "${want[@]}"
    fill c1 username=dee password=pw
    go d1 "${want[@]}" kc_idp_hint=none ui_locales=de
    send d2 "${want[@]}"
    fill d2 username=ann password=pw
    finish
fi

if begin remember "$(realm_of "[$app]" "[$(person ann)]" '{"rememberMe":true,"registrationAllowed":true,"resetPasswordAllowed":true,"loginWithEmailAllowed":false,"ssoSessionMaxLifespanRememberMe":90000,"ssoSessionIdleTimeoutRememberMe":80000,"internationalizationEnabled":true,"supportedLocales":["en","de"],"defaultLocale":"en"}')"; then
    go a1 "${want[@]}"
    fill a1 username=ann@example.org password=pw
    fill a1 username=ann password=x rememberMe=on
    fill a1 username=ann password=x
    fill a1 username=ann password=pw rememberMe=on
    state ann
    go a2 "${want[@]}" prompt=login
    fill a2 password=pw
    lose a KEYCLOAK_IDENTITY
    lose a KEYCLOAK_SESSION
    go a3 "${want[@]}"
    fill a3 username=ann password=pw
    go b1 "${want[@]}" ui_locales=de
    get b1 login-actions/authenticate client_id=@ tab_id=@ client_data=@ execution=@ kc_locale=de
    reload b1
    finish
fi

if begin address "$(realm_of "[$app,
        {\"clientId\":\"wide\",\"publicClient\":true,\"redirectUris\":[\"http://app.example/*\"],\"implicitFlowEnabled\":true},
        {\"clientId\":\"narrow\",\"publicClient\":true,\"redirectUris\":[\"http://app.example/only\"],\"attributes\":{\"pkce.code.challenge.method\":\"S256\"}},
        {\"clientId\":\"off\",\"publicClient\":true,\"enabled\":false,\"redirectUris\":[\"http://app.example/*\"]},
        {\"clientId\":\"bearer\",\"bearerOnly\":true},
        {\"clientId\":\"implicit\",\"publicClient\":true,\"standardFlowEnabled\":false,\"redirectUris\":[\"http://app.example/*\"]},
        {\"clientId\":\"saml\",\"protocol\":\"saml\",\"redirectUris\":[\"http://app.example/*\"]}]" "[$(person ann)]")"; then
    go a1
    go a1 client_id=app client_id=app
    go a1 client_id=gone
    go a1 client_id=off
    go a1 client_id=bearer
    go a1 client_id=saml
    go a1 client_id=app
    go a1 client_id=app redirect_uri=http://evil.example/cb response_type=code
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 scope=openid
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=nonsense
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=code response_mode=nonsense
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=token
    go a1 client_id=implicit redirect_uri=http://app.example/cb state=s1 response_type=code
    go a1 client_id=wide redirect_uri=http://app.example/cb state=s1 response_type=token response_mode=query
    go a1 client_id=wide redirect_uri=http://app.example/cb state=s1 response_type=id_token scope=openid
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=code scope=nonsense
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=code max_age=soon
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 state=s2 response_type=code
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=code prompt=create
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=code request=x request_uri=y
    go a1 client_id=app redirect_uri=http://app.example/cb state=s1 response_type=code request_uri=http://app.example/request
    go a1 client_id=narrow response_type=code
    go a1 client_id=narrow response_type=code code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM code_challenge_method=S256
    fill a1 username=ann password=pw
    go b1 client_id=wide redirect_uri=http://app.example/cb state=s1 response_type=code\ token nonce=n1 scope=openid
    fill b1 username=ann password=pw
    go b2 client_id=wide redirect_uri=http://app.example/cb state=s1 response_type=code response_mode=form_post
    go b2 client_id=wide redirect_uri=http://app.example/cb state=s1 response_type=none
    go b2 client_id=app redirect_uri=http://app.example/cb response_type=code "state=$(printf 'x%.0s' {1..4001})"
    change realm "" '{"enabled":false}'
    go c1 "${want[@]}"
    change realm "" '{"enabled":true}'
    finish
fi

if begin tabs "$(realm_of "[$app,$shop]" "[$(person ann),$(person bo)]")"; then
    # The same form twice, then an old one.
    go a1 "${want[@]}"
    fill a1 username=ann password=x
    again a1
    follow a1
    old a1 username=ann password=pw
    follow a1
    reload a1
    fill a1 username=ann password=pw
    again a1
    link a1 loginRestartLink || true
    # Two tabs, and one logs in first.
    go b1 "${want[@]}"
    go b2 "${buy[@]}"
    fill b1 username=ann password=pw
    fill b2 username=ann password=pw
    state ann
    go c1 "${want[@]}"
    go c2 "${buy[@]}"
    fill c1 username=ann password=pw
    reload c2
    # Both tabs are gone.
    reload c2
    fill c2 username=ann password=pw
    get c2 login-actions/authenticate client_id=app tab_id=nonsense
    get c2 login-actions/authenticate
    get c2 login-actions/restart client_id= tab_id= client_data=
    finish
fi

if begin lost "$(realm_of "[$app,$shop,{\"clientId\":\"off\",\"publicClient\":true,\"redirectUris\":[\"http://app.example/*\"]}]" "[$(person ann),$(person bo)]")"; then
    go a1 "${want[@]}"
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=@ execution=nonsense
    link a1 loginContinueLink
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=@ execution=nonsense
    link a1 loginRestartLink
    follow a1
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=@ session_code=nonsense execution=@
    follow a1
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=@ session_code=nonsense execution=nonsense
    link a1 loginContinueLink
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=nonsense
    get a1 login-actions/authenticate client_id=shop tab_id=@ client_data=@
    get a1 login-actions/authenticate client_id=gone tab_id=@ client_data=@
    get a1 login-actions/authenticate client_id=@ client_data=@
    follow a1
    lose a AUTH_SESSION_ID
    reload a1
    follow a1
    lose a AUTH_SESSION_ID
    lose a KC_RESTART
    reload a1
    fill a1 username=ann password=pw
    go b1 "${want[@]}"
    spoil b AUTH_SESSION_ID
    fill b1 username=ann password=pw
    follow b1
    spoil b AUTH_SESSION_ID
    spoil b KC_RESTART
    fill b1 username=ann password=pw
    # Logged in, and the login is over.
    go c1 "${want[@]}"
    fill c1 username=ann password=pw
    lose c AUTH_SESSION_ID
    lose c KC_RESTART
    reload c1
    get c1 login-actions/authenticate client_id=@ tab_id=@
    get c1 login-actions/authenticate
    spoil c KEYCLOAK_IDENTITY
    reload c1
    go c1 "${want[@]}"
    # Somebody starts again as somebody else.
    go d1 "${want[@]}"
    fill d1 username=ann password=pw
    go d1 "${want[@]}" prompt=login
    link d1 reset-login
    follow d1
    state ann
    fill d1 username=bo password=pw
    go d1 "${want[@]}" prompt=login
    get d1 login-actions/restart client_id=@ tab_id=@ client_data=@ skip_logout=true
    follow d1
    fill d1 password=pw
    # The user or the client goes away in the middle.
    go e1 client_id=off redirect_uri=http://app.example/cb response_type=code state=s1
    change client off '{"enabled":false}'
    fill e1 username=ann password=pw
    go e1 "${want[@]}"
    fill e1 username=ann password=pw
    change user ann '{"enabled":false}'
    go e1 "${want[@]}"
    get e1 login-actions/detached-info kc_state_checker=nonsense
    get e1 login-actions/nonsense
    change realm "" '{"enabled":false}'
    reload e1
    change realm "" '{"enabled":true}'
    finish
fi

if begin late "$(realm_of "[$app,$shop]" "[$(person ann)]" '{"accessCodeLifespanLogin":4,"accessCodeLifespanUserAction":2,"accessCodeLifespan":2}')"; then
    go a1 "${want[@]}"
    nap 6
    fill a1 username=ann password=pw
    follow a1
    fill a1 username=ann password=pw
    go b1 "${want[@]}"
    nap 6
    reload b1
    follow b1
    lose b KC_RESTART
    nap 6
    reload b1
    # Another tab lives only as long as a code once one has logged in.
    go c1 "${want[@]}"
    go c2 "${buy[@]}"
    fill c1 username=ann password=pw
    nap 4
    fill c2 username=ann password=pw
    finish
fi

if begin devices "$(realm_of "[$app]" "[$(person ann "$(with "$password" "$device")"),$(person bo "$(with "$password" "$(jq -c '.userLabel = "phone"' <<< "$device")" "$(jq -c '.userLabel = "tablet"' <<< "$device")")")]")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    reload a1
    fill a1 otp=000000
    fill a1 otp=
    fill a1
    fill a1 otp=@code0
    go a2 "${want[@]}" prompt=login
    fill a2 password=pw
    # The code is used up.
    fill a2 otp=@code0
    fill a2 otp=@code+1
    go b1 "${want[@]}"
    fill b1 username=bo password=pw
    fill b1 otp=000000 selectedCredentialId=@credential-2
    fill b1 otp=@code0 selectedCredentialId=@credential-2
    go c1 "${want[@]}"
    fill c1 username=ann password=pw
    link c1 reset-login
    follow c1
    finish
fi

factors='{"browserFlow":"choice","flows":[{"alias":"choice","steps":[{"step":"auth-cookie","is":"ALTERNATIVE"},{"flow":"choice forms","is":"ALTERNATIVE","steps":[
    {"step":"auth-username-form"},{"flow":"choice proof","steps":[
        {"step":"auth-password-form","is":"ALTERNATIVE"},{"step":"auth-otp-form","is":"ALTERNATIVE"},{"step":"auth-recovery-authn-code-form","is":"ALTERNATIVE"}]}]}]}]}'
if begin choice "$(realm_of "[$app]" "[$(person ann "$(with "$password" "$device" "$paper")"),$(person bo),$(person cy "$(with "$device" "$password")"),$(person dee '{"credentials":[]}'),$(person eve '{"enabled":false}')]" "$factors")"; then
    go a1 "${want[@]}"
    fill a1 username=nobody
    fill a1 username=
    fill a1 username=eve
    fill a1 username=ann
    other a1
    reload a1
    pick a1 auth-otp-form
    fill a1 otp=000000
    other a1
    pick a1 auth-recovery-authn-code-form
    fill a1 recoveryCodeInput=nonsense
    fill a1 recoveryCodeInput=
    fill a1 recoveryCodeInput=AAAA-BBBB-CCCC
    state ann
    go b1 "${want[@]}"
    fill b1 username=bo
    fill b1 password=x
    fill b1 password=
    pick b1 auth-otp-form
    go b1 "${want[@]}"
    fill b1 username=bo
    fill b1 password=pw
    go b1 "${want[@]}" prompt=login
    fill b1 password=pw
    go c1 "${want[@]}"
    fill c1 username=cy
    fill c1 otp=@code0
    go c1 "${want[@]}"
    fill c1 username=dee
    go d1 "${want[@]}" login_hint=ann
    fill d1 username=ann
    link d1 reset-login
    follow d1
    finish
fi

condition() { echo "{\"flow\":\"when $1\",\"is\":\"CONDITIONAL\",\"steps\":[$2,{\"step\":\"deny-access-authenticator\",\"config\":{\"alias\":\"no $1\",\"denyErrorMessage\":\"no $1\"}}]}"; }
conditions=$(jq --compact-output . <<< "{\"browserFlow\":\"conditions\",\"roles\":{\"realm\":[{\"name\":\"staff\"},{\"name\":\"boss\",\"composite\":true,\"composites\":{\"realm\":[\"staff\"]}}]},
    \"groups\":[{\"name\":\"night\",\"attributes\":{\"shift\":[\"late\"]}}],\"flows\":[{\"alias\":\"conditions\",\"steps\":[
    {\"step\":\"auth-username-password-form\"},
    $(condition role '{"step":"conditional-user-role","config":{"alias":"role","condUserRole":"staff"}}'),
    $(condition attribute '{"step":"conditional-user-attribute","config":{"alias":"attribute","attribute_name":"colour","attribute_expected_value":"red"}}'),
    $(condition pattern '{"step":"conditional-user-attribute","config":{"alias":"pattern","attribute_name":"colour","attribute_expected_value":"gr[ae]y","regex":"true"}}'),
    $(condition group '{"step":"conditional-user-attribute","config":{"alias":"group","attribute_name":"shift","attribute_expected_value":"late","include_group_attributes":"true"}}'),
    $(condition scope '{"step":"conditional-client-scope","config":{"alias":"scope","client_scope":"phone"}}'),
    $(condition credential '{"step":"conditional-credential","config":{"alias":"credential","credentials":"otp","included":"true"}}'),
    {\"flow\":\"second\",\"is\":\"CONDITIONAL\",\"steps\":[{\"step\":\"conditional-user-configured\"},{\"step\":\"auth-otp-form\"}]},
    $(condition second '{"step":"conditional-sub-flow-executed","config":{"alias":"second","flow_to_check":"second","check_result":"executed"}}')
    ]}]}")
if begin conditions "$(realm_of "[$app]" "[$(person ann),$(person bo '{"realmRoles":["boss"]}'),$(person cy '{"attributes":{"colour":["blue","red"]}}'),$(person dee '{"attributes":{"colour":["grey"]}}'),$(person eve '{"groups":["/night"]}'),$(person fay "$(with "$password" "$device")")]" "$conditions")"; then
    for who in ann bo cy dee eve; do
        go "${who:0:1}1" "${want[@]}"
        fill "${who:0:1}1" "username=$who" password=pw
    done
    go f1 "${want[@]}"
    fill f1 username=fay password=pw
    fill f1 otp=@code0
    go g1 "${want[@]/scope=openid/scope=openid phone}"
    fill g1 username=ann password=pw
    finish
fi

levels='{"browserFlow":"levels","attributes":{"acr.loa.map":"{\"silver\":1,\"gold\":2}"},"flows":[{"alias":"levels","steps":[{"step":"auth-cookie","is":"ALTERNATIVE"},{"flow":"levels forms","is":"ALTERNATIVE","steps":[
    {"flow":"level one","is":"CONDITIONAL","steps":[{"step":"conditional-level-of-authentication","config":{"alias":"one","loa-condition-level":"1","loa-max-age":"36000"}},{"step":"auth-username-password-form"}]},
    {"flow":"level two","is":"CONDITIONAL","steps":[{"step":"conditional-level-of-authentication","config":{"alias":"two","loa-condition-level":"2","loa-max-age":"3"}},{"step":"auth-otp-form"}]}]}]}]}'
if begin levels "$(realm_of "[$app,{\"clientId\":\"vault\",\"publicClient\":true,\"redirectUris\":[\"http://app.example/*\"],\"attributes\":{\"default.acr.values\":\"gold\"}},{\"clientId\":\"strict\",\"publicClient\":true,\"redirectUris\":[\"http://app.example/*\"],\"attributes\":{\"minimum.acr.value\":\"gold\"}}]" "[$(person ann "$(with "$password" "$device")"),$(person bo)]" "$levels")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    go a1 "${want[@]}"
    go a1 "${want[@]}" acr_values=gold
    fill a1 otp=@code0
    go a1 "${want[@]}" acr_values=gold
    nap 5
    go a1 client_id=vault redirect_uri=http://app.example/cb response_type=code scope=openid state=s1
    go a1 client_id=vault redirect_uri=http://app.example/cb response_type=code scope=openid state=s1 acr_values=silver
    go b1 "${want[@]}" 'claims={"id_token":{"acr":{"essential":true,"values":["gold"]}}}'
    fill b1 username=ann password=pw
    fill b1 otp=@code+1
    go c1 "${want[@]}" 'claims={"id_token":{"acr":{"essential":true,"values":["nonsense"]}}}'
    go c1 client_id=strict redirect_uri=http://app.example/cb response_type=code scope=openid state=s1 'claims={"id_token":{"acr":{"essential":true,"values":["silver"]}}}'
    go c1 "${want[@]}" 'claims={"id_token":{"acr":{"essential":true,"values":["3"]}}}'
    fill c1 username=ann password=pw
    go d1 "${want[@]}" acr_values=gold
    fill d1 username=bo password=pw
    go e1 "${want[@]}" acr_values=nonsense
    fill e1 username=bo password=pw
    go e1 "${want[@]}" 'claims={"id_token":{"acr":{"essential":true,"values":["gold"]}}}' prompt=none
    finish
fi

gates='{"flows":[
    {"alias":"deny","steps":[{"step":"deny-access-authenticator"}]},
    {"alias":"deny late","steps":[{"step":"auth-username-password-form"},{"step":"deny-access-authenticator","config":{"alias":"why","denyErrorMessage":"Closed <b>today</b>"}}]},
    {"alias":"allow","steps":[{"step":"allow-access-authenticator"}]},
    {"alias":"allow late","steps":[{"step":"auth-username-password-form"},{"step":"allow-access-authenticator"}]},
    {"alias":"one session","steps":[{"step":"auth-username-password-form"},{"step":"user-session-limits","config":{"alias":"one","userRealmLimit":"1","behavior":"Deny new session"}}]},
    {"alias":"one session each","steps":[{"step":"auth-username-password-form"},{"step":"user-session-limits","config":{"alias":"each","userClientLimit":"1","behavior":"Deny new session","errorMessage":"Only one"}}]},
    {"alias":"last session","steps":[{"step":"auth-username-password-form"},{"step":"user-session-limits","config":{"alias":"last","userRealmLimit":"2","behavior":"Terminate oldest session"}}]},
    {"alias":"no settings","steps":[{"step":"auth-username-password-form"},{"step":"user-session-limits"}]},
    {"alias":"header","steps":[{"step":"http-basic-authenticator"}]},
    {"alias":"header first","steps":[{"step":"http-basic-authenticator","is":"ALTERNATIVE"},{"step":"auth-username-password-form","is":"ALTERNATIVE"}]},
    {"alias":"mixed","steps":[{"step":"auth-username-password-form","is":"ALTERNATIVE"},{"step":"auth-username-form","is":"REQUIRED"}]},
    {"alias":"nothing","steps":[]},
    {"alias":"never","steps":[{"flow":"never forms","is":"CONDITIONAL","steps":[{"step":"conditional-client-scope","config":{"alias":"never","client_scope":"gone"}},{"step":"auth-username-password-form"}]}]},
    {"alias":"unset","steps":[{"step":"auth-otp-form"}]},
    {"alias":"second needed","steps":[{"step":"auth-username-password-form"},{"step":"auth-otp-form"}]},
    {"alias":"second offered","steps":[{"step":"auth-username-password-form"},{"flow":"offered","steps":[{"step":"auth-otp-form","is":"ALTERNATIVE"},{"step":"auth-recovery-authn-code-form","is":"ALTERNATIVE"}]}]},
    {"alias":"sometimes skip","steps":[{"step":"auth-username-password-form"},{"step":"auth-conditional-otp-form","config":{"alias":"skip","otpControlAttribute":"otp","skipOtpRole":"trusted","defaultOtpOutcome":"force"}}]},
    {"alias":"sometimes ask","steps":[{"step":"auth-username-password-form"},{"step":"auth-conditional-otp-form","config":{"alias":"ask","otpControlAttribute":"otp","forceOtpForHeaderPattern":"accept-language: .*en.*","defaultOtpOutcome":"skip"}}]}]}'
doors=$(jq --compact-output '[.flows[] | {clientId: (.alias | gsub(" "; "-")), publicClient: true, redirectUris: ["http://app.example/*"], flow: .alias}]' <<< "$gates")
door() { echo "client_id=$1 redirect_uri=http://app.example/cb response_type=code scope=openid state=s1"; }
if begin gates "$(realm_of "$(jq --compact-output --argjson app "$app" '[$app] + .' <<< "$doors")" "[$(person ann),$(person bo "$(with "$password" "$device" | jq -c '. + {attributes: {otp: ["skip"]}}')"),$(person cy "$(with "$password" "$device")"),$(person dee "$(with "$password" "$device" | jq -c '. + {realmRoles: ["trusted"]}')")]" "$(jq --compact-output '. + {roles: {realm: [{name: "trusted"}]}}' <<< "$gates")")"; then
    for one in deny allow nothing never unset mixed; do
        go a1 $(door $one)
        go a1 $(door $one) prompt=none
    done
    at=0
    for one in deny-late allow-late second-needed second-offered no-settings; do
        at=$((at + 1))
        go "b$at" $(door $one)
        fill "b$at" username=ann password=pw
        lose b KEYCLOAK_IDENTITY
    done
    state ann
    go c1 $(door one-session)
    fill c1 username=cy password=pw
    go d1 $(door one-session)
    fill d1 username=cy password=pw
    go d2 $(door one-session-each)
    fill d2 username=cy password=pw
    go e1 $(door one-session-each)
    fill e1 username=cy password=pw
    go f1 $(door last-session)
    fill f1 username=cy password=pw
    state cy
    go g1 $(door header)
    basic g1 ann:x $(door header)
    basic g1 nobody:x $(door header)
    basic g1 ann:pw $(door header)
    basic h1 ann:x $(door header-first)
    go h1 $(door header-first)
    go i1 $(door sometimes-skip)
    fill i1 username=bo password=pw
    go j1 $(door sometimes-skip)
    fill j1 username=cy password=pw
    go k1 $(door sometimes-skip)
    fill k1 username=dee password=pw
    go l1 $(door sometimes-ask)
    fill l1 username=cy password=pw
    go m1 $(door sometimes-ask)
    fill m1 username=ann password=pw
    finish
fi

if begin guard "$(realm_of "[$app]" "[$(person ann),$(person bo "$(with "$password" "$device")"),$(person cy "$(with "$password" "$device")")]" '{"bruteForceProtected":true,"failureFactor":3,"waitIncrementSeconds":4,"maxFailureWaitSeconds":60,"quickLoginCheckMilliSeconds":1,"minimumQuickLoginWaitSeconds":3,"maxDeltaTimeSeconds":43200}')"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=x
    state ann
    fill a1 username=ann password=
    fill a1 username=ann password=x
    fill a1 username=ann password=x
    state ann
    fill a1 username=ann password=pw
    fill a1 username=ann password=x
    state ann
    nap 6
    fill a1 username=ann password=x
    state ann
    nap 6
    fill a1 username=ann password=pw
    state ann
    # A second factor counts too, and a right password alone does not make up for it.
    go b1 "${want[@]}"
    fill b1 username=bo password=pw
    fill b1 otp=000000
    fill b1 otp=000000
    state bo
    fill b1 otp=000000
    fill b1 otp=@code0
    state bo
    nap 6
    fill b1 otp=@code0
    state bo
    change realm "" '{"quickLoginCheckMilliSeconds":5000}'
    go c1 "${want[@]}"
    fill c1 username=ann password=x
    fill c1 username=ann password=x
    state ann
    fill c1 username=ann password=pw
    nap 5
    fill c1 username=ann password=pw
    change realm "" '{"quickLoginCheckMilliSeconds":1,"permanentLockout":true,"maxTemporaryLockouts":1,"bruteForceStrategy":"LINEAR"}'
    go d1 "${want[@]}"
    fill d1 username=ann password=x
    fill d1 username=ann password=x
    fill d1 username=ann password=x
    state ann
    nap 6
    fill d1 username=ann password=x
    state ann
    fill d1 username=ann password=pw
    fill d1 username=ann password=x
    change realm "" '{"permanentLockout":false,"maxTemporaryLockouts":0,"maxSecondaryAuthFailures":1,"failureFactor":30}'
    go e1 "${want[@]}"
    fill e1 username=cy password=pw
    fill e1 otp=000000
    fill e1 otp=000000
    state cy
    fill e1 otp=@code0
    finish
fi

if begin consent "$(realm_of "[$app,{\"clientId\":\"ask\",\"name\":\"The shop\",\"publicClient\":true,\"consentRequired\":true,\"redirectUris\":[\"http://app.example/*\"]}]" "[$(person ann)]")"; then
    go a1 $(door ask)
    fill a1 username=ann password=pw
    follow a1
    reload a1
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=@
    go a2 $(door ask) prompt=none
    go a2 "${want[@]}" kc_action=UPDATE_PASSWORD
    follow a2
    for answer_of in cancel=No accept=Yes; do
        go b1 $(door ask)
        fill b1 username=ann password=pw
        follow b1
        vote b1 "$answer_of"
    done
    state ann
    # The form of a login that is over.
    vote b1 accept=Yes
    go b2 $(door ask)
    go b2 $(door ask) prompt=consent
    follow b2
    vote b2 accept=Yes
    go b2 $(door ask) "scope=openid phone"
    follow b2
    finish
fi

# shellcheck disable=SC1091 # It is checked as a file of its own.
. scripts/walks-rites.sh
