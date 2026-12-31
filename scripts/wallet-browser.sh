#!/usr/bin/env bash
# After building hemlock.main and assay.main into target/. With --replicas, use two processes and PostgreSQL 19.
set -euo pipefail
cd "$(dirname "$0")/.."
declare run url port reply server browser_pid
# shellcheck source=/dev/null
. scripts/console-browser.sh
base=http://127.0.0.1:$port
callback=$url/assay/
endpoint=$url/assay/broker/plain/endpoint
login="$url/assay/protocol/openid-connect/auth?client_id=browser&redirect_uri=$callback&response_type=code&scope=openid%20email&state=wallet&kc_idp_hint=plain"
jq -n --arg callback "$callback" '
    {realm:"assay",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["ar","en"],defaultLocale:"en",
     components:{"org.keycloak.keys.KeyProvider":[{name:"wallet",providerId:"ecdsa-generated",config:{ecdsaEllipticCurveKey:["P-256"],ecGenerateCertificate:["true"]}}]},
     clients:[{clientId:"browser",publicClient:true,standardFlowEnabled:true,redirectUris:[$callback]}],
     identityProviders:[{alias:"plain",providerId:"oid4vp",enabled:true,config:{principalAttribute:"sub",dcqlQuery:"{}",
       trustedIssuerJwks:({keys:[{kty:"EC",crv:"P-256",kid:"college",alg:"ES256",use:"sig",x:"f83OJ3D2xF1Bg8vub9tLe1gHMzV76e8Tus9uPHvRVEU",y:"x_FEzRu9m36HLN_tue659LNpXW6pCyStikYjKIWI5a0"}]}|tojson)}}],
     users:[{username:"ada",enabled:true,firstName:"Ada",lastName:"Lovelace",email:"ada@example.org",emailVerified:true,
       federatedIdentities:[{identityProvider:"plain",userId:"ada-1",userName:"ada"}]}]}' > "$run/import/assay-realm.json"

start_replicas() {
    local db peer=$((port+2))
    pg=$(docker run -d --rm -p 127.0.0.1::5432 -e POSTGRES_PASSWORD=marrow --entrypoint timeout docker.io/postgres:19-alpine 300 docker-entrypoint.sh postgres)
    trap 'cleanup; if [[ -n ${peer_pid:-} ]]; then kill "$peer_pid" || true; wait "$peer_pid" || true; fi; docker stop "$pg" >/dev/null' EXIT
    for _ in {1..60}; do
        if docker exec "$pg" pg_isready -q -h 127.0.0.1 -U postgres; then break; fi
        sleep .5
    done
    db="postgres://postgres:marrow@$(docker port "$pg" 5432)/postgres"
    HEMLOCK_FEATURES=oid4vc-vp launch assay "$db"
    HEMLOCK_FEATURES=oid4vc-vp HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_DB_URL="$db" HEMLOCK_HTTP_HOST=127.0.0.1 HEMLOCK_HTTP_PORT=$peer \
        HEMLOCK_HTTP_MANAGEMENT_PORT=$((peer+1)) HEMLOCK_SHUTDOWN_DELAY_MS=0 timeout 180 "$server" start >"$run/peer.log" 2>&1 &
    peer_pid=$!
    curl -fs --retry-connrefused --retry 40 --retry-delay 1 -o /dev/null "http://127.0.0.1:$peer/realms/assay/.well-known/openid-configuration"
}

attribute() {
    call DOM.getDocument
    call DOM.querySelector "{\"nodeId\":$(field root.nodeId),\"selector\":\"$1\"}"
    call DOM.getAttributes "{\"nodeId\":$(field nodeId)}"
    jq -er --arg name "$2" '.result.attributes | .[index($name)+1]' <<<"$reply"
}

begin() {
    call Network.clearBrowserCookies
    call Page.navigate '{"url":"about:blank"}'
    call Page.navigate "{\"url\":\"$login${1:-}\"}"
    await_text '^link.*Open wallet app'
    grep -q '^image.*QR code to sign in with a wallet on another device' "$run/tree"
    link=$(attribute '#oid4vp-qr-block' data-oid4vp-wallet-url)
    local same
    same=$(attribute '#oid4vp-open-wallet' href)
    [[ $same == *request_uri=* && $same != *cross_device* && $link == *cross_device* ]]
}

redeem() {
    local start=$SECONDS location code tokens
    while (( SECONDS - start < 14 )); do
        call Page.getFrameTree
        location=$(field frameTree.frame.url)
        if [[ $location == "$callback"*code=* && $location == *state=wallet* ]]; then
            code=${location#*code=}
            tokens=$(curl -fsS "$url/assay/protocol/openid-connect/token" -d client_id=browser -d grant_type=authorization_code --data-urlencode "redirect_uri=$callback" --data-urlencode "code=${code%%&*}")
            curl -fsS "$url/assay/protocol/openid-connect/userinfo" -H "Authorization: Bearer $(jq -er .access_token <<<"$tokens")" | jq -e --arg expected "$1" '.email == $expected' >/dev/null
            printf 'Redeemed a code for %s\n' "$1"
            return
        fi
    done
    shot wallet-failure
    return 1
}

# Both requests leave a common barrier carrying the identical signed bytes. Only the TCP destination changes.
submit() {
    printf 'r' >&8
    read -r -N 1 _ <&7
    curl -sS --connect-to "127.0.0.1:$port:127.0.0.1:$1" --data-binary "@$run/answer" "$endpoint?flow=cross_device" -o "$run/$1.json" -w '%{http_code}\n' >"$run/$1.status"
}
replicas() {
    local peer=$((port+2)) attempts=0 a b
    mkfifo "$run/start" "$run/ready"
    exec 7<>"$run/start" 8<>"$run/ready"
    for mode in handoff race; do
        begin
        target/assay --candidate "$base" --wallet-link "$link" --wallet-form >"$run/answer"
        submit "$peer" & a=$!
        if [[ $mode == race ]]; then submit "$port" & b=$!; fi
        read -r -N 1 _ <&8
        if [[ $mode == race ]]; then
            read -r -N 1 _ <&8
            printf 'gg' >&7
            wait "$b"
        else
            printf 'g' >&7
        fi
        wait "$a"
        if [[ $mode == race ]]; then
            [[ $(sort "$run/"*.status) == $'200\n400' ]]
            jq -es 'map(select(.error == "invalid_request" and .error_description == "Unknown or expired state")) | length == 1' "$run/"*.json >/dev/null
        else [[ $(<"$run/$peer.status") == 200 ]]; fi
        redeem ada@example.org
        attempts=$((attempts+1))
        [[ $(docker exec "$pg" psql -U postgres -Atc 'SELECT count(*) FROM user_session WHERE NOT offline') == "$attempts" ]]
        printf '%s: one new session\n' "$mode"
    done
}

if [[ ${1:-} == --replicas ]]; then
    start_replicas
    attach
    replicas
    exit 0
fi
HEMLOCK_FEATURES=oid4vc-vp launch assay
attach
begin
screen_pair wallet
[[ $(zbarimg -q --raw .tmp/shots/wallet-phone.png 2>/dev/null) == "$link" ]]
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
tab_to '^link.*Open wallet app'
shot wallet-dark-keyboard
target/assay --candidate "$base" --wallet-link "$link"
redeem ada@example.org
call Emulation.setEmulatedMedia '{"features":[]}'
begin '&ui_locales=ar'
[[ $(attribute html dir) == rtl ]]
shot wallet-rtl
call Network.clearBrowserCookies
await_text 'QR code is no longer valid'
jq -e 'any(.result.nodes[]; .role.value == "status" and any(.properties[]; .name == "live" and .value.value == "polite"))' <<<"$reply" >/dev/null
jq -e 'any(.result.nodes[]; .role.value == "link" and .name.value == "Open wallet app" and .ignored != true) | not' <<<"$reply" >/dev/null
tab_to '^link.*انقر هنا'
shot wallet-expired
call Emulation.setScriptExecutionDisabled '{"value":true}'
begin
tab_to '^link.*Open wallet app'
shot wallet-no-script
next=$(target/assay --candidate "$base" --wallet-link "$(attribute '#oid4vp-open-wallet' href)")
call Page.navigate "{\"url\":\"$next\"}"
redeem ada@example.org
call Emulation.setScriptExecutionDisabled '{"value":false}'
for person in new collision; do
    begin
    target/assay --candidate "$base" --wallet-link "$link" --wallet-person "$person"
    await_text 'First name'
    focus firstName
    call Input.insertText '{"text":"Grace"}'
    focus lastName
    call Input.insertText '{"text":"Hopper"}'
    key Enter 13
    if [[ $person == new ]]; then
        redeem grace@example.org
        # A fresh browser sees the link created by the first broker login, not another profile form.
        begin
        target/assay --candidate "$base" --wallet-link "$link" --wallet-person new
        redeem grace@example.org
    else
        await_text 'Account already exists'
        tab_to '^button.*Add to existing account'
        key Enter 13
        await_text 'Password'
        focus password
        call Input.insertText '{"text":"not-adas-password"}'
        key Enter 13
        await_text 'Invalid username or password'
        echo 'An email collision alone could not sign in as Ada.'
    fi
done

# Chrome stores the native zoom as log base 1.2. Use a clean profile so it applies before navigation.
kill "$browser_pid"
wait "$browser_pid" || true
exec 5>&- 6>&-
rm "$run/in" "$run/out"
mv "$run/chrome" "$run/normal"
mkdir -p "$run/chrome/Default"
jq -n '{partition:{default_zoom_level:{x:7.603568033847861}}}' >"$run/chrome/Default/Preferences"
launch_browser --no-first-run --window-size=1280,3300
attach
begin
call Page.getLayoutMetrics
[[ $(field cssVisualViewport.zoom) == 4 ]]
[[ $(field cssContentSize.width) -le $(field cssLayoutViewport.clientWidth) ]]
shot wallet-400
