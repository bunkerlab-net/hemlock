#!/usr/bin/env bash
# Drive the console through its text mirror. The loopback receiver records only event names.
set -euo pipefail
umask 077
if [[ ${1:-} == receive ]]; then
    read -r method path _
    [[ $method == POST && $path == /events ]]
    length=0
    while IFS= read -r header; do
        header=${header%$'\r'}
        [[ -n $header ]] || break
        if [[ ${header,,} == content-length:* ]]; then length=${header#*: }; fi
    done
    [[ $length =~ ^[1-9][0-9]*$ ]]
    IFS= read -rN "$length" token
    payload=${token#*.}
    payload=${payload%%.*}
    while (( ${#payload} % 4 )); do payload+='='; done
    printf '%s' "$payload" | tr '_-' '/+' | base64 -d | jq -er '.events|keys[]' >>"$EVENTS"
    printf 'HTTP/1.1 202 Accepted\r\nContent-Length: 0\r\nConnection: close\r\n\r\n'
    exit
fi
cd "$(dirname "$0")/.."
PORT=${PORT:-28749}
declare run url password page port
# shellcheck disable=SC1091
. scripts/console-browser.sh
# shellcheck disable=SC1091
. scripts/admin-browser-controls.sh
mkdir -p .tmp/shots/signals
page=${url%/realms}/admin/campus/console/
api=${url%/realms}/admin/realms/campus
endpoint=http://127.0.0.1:$((port+2))/events
export EVENTS=$run/arrivals
mkfifo "$EVENTS"
exec 7<>"$EVENTS"
socat "TCP4-LISTEN:$((port+2)),bind=127.0.0.1,reuseaddr,fork" 'EXEC:scripts/admin-signals-browser.sh receive' 7>&- &
listener=$!
trap 'kill "$listener" 2>/dev/null || true; wait "$listener" || true; cleanup' EXIT
PASSWORD="$password" jq -n --arg endpoint "$endpoint" '
    {realm:"campus",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["en","ar"],defaultLocale:"en",
     clients:[{clientId:"library",protocol:"openid-connect",enabled:true,publicClient:false,serviceAccountsEnabled:true,
               attributes:{"ssf.validPushUrls":$endpoint,"ssf.profile":"SSF_1_0","ssf.autoVerifyStream":"false"}}],
     users:([{username:"viewer",clientRoles:{"realm-management":["view-clients"]}},
             {username:"clerk",clientRoles:{"realm-management":["query-clients"]}},
             {username:"wilson",clientRoles:{"realm-management":["realm-admin"]}},{username:"ada"}] |
            map({enabled:true,email:(.username+"@example.org"),emailVerified:true,firstName:(.username|ascii_upcase),lastName:"Gardner",
                 credentials:[{type:"password",value:env.PASSWORD,temporary:false}]} + .))}' >"$run/import/campus-realm.json"
HEMLOCK_FEATURES=ssf HEMLOCK_SPI_CONNECTIONS_HTTP_CLIENT__DEFAULT__ALLOWED_PRIVATE_ADDRESSES=127.0.0.1 \
    HEMLOCK_SPI_SSF_TRANSMITTER__DEFAULT__ALLOW_INSECURE_PUSH_TARGETS=true HEMLOCK_SPI_SSF_TRANSMITTER__DEFAULT__OUTBOX_DRAINER_INTERVAL=1s \
    BROWSER_TIMEOUT=420 SERVER_TIMEOUT=480 START_TIMEOUT=120 launch campus
token_for() {
    curl -fsS "$url/campus/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=password -d "username=$1" --data-urlencode "password=$password" | jq -er .access_token
}
manager=$(token_for wilson)
admin() {
    local path=$1
    shift
    curl -fsS -H "Authorization: Bearer $manager" -H 'Content-Type: application/json' "$api$path" "$@"
}
client=$(admin '/clients?clientId=library' | jq -er '.[0].id')
clerk=$(admin '/users?username=clerk' | jq -er '.[0].id')
admin '' -X PUT -d '{"adminPermissionsEnabled":true}'
guard=$(admin '' | jq -er .adminPermissionsClient.id)
rights=/clients/$guard/authz/resource-server
policy=$(admin "$rights/policy/user" -d "{\"name\":\"Clerk\",\"type\":\"user\",\"users\":[\"$clerk\"]}" | jq -er .id)
admin "$rights/permission/scope" -d "$(jq -nc --arg policy "$policy" --arg client "$client" '{name:"Library",type:"scope",resourceType:"Clients",resources:[$client],scopes:["view","manage"],policies:[$policy]}')" >/dev/null
route=clients/$client/ssf
login() {
    attach
    call Network.clearBrowserCookies
    size 1280 2200 1
    sign_in "${page}#/campus/$2" "$1"
    await_text "$3"
}
confirm() {
    await_text '^button[[:space:]]+Confirm'
    press Confirm
}
save() {
    scroll_by 20000
    press Save
    await_text 'Changes saved|successfully updated|successfully saved'
    scroll_by -20000
}
arrived() {
    local event
    while IFS= read -rt 15 event <&7; do
        if [[ $event == *"$1" ]]; then printf 'Received %s\n' "$event"; return; fi
    done
    printf 'Missing receiver event %s\n' "$1" >&2
    return 1
}
readonly_page() {
    if grep -Eq '^button[[:space:]]+(Save|Delete Stream|Verify|Enable stream|Pause stream|Disable stream|Create stream|Emit event|Add subject|Remove subject|Ignore subject|Clear events)' "$run/tree"; then
        shot failure
        exit 1
    fi
}
viewports() {
    shot "signals/$1-wide"
    size 390 844 2
    scroll_by "$2"
    shot "signals/$1-phone"
    size 320 600 4
    scroll_by 20000
    shot "signals/$1-400"
    size 1280 2200 1
    scroll_by -20000
}
login wilson realm-settings/general 'SSF Transmitter'
press 'SSF Transmitter'
save
await_text 'SSF Configuration Metadata'
shot signals/realm
open "clients/$client/settings" 'Client authentication'
scroll_by 1800
await_text 'SSF Receiver'
press 'SSF Receiver'
save
open "$route/receiver" 'Subject Format'
viewports receiver 730
scroll_by 20000
press 'Emit events enabled'
save
admin "/clients/$client" | jq -e '.attributes["ssf.allowEmitEvents"] == "true"' >/dev/null
login clerk "$route/stream" 'Create stream'
limited=$(token_for clerk)
curl -fsS -H "Authorization: Bearer $limited" "$api/clients/$client" | jq -e '.access.manage' >/dev/null
[[ $(curl -sS -o /dev/null -w '%{response_code}' -H "Authorization: Bearer $limited" "$api/clients/$guard") == 403 ]]
press 'Edit: Push endpoint URL'
node 'dialog input[type=url]'
replace_text "$endpoint"
node 'dialog button:first-of-type'
key Enter 13
press 'Create stream'
await_text 'Pause stream'
viewports stream 450
press Verify
await_text 'Verification event dispatched'
arrived verification
open "$route/subjects" 'Add subject'
fill 'Subject value' ada@example.org
press 'Add subject'
await_text 'Events for this subject are delivered'
shot signals/added
press Check
await_text 'Events for this subject are delivered'
open "$route/stream" 'Pause stream'
press 'Pause stream'
await_text 'Enable stream'
open "$route/emit-events" '^button.*Event type'
press 'Event type *: Select an option'
press CaepSessionRevoked
fill 'Subject value' ada@example.org
press 'Emit event'
await_text 'Look up this event'
press 'Look up this event in Event Search'
await_text 'HELD'
shot signals/held
jti=$(awk -F '\t' '/^textbox.*Event jti/ {print $3; exit}' "$run/tree")
[[ -n $jti ]]
login viewer "$route/stream" 'Push endpoint URL'
readonly_page
shot signals/viewer
open "$route/receiver" 'Subject Format'
readonly_page
open "$route/subjects" '^button.*Check'
readonly_page
fill 'Subject value' ada@example.org
press Check
await_text 'Events for this subject are delivered'
open "$route/event-search" '^button.*Lookup'
readonly_page
fill 'Event jti' "$jti"
press Lookup
await_text 'HELD'
readonly_page
login clerk "$route/event-search" 'Clear events'
press 'Clear events'
confirm
await_text '^button.*Lookup'
admin /ssf/clients/library/events/stats | jq -e '(.statuses.HELD.count // 0) == 0 and (.statuses.PENDING.count // 0) == 0' >/dev/null
open "$route/stream" 'Enable stream'
press 'Enable stream'
await_text 'Pause stream'
open "$route/emit-events" '^button.*Event type'
press 'Event type *: Select an option'
press CaepSessionRevoked
fill 'Subject value' ada@example.org
press 'Emit event'
await_text 'Look up this event'
arrived session-revoked
open "$route/subjects" 'Remove subject'
fill 'Subject value' ada@example.org
press 'Remove subject'
await_text 'Subject is not included'
press 'Ignore subject'
await_text 'explicitly excluded'
press 'Remove subject'
await_text 'Subject is not included'
open "$route/stream" 'Delete Stream'
press 'Delete Stream'
confirm
await_text 'Create stream'
attach
size 390 844 2
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Page.navigate "{\"url\":\"${page}?kc_locale=ar#/campus/$route/receiver\"}"
await_text 'SSF'
scroll_by 840
shot signals/rtl-dark
login wilson realm-settings/general 'SSF Transmitter'
press 'SSF Transmitter'
scroll_by 20000
press Save
await_text 'Disable SSF Transmitter'
shot signals/disable
confirm
await_text 'Changes saved|successfully updated|successfully saved'
admin '' | jq -e '.attributes["ssf.transmitterEnabled"] == "false"' >/dev/null
printf 'Shared signals browser walk passed\n'
