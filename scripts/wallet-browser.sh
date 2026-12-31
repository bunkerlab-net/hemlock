#!/usr/bin/env bash
# Run after building hemlock.main and assay.main into target/.
set -euo pipefail
cd "$(dirname "$0")/.."
declare run url port reply
# shellcheck source=/dev/null
. scripts/console-browser.sh
base=http://127.0.0.1:$port
callback=$url/assay/
jq -n --arg callback "$callback" '
    {realm:"assay",enabled:true,sslRequired:"none",internationalizationEnabled:true,supportedLocales:["ar","en"],defaultLocale:"en",
     components:{"org.keycloak.keys.KeyProvider":[{name:"wallet",providerId:"ecdsa-generated",config:{ecdsaEllipticCurveKey:["P-256"],ecGenerateCertificate:["true"]}}]},
     clients:[{clientId:"browser",publicClient:true,standardFlowEnabled:true,redirectUris:[$callback]}],
     identityProviders:[{alias:"plain",providerId:"oid4vp",enabled:true,config:{principalAttribute:"sub",dcqlQuery:"{}",
       trustedIssuerJwks:({keys:[{kty:"EC",crv:"P-256",kid:"college",alg:"ES256",use:"sig",x:"f83OJ3D2xF1Bg8vub9tLe1gHMzV76e8Tus9uPHvRVEU",y:"x_FEzRu9m36HLN_tue659LNpXW6pCyStikYjKIWI5a0"}]}|tojson)}}],
     users:[{username:"ada",enabled:true,firstName:"Ada",lastName:"Lovelace",email:"ada@example.org",emailVerified:true,
       federatedIdentities:[{identityProvider:"plain",userId:"ada-1",userName:"ada"}]}]}' > "$run/import/assay-realm.json"
HEMLOCK_FEATURES=oid4vc-vp launch assay
attach
call Page.navigate "{\"url\":\"$url/assay/protocol/openid-connect/auth?client_id=browser&redirect_uri=$callback&response_type=code&scope=openid&state=wallet&kc_idp_hint=plain\"}"
await_text 'Open wallet app'
screen_pair wallet
call Emulation.setDeviceMetricsOverride '{"width":320,"height":480,"deviceScaleFactor":4,"mobile":false}'
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
shot wallet-dark-400
call Page.getLayoutMetrics
[[ $(field cssContentSize.width) -le 320 ]]
call DOM.getDocument
call DOM.querySelector "{\"nodeId\":$(field root.nodeId),\"selector\":\"#oid4vp-qr-block\"}"
call DOM.getAttributes "{\"nodeId\":$(field nodeId)}"
link=$(jq -er '.result.attributes | .[index("data-oid4vp-wallet-url")+1]' <<<"$reply")
target/assay --candidate "$base" --wallet-link "$link"
start=$SECONDS
while (( SECONDS - start < 12 )); do
    call Page.getFrameTree
    location=$(field frameTree.frame.url)
    if [[ $location == "$callback"*code=* && $location == *state=wallet* ]]; then
        code=${location#*code=}
        curl -fsS "$url/assay/protocol/openid-connect/token" -d client_id=browser -d grant_type=authorization_code --data-urlencode "redirect_uri=$callback" --data-urlencode "code=${code%%&*}" |
            jq -er '.access_token | select(length > 0)' >/dev/null
        echo 'The wallet signed Ada in and the browser received a redeemable code.'
        exit 0
    fi
done
shot wallet-failure
exit 1
