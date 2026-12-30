#!/usr/bin/env bash
# Keyboard and zoom controls shared by the admin console walks.
declare page
node() {
    local root selector=$1 start=$SECONDS n
    while (( SECONDS - start < 8 )); do
        call DOM.getDocument
        root=$(field root.nodeId)
        call DOM.querySelectorAll "$(jq -nc --argjson id "$root" --arg selector "$selector" '{nodeId:$id,selector:$selector}')" || continue
        n=$(field 'nodeIds[-1] // 0')
        if [[ $n != 0 ]] && call DOM.focus "{\"nodeId\":$n}"; then return; fi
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
    local scale=${scale:-1}
    call Input.dispatchMouseEvent "{\"type\":\"mouseWheel\",\"x\":160,\"y\":105,\"deltaX\":0,\"deltaY\":$((scale * $1))}"
    call Page.captureScreenshot '{"format":"jpeg","quality":5}'
}
