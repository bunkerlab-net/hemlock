#!/usr/bin/env bash
# Exercise a local Hemlock binary and read Chromium's accessibility tree over its DevTools pipe.
export LC_ALL=C
chrome=${CHROME:-chromium}
server=${HEMLOCK_BINARY:-target/hemlock}
# shellcheck source=/dev/null
. scripts/clean-settings.sh
port=${PORT:-18937}
url=http://127.0.0.1:$port/realms
mkdir -p .tmp/shots
run=$(mktemp -d "$PWD/.tmp/console-browser.XXXXXXXX")
cleanup() {
    if [[ -n ${browser_pid:-} ]]; then kill "$browser_pid" 2>/dev/null || true; wait "$browser_pid" || true; fi
    if [[ -n ${server_pid:-} ]]; then kill "$server_pid" 2>/dev/null || true; wait "$server_pid" || true; fi
    rm -r "$run"
}
trap cleanup EXIT
password=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
mkdir "$run/import"

launch() {
    HEMLOCK_IMPORT_DIR="$run/import" HEMLOCK_IMPORT_REALM=true \
    HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_DB_URL="${2:-sqlite:$run/realm.db}" HEMLOCK_HTTP_HOST=127.0.0.1 HEMLOCK_HTTP_PORT="$port" \
        HEMLOCK_HTTP_MANAGEMENT_PORT=$((port+1)) HEMLOCK_SHUTDOWN_DELAY_MS=0 timeout "${SERVER_TIMEOUT:-180}" "$server" start >"$run/server.log" 2>&1 &
    server_pid=$!
    if ! curl -fs --retry-connrefused --retry 500 --retry-delay 1 --retry-max-time "${START_TIMEOUT:-40}" -o /dev/null "$url/$1/.well-known/openid-configuration"; then
        tail -n 15 "$run/server.log" >&2
        return 1
    fi

    launch_browser --no-first-run
}

launch_browser() {
    # Chrome reads fd 3 and writes fd 4. Each message ends with a zero byte.
    mkfifo "$run/in" "$run/out"
    exec 5<>"$run/in" 6<>"$run/out"
    timeout "${BROWSER_TIMEOUT:-90}" "$chrome" --headless "$@" --disable-background-networking --no-default-browser-check --disable-renderer-backgrounding \
        --user-data-dir="$run/chrome" --remote-debugging-pipe 3<"$run/in" 4>"$run/out" 5>&- 6>&- >"$run/chrome.log" 2>&1 &
    browser_pid=$!
}
id=0 session='' reply=''
call() {
    local message args=${2:-'{}'}
    id=$((id+1))
    printf '{"id":%s,"method":"%s","params":%s%s}\0' "$id" "$1" "$args" "$session" >&5
    while IFS= read -t 10 -r -d '' message <&6; do
        [[ $message == "{\"id\":$id,"* ]] || continue
        if [[ $message == *'"error":{'* ]]; then
            # Navigation or layout can detach a node between lookup and focus.
            if [[ $message == *'Could not find node'* && ( $1 == DOM.querySelector || $1 == DOM.querySelectorAll || $1 == DOM.focus ) ]]; then return 1; fi
            # While one page replaces the other, there is none to take a picture of.
            if [[ $message == *'Not attached to an active page'* && $1 == Page.captureScreenshot ]]; then return 1; fi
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
picture() {
    local start=$SECONDS
    until call Page.captureScreenshot "$1"; do
        if (( SECONDS - start >= 12 )); then printf 'No page to take a picture of\n' >&2; exit 1; fi
    done
}
shot() {
    local output=.tmp/shots/$1
    picture '{"format":"png"}'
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
sign_in() {
    local start=$SECONDS root
    call Page.navigate "{\"url\":\"$1\"}"
    until focus username; do
        if (( SECONDS - start >= 10 )); then shot failure; exit 1; fi
    done
    call Input.insertText "{\"text\":\"$2\"}"
    # A realm with organizations may ask for the name on its own page.
    call DOM.getDocument
    root=$(field root.nodeId)
    call DOM.querySelector "{\"nodeId\":$root,\"selector\":\"body[data-page-id=login-login-username]\"}"
    if [[ $(field nodeId) != 0 ]]; then
        echo 'Continue to password'
        key Enter 13
    fi
    until focus password; do
        if (( SECONDS - start >= 10 )); then shot failure; echo 'No password field' >&2; exit 1; fi
    done
    call Input.insertText "{\"text\":\"$password\"}"
    entered=$EPOCHREALTIME
    key Enter 13
}
report_ready() {
    awk -v s="$entered" -v e="$EPOCHREALTIME" -v name="$1" 'BEGIN {printf "%s password to ready: %.0f ms\n", name, (e - s) * 1000}'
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

attach() {
    session=
    call Target.createTarget '{"url":"about:blank"}'
    call Target.attachToTarget "{\"targetId\":\"$(field targetId)\",\"flatten\":true}"
    session=",\"sessionId\":\"$(field sessionId)\""
    call Page.bringToFront
}
