#!/usr/bin/env bash
# Exercise a local Hemlock binary and read Chromium's accessibility tree over its DevTools pipe.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
chrome=${CHROME:-chromium}
server=${HEMLOCK_BINARY:-target/hemlock}
port=${PORT:-18937}
url=http://127.0.0.1:$port/realms
mkdir -p .tmp/shots
run=$(mktemp -d "$PWD/.tmp/account-browser.XXXXXXXX")
cleanup() {
    if [[ -n ${browser_pid:-} ]]; then kill "$browser_pid" 2>/dev/null || true; wait "$browser_pid" || true; fi
    if [[ -n ${server_pid:-} ]]; then kill "$server_pid" 2>/dev/null || true; wait "$server_pid" || true; fi
    rm -r "$run"
}
trap cleanup EXIT
password=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
mkdir "$run/import"
for lang in en ar de; do
    PASSWORD="$password" jq -n --arg lang "$lang" --slurpfile seed packages/stem/testdata/master.json \
        --slurpfile keys packages/heart/testdata/walks/keys.json --slurpfile codes packages/heart/testdata/walks/choice.json '
        ($keys[0].realm.users | map(.credentials[] | select(.userLabel == "Blue" or .userLabel == "Red" or .userLabel == "Phone"))) as $keys |
        ($codes[0].realm.users[0].credentials | map(select(.type != "password"))) as $codes |
        {
        realm:$lang, displayName:"Hemlock", enabled:true, sslRequired:"none", internationalizationEnabled:true,
        authenticatorConfig:($seed[0].authenticatorConfig | map(del(.id))),
        authenticationFlows:($seed[0].authenticationFlows | map(del(.id) |
          if .alias == "forms" then .authenticationExecutions |= map(select(.authenticator == "auth-username-password-form"))
          elif .alias == "Browser - Conditional 2FA" then
            .authenticationExecutions |= (map(if .requirement == "DISABLED" then .requirement = "ALTERNATIVE" else . end)
            + [{authenticator:"webauthn-authenticator-passwordless", requirement:"ALTERNATIVE", priority:60}])
          else . end)),
        identityProviders:[
          {alias:"research",providerId:"oidc",displayName:"Research Hub",enabled:true,config:{}},
          {alias:"work",providerId:"oidc",displayName:"Work",enabled:true,config:{}},
          {alias:"school",providerId:"oidc",displayName:"School",enabled:true,config:{}}
        ],
        groups:[{name:"College", subGroups:[{name:"Mathematics"},{name:"Physics"}]},{name:"Library"}],
        clients:[{clientId:"catalogue", name:"Catalogue", description:"Search the library", enabled:true,
          consentRequired:true, alwaysDisplayInConsole:true, protocol:"openid-connect",publicClient:true}],
        supportedLocales:["en","ar","de"], defaultLocale:$lang, users:[
            {username:"ada", enabled:true, email:"ada@example.org", emailVerified:true,
             firstName:"Ada", lastName:"Lovelace", clientRoles:{account:["manage-account"]},
             groups:["/College/Mathematics","/College/Physics","/Library"],
             clientConsents:[{clientId:"catalogue", grantedClientScopes:["email","profile"]}],
             federatedIdentities:[{identityProvider:"research", userId:"a1", userName:"ada.research"}],
             credentials:([{type:"password", value:env.PASSWORD, temporary:false}] + $keys + $codes)}
        ]
    }' >"$run/import/$lang-realm.json"
done
HEMLOCK_IMPORT_DIR="$run/import" HEMLOCK_IMPORT_REALM=true \
HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_DB_URL="sqlite:$run/realm.db" HEMLOCK_HTTP_HOST=127.0.0.1 HEMLOCK_HTTP_PORT="$port" \
    HEMLOCK_HTTP_MANAGEMENT_PORT=$((port+1)) HEMLOCK_SHUTDOWN_DELAY_MS=0 timeout 120 "$server" start >"$run/server.log" 2>&1 &
server_pid=$!
curl -fs --retry-connrefused --retry 5 --retry-max-time 10 -o /dev/null "$url/en/account/"

# Chrome reads fd 3 and writes fd 4. Each message ends with a zero byte.
mkfifo "$run/in" "$run/out"
exec 5<>"$run/in" 6<>"$run/out"
timeout 90 "$chrome" --headless --disable-background-networking --no-first-run --no-default-browser-check --disable-renderer-backgrounding \
    --user-data-dir="$run/chrome" --remote-debugging-pipe 3<"$run/in" 4>"$run/out" 5>&- 6>&- >"$run/chrome.log" 2>&1 &
browser_pid=$!
id=0 session='' reply=''
call() {
    local message args=${2:-'{}'}
    id=$((id+1))
    printf '{"id":%s,"method":"%s","params":%s%s}\0' "$id" "$1" "$args" "$session" >&5
    while IFS= read -t 10 -r -d '' message <&6; do
        [[ $message == "{\"id\":$id,"* ]] || continue
        if [[ $message == *'"error":{'* ]]; then
            if [[ $1 == DOM.querySelector && $message == *'Could not find node'* ]]; then return 1; fi
            printf '%s was rejected: %s\n' "$1" "$(jq -r '.error.message' <<<"$message")" >&2
            exit 1
        fi
        reply=$message
        return
    done
    printf 'Timed out waiting for %s\n' "$1" >&2
    exit 1
}
field() { jq -er ".result.$1" <<<"$reply"; }
focus() {
    local root node
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"input[name=$1]\"}" || return 1
    node=$(field nodeId)
    [[ $node != 0 ]] || return 1
    call DOM.focus "{\"nodeId\":$node}"
}
key() {
    local params="\"key\":\"$1\",\"code\":\"$1\",\"windowsVirtualKeyCode\":$2"
    if [[ $1 == Enter ]]; then call Input.dispatchKeyEvent "{\"type\":\"keyDown\",\"text\":\"\\r\",$params}"
    else call Input.dispatchKeyEvent "{\"type\":\"rawKeyDown\",$params}"; fi
    call Input.dispatchKeyEvent "{\"type\":\"keyUp\",$params}"
}
tree() {
    call Accessibility.getFullAXTree
    jq -r '
        .result.nodes | INDEX(.nodeId) as $nodes |
        def visit: (if .ignored or .role.value == "InlineTextBox" then empty
                    else [.role.value,.name.value,.value.value,([.properties[]? | select(.name == "focused") | .value.value] | first)] | @tsv end),
                   (.childIds[]? | $nodes[.] | visit);
        .[0] | visit
    ' <<<"$reply"
}
shot() {
    local output=.tmp/shots/$1
    call Page.captureScreenshot '{"format":"png"}'
    field data | base64 -d >"$output.png"
    tree >"$output.txt"
}
await_text() {
    local start=$SECONDS
    until tree >"$run/tree" && grep -Eq "$1" "$run/tree"; do
        if (( SECONDS - start >= 12 )); then
            printf 'Did not find %s\n' "$1" >&2
            shot failure
            return 1
        fi
    done
}
login() {
    local start=$SECONDS
    local page="$url/$1/account/?kc_locale=$1"
    if [[ ${2:-} == account ]]; then
        page="$url/$1/protocol/openid-connect/auth?client_id=account&response_type=code&scope=openid&redirect_uri=$url/$1/account/"
    fi
    call Page.navigate "{\"url\":\"$page\"}"
    until focus username; do (( SECONDS - start < 10 )) || return 1; done
    call Input.insertText '{"text":"ada"}'
    focus password
    call Input.insertText "{\"text\":\"$password\"}"
    local entered=$EPOCHREALTIME
    key Enter 13
    if [[ ${2:-} == offline ]]; then
        local event request
        while IFS= read -r -d '' -t 10 event <&6; do
            [[ $event == *'"method":"Fetch.requestPaused"'* ]] || continue
            request=$(jq -er '.params.requestId' <<<"$event")
            break
        done
        shot loading
        call Fetch.failRequest "{\"requestId\":\"$request\",\"errorReason\":\"InternetDisconnected\"}"
        call Fetch.disable
        await_text '^button.*Try [Aa]gain'
        shot offline
        tab_to '^button.*Try [Aa]gain'
        key Enter 13
        grep -q 'Could not connect' .tmp/shots/offline.txt
    fi
    await_text $'^textbox\t.*\tada@example.org\t'
    if [[ ${2:-} == account ]]; then
        awk -v s="$entered" -v e="$EPOCHREALTIME" 'BEGIN {printf "Password to ready: %.0f ms\n", (e - s) * 1000}'
    fi
}
tab_to() {
    for _ in {1..32}; do
        key Tab 9
        tree >"$run/tree"
        if grep -Eq "$1.*true$" "$run/tree"; then return; fi
    done
    shot failure
    printf 'Keyboard could not reach %s\n' "$1" >&2
    return 1
}
replace_text() {
    call Input.dispatchKeyEvent '{"type":"rawKeyDown","key":"a","code":"KeyA","windowsVirtualKeyCode":65,"modifiers":2}'
    call Input.insertText "{\"text\":\"$1\"}"
}
zoom() {
    local width
    for width in 1280 853 640; do
        call Emulation.setDeviceMetricsOverride "{\"width\":$width,\"height\":800,\"deviceScaleFactor\":$(jq -n "1280/$width"),\"mobile\":false}"
        shot "$1-$width"
    done
}
confirm() {
    tab_to "^button.*$1"
    key Enter 13
    await_text '^button.*Confirm'
    tab_to '^button.*Confirm'
    key Enter 13
    await_text "$2"
}
navigate() {
    tab_to "^button.*$1"
    key Enter 13
    await_text "^heading.*$1.*true$"
    await_text "$2"
}
desktop() {
    call Emulation.setDeviceMetricsOverride '{"width":1280,"height":800,"deviceScaleFactor":1,"mobile":false}'
}
tall() {
    call Emulation.setDeviceMetricsOverride '{"width":1280,"height":1960,"deviceScaleFactor":1,"mobile":false}'
}
screen_pair() {
    tall
    shot "$1-desktop"
    call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
    shot "$1-phone"
    desktop
}

call Target.createTarget '{"url":"about:blank"}'
call Target.attachToTarget "{\"targetId\":\"$(field targetId)\",\"flatten\":true}"
session=",\"sessionId\":\"$(field sessionId)\""
call Page.bringToFront
for agent in 'X11; Linux x86_64) Firefox/148.0' 'iPhone; CPU iPhone OS 18_0) Version/18.0 Mobile Safari/604.1' \
             'Windows NT 10.0) Edg/148.0' 'Android 15) Chrome/150.0 Mobile'; do
    call Emulation.setUserAgentOverride "{\"userAgent\":\"Mozilla/5.0 ($agent\"}"
    login en account
    call Network.clearBrowserCookies
done
call Emulation.setUserAgentOverride '{"userAgent":""}'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
call Emulation.setCPUThrottlingRate '{"rate":4}'
call Fetch.enable "{\"patterns\":[{\"urlPattern\":\"$url/en/account\",\"resourceType\":\"Fetch\"}]}"
login en offline
shot phone
call Emulation.setCPUThrottlingRate '{"rate":1}'
call Emulation.setDeviceMetricsOverride '{"width":1280,"height":800,"deviceScaleFactor":1,"mobile":false}'
shot desktop
tab_to '^textbox.*Email'
shot focus
replace_text invalid
tab_to '^button.*Save'
key Enter 13
await_text '^textbox.*Email.*:'
shot invalid
tab_to '^textbox.*Email'
replace_text ada@example.org
tab_to '^textbox.*First name'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
replace_text 'AugustaAdaKingCountessOfLovelaceAugustaAdaKingCountessOfLove'
await_text '^textbox.*CountessOfLove'
shot long-name
replace_text Augusta
await_text $'^textbox\tFirst name.*\tAugusta\ttrue'
call Emulation.setDeviceMetricsOverride '{"width":1280,"height":800,"deviceScaleFactor":1,"mobile":false}'
tab_to '^button.*Save'
await_text $'^button\tSave\t\ttrue'
key Enter 13
await_text 'Your account has been updated'
shot saved
navigate 'Signing in' 'Update Password'
await_text 'Blue'
await_text 'Red'
await_text 'Phone'
await_text 'Recovery codes'
screen_pair signing
navigate 'Device activity' 'Current session'
grep -Eq '^heading.*Firefox.*Linux' "$run/tree" || { printf 'Device activity lost the Firefox on Linux session\n' >&2; shot failure; exit 1; }
for _ in {1..6}; do
    key PageDown 34
    tree >"$run/tree"
    if grep -q 'Sign out all devices' "$run/tree"; then break; fi
done
await_text 'Sign out all devices'
tab_to '^button.*Sign out all devices'
key Enter 13
await_text '^button.*Confirm'
tab_to '^button.*Cancel'
key Enter 13
await_text 'Current session'
screen_pair devices
tab_to '^button.*Refresh the page'
key Enter 13
await_text 'Current session'
navigate 'Linked accounts' 'ada.research'
screen_pair linked
tab_to '^textbox.*Unlinked login providers'
replace_text School
await_text '^button.*Link account: School'
if grep -q 'Link account: Work' "$run/tree"; then exit 1; fi
tab_to '^button.*Unlink account: Research Hub'
key Enter 13
await_text '^button.*Confirm'
tab_to '^button.*Cancel'
key Enter 13
await_text '^button.*Unlink account: Research Hub'
navigate 'Applications' 'Catalogue'
tab_to '^button.*Application details for Catalogue'
key Enter 13
await_text 'Email address'
screen_pair applications
tall
tab_to '^button.*Remove access: Catalogue'
key Enter 13
await_text '^button.*Confirm'
tab_to '^button.*Cancel'
key Enter 13
await_text 'Catalogue'
desktop
navigate 'Groups' 'College/Mathematics'
screen_pair groups
tab_to '^(button|switch).*Direct membership'
key Enter 13
await_text 'College/Physics'
if grep -Eq $'^StaticText\t/College\t' "$run/tree"; then exit 1; fi
call Page.reload
await_text $'^StaticText\t/College\t'
navigate 'Personal info' 'Augusta'
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Page.reload
await_text $'^textbox\tFirst name.*\tAugusta\t$'
shot dark
zoom dark
desktop
navigate 'Signing in' 'Update Password'
tall
shot signing-dark
navigate 'Device activity' 'Current session'
shot devices-dark
confirm 'Sign out Firefox' 'Signed out Firefox'
if grep -q '^heading.*Firefox' "$run/tree"; then exit 1; fi
navigate 'Linked accounts' 'ada.research'
shot linked-dark
confirm 'Unlink account: Research Hub' 'Successfully unlinked account'
await_text '^button.*Link account: Research Hub'
navigate 'Applications' 'Catalogue'
tab_to '^button.*Application details for Catalogue'
key Enter 13
await_text 'Email address'
shot applications-dark
confirm 'Remove access: Catalogue' 'Successfully removed consent'
confirm 'End application session: Account' 'Ended the application session for Account'
navigate 'Groups' 'College/Physics'
shot groups-dark
desktop
call Emulation.setEmulatedMedia '{"features":[]}'
login ar
await_text $'^heading\tالبيانات الشخصية'
shot arabic
zoom arabic
desktop
navigate 'عملية تسجيل الدخول' 'إعداد طرق تسجيل الدخول'
tall
shot signing-arabic
navigate 'نشاط الأجهزة' 'الجلسة الحالية'
shot devices-arabic
navigate 'الحسابات المرتبطة' 'ada.research'
shot linked-arabic
navigate 'التطبيقات' 'Catalogue'
tab_to '^button.*تفاصيل التطبيق.*Catalogue'
key Enter 13
await_text 'لديه صلاحية وصول إلى'
shot applications-arabic
navigate 'المجموعات' 'College/Physics'
shot groups-arabic
desktop
login de
await_text $'^heading\tPersönliche'
zoom german
