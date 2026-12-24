#!/usr/bin/env bash
# Records what Keycloak 26.8.4 puts in new realms, for the tests of `stem`. Run it again when the
# reference version changes, and read the difference. Needs Docker, curl, jq and OpenSSL.
#
# It writes these files to packages/stem/testdata:
#
#   master.json        The master realm after a first start with both kinds of administrator
#   sprout.json        A second realm, made with nothing but its name
#   sprout-more.json   The same realm on a server with more features on
#   sprout-less.json   The same realm on a server with fewer features on
#   grove.json         A realm whose name needs encoding, with one key provider of every kind
#   grove-keys.json    What `GET /admin/realms/{realm}/keys` says about the keys of that realm
#   few.json           Requests that set a few things in a new realm, and what the admin API then shows
#   goldilocks.json    A key with Ed448, what the admin API says about it, and two tokens that it signed
#
# Secrets are masked, except in the grove and in goldilocks.json, because the tests load the keys there.
# They were made for this and protect nothing.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=packages/stem/testdata
name="hemlock-record-$$"
work=$(mktemp -d)

remove_server() {
    docker rm --force "$name" "$name-export" > /dev/null 2>&1 || true
    docker volume rm "$name" > /dev/null 2>&1 || true
}
cleanup() {
    remove_server
    rm -r "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# start_server [OPTION...]. The container's own time limit removes it if this script is killed.
start_server() {
    docker run --detach --name "$name" --memory 1g --publish 127.0.0.1::8080 --volume "$name:/opt/keycloak/data" \
        --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
        --env KC_BOOTSTRAP_ADMIN_CLIENT_ID=gardener-service --env KC_BOOTSTRAP_ADMIN_CLIENT_SECRET=gardener-secret \
        --entrypoint timeout "$image" 900 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false "$@" > /dev/null
    url="http://$(docker port "$name" 8080)"
    local tries=0
    until curl --fail --silent --max-time 2 --output /dev/null "$url/realms/master"; do
        tries=$((tries + 1))
        if [ "$tries" -gt 180 ]; then
            docker logs --tail 30 "$name" >&2
            exit 1
        fi
        sleep 1
    done
}

# export_realms DIRECTORY [OPTION...]. The server has to stop first, because it locks its database.
export_realms() {
    local directory=$1
    shift
    docker stop "$name" > /dev/null
    docker run --name "$name-export" --memory 1g --volume "$name:/opt/keycloak/data" --entrypoint timeout "$image" \
        300 /opt/keycloak/bin/kc.sh export --db=dev-file --dir /opt/keycloak/data/export --users realm_file "$@" > "$work/export.log" 2>&1 ||
        { tail -n 30 "$work/export.log" >&2; exit 1; }
    docker cp "$name-export:/opt/keycloak/data/export" "$directory" > /dev/null
    remove_server
}

token() {
    curl --fail --silent --show-error "$url/realms/master/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token
}

# admin METHOD PATH [JSON]. A token lasts one minute, so each call gets its own.
admin() {
    curl --fail-with-body --silent --show-error --request "$1" "$url/admin/realms$2" \
        --header "Authorization: Bearer $(token)" --header "Content-Type: application/json" ${3:+--data "$3"}
}

grove=Grove%20%C3%84pfel
key() {
    admin POST "/$grove/components" "$(jq --null-input --compact-output --arg name "$1" --arg provider "$2" --argjson config "$3" \
        '{name: $name, providerId: $provider, providerType: "org.keycloak.keys.KeyProvider", config: ($config | map_values([.]))}')"
}

mask() {
    jq '(.components["org.keycloak.keys.KeyProvider"][].config | (.privateKey, .certificate, .secret) | select(. != null)) |= ["(masked)"]
        | (.clients[].secret | select(. != null)) |= "(masked)"
        | (.users[]?.credentials[]? | .secretData, .credentialData) |= "(masked)"' "$1"
}

mkdir -p "$out"
start_server
admin POST "" '{"realm":"sprout","enabled":true}'
admin POST "" '{"realm":"Grove Äpfel","enabled":true}'
key rs384 rsa-generated '{"priority":"200","algorithm":"RS384","keyUse":"SIG"}'
key ps256-passive rsa-generated '{"priority":"50","algorithm":"PS256","active":"false"}'
key rs512-disabled rsa-generated '{"priority":"60","algorithm":"RS512","enabled":"false"}'
key rsa-oaep-256 rsa-enc-generated '{"priority":"10","algorithm":"RSA-OAEP-256"}'
key hs256 hmac-generated '{"priority":"20","algorithm":"HS256","secretSize":"64"}'
key aes-16 aes-generated '{"priority":"101","secretSize":"16"}'
key es256 ecdsa-generated '{"priority":"7","ecdsaEllipticCurveKey":"P-256","ecGenerateCertificate":"true"}'
key es384 ecdsa-generated '{"priority":"7","ecdsaEllipticCurveKey":"P-384"}'
key eddsa eddsa-generated '{"priority":"3","eddsaEllipticCurveKey":"Ed25519"}'
key ecdh-es ecdh-generated '{"priority":"4","ecdhEllipticCurveKey":"P-256","ecdhAlgorithm":"ECDH-ES"}'
key ecdh-es-a192kw ecdh-generated '{"priority":"4","ecdhEllipticCurveKey":"P-384","ecdhAlgorithm":"ECDH-ES+A192KW","ecGenerateCertificate":"true"}'
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -subj "/CN=uploaded" -keyout "$work/rsa.key" -out "$work/rsa.pem" 2> /dev/null
openssl genrsa -out "$work/enc.key" 2048 2> /dev/null
# Without the PEM markers, as the admin console also accepts it, and so that nobody mistakes the
# recorded file for a leaked key.
bare() { grep -v -- ----- "$1" | tr -d '\n'; }
key uploaded rsa "$(jq --null-input --arg key "$(bare "$work/rsa.key")" --rawfile cert "$work/rsa.pem" \
    '{priority: "90", algorithm: "RS256", privateKey: $key, certificate: $cert}')"
key uploaded-enc rsa-enc "$(jq --null-input --arg key "$(bare "$work/enc.key")" '{priority: "5", algorithm: "RSA-OAEP", privateKey: $key}')"

# A client that wants an algorithm without a key makes the realm generate one.
client=$(admin GET "/$grove/clients?clientId=admin-cli" | jq --raw-output '.[0].id')
admin POST "/$grove/users" '{"username":"seed","enabled":true,"email":"seed@example.org","firstName":"See","lastName":"D","credentials":[{"type":"password","value":"seed"}]}'
for algorithm in PS512 ES512; do
    admin PUT "/$grove/clients/$client" "{\"attributes\":{\"access.token.signed.response.alg\":\"$algorithm\"}}"
    curl --fail --silent --show-error --output /dev/null "$url/realms/$grove/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=admin-cli --data username=seed --data password=seed
done
admin PUT "/$grove/clients/$client" '{"attributes":{"access.token.signed.response.alg":""}}'
admin GET "/$grove/keys" | jq . > "$out/grove-keys.json"
export_realms "$work/default"
mask "$work/default/master-realm.json" > "$out/master.json"
mask "$work/default/sprout-realm.json" > "$out/sprout.json"
jq 'del(.users)' "$work/default/Grove Äpfel-realm.json" > "$out/grove.json"

record_with() {
    local file=$1
    shift
    start_server "$@"
    admin POST "" '{"realm":"sprout","enabled":true}'
    export_realms "$work/$file" "$@"
    mask "$work/$file/sprout-realm.json" > "$out/$file.json"
}
record_with sprout-more --features=oid4vc-vci,oid4vc-vci-rest-credential-offer,oid4vc-mdoc,parameterized-scopes,token-exchange-delegation,client-auth-abca,docker,ssf
record_with sprout-less --features-disabled=organization,passkeys,web-authn,recovery-codes,step-up-authentication,step-up-authentication-saml,client-auth-federated,update-email,identity-brokering-api

start_server
while read -r request; do
    admin POST "" "$request"
    admin GET "/$(jq --raw-output .realm <<< "$request")" | jq --argjson request "$request" '{request: $request, realm: .}'
done << 'EOF' | jq --slurp . > "$out/few.json"
{"realm":"few-none"}
{"realm":"few-digits","enabled":true,"otpPolicyDigits":8,"otpPolicyPeriod":60}
{"realm":"few-hotp","otpPolicyType":"hotp","otpPolicyDigits":8}
{"realm":"few-totp","otpPolicyType":"totp","otpPolicyDigits":6,"otpPolicyAlgorithm":"HmacSHA1","otpPolicyPeriod":60,"otpPolicyCodeReusable":true}
{"realm":"few-lifespans","accessCodeLifespanUserAction":100,"ssoSessionIdleTimeout":900,"clientSessionIdleTimeout":5}
{"realm":"few-device","oauth2DeviceCodeLifespan":77,"attributes":{"foo":"bar"}}
{"realm":"few-attributes","oauth2DevicePollingInterval":7,"attributes":{"oauth2DeviceCodeLifespan":"88","clientOfflineSessionMaxLifespan":"6","cibaExpiresIn":"33","parRequestUriLifespan":"44","realmReusableOtpCode":"true"}}
{"realm":"few-webauthn","webAuthnPolicyRpEntityName":"","webAuthnPolicyRpId":"x.org","webAuthnPolicySignatureAlgorithms":[],"webAuthnPolicyAcceptableAaguids":["a"],"webAuthnPolicyPasswordlessRpEntityName":"us","webAuthnPolicyPasswordlessSignatureAlgorithms":["ES512"],"webAuthnPolicyPasswordlessUserVerificationRequirement":"","webAuthnPolicyPasswordlessResidentKey":"preferred"}
{"realm":"few-headers","sslRequired":"NONE","browserSecurityHeaders":{"xFrameOptions":"DENY","mine":"x"}}
{"realm":"few-role","defaultRole":{"name":"mine","description":"d"}}
{"realm":"few-others","internationalizationEnabled":true,"supportedLocales":["de","en"],"defaultLocale":"de","bruteForceProtected":true,"failureFactor":3,"passwordPolicy":"length(8)","eventsListeners":["email"],"enabledEventTypes":["LOGIN"],"defaultSignatureAlgorithm":"ES256","loginTheme":"x","notBefore":5,"displayName":""}
EOF

# A key with Ed448, and a user's tokens that it signed.
admin POST "" '{"realm":"goldilocks","enabled":true}'
grove=goldilocks key ed448 eddsa-generated '{"priority":"200","eddsaEllipticCurveKey":"Ed448"}'
admin POST /goldilocks/clients '{"clientId":"spoon","enabled":true,"publicClient":true,"directAccessGrantsEnabled":true,"attributes":{"access.token.signed.response.alg":"EdDSA","id.token.signed.response.alg":"EdDSA"}}'
admin POST /goldilocks/users '{"username":"bear","enabled":true,"email":"bear@example.org","firstName":"B","lastName":"Ear","credentials":[{"type":"password","value":"porridge"}]}'
curl --fail --silent --show-error "$url/realms/goldilocks/protocol/openid-connect/token" --data grant_type=password --data client_id=spoon \
    --data username=bear --data password=porridge --data scope=openid > "$work/tokens.json"
admin GET /goldilocks/keys > "$work/keys.json"
export_realms "$work/goldilocks"
jq --slurpfile keys "$work/keys.json" --slurpfile tokens "$work/tokens.json" '{
    key: (.components["org.keycloak.keys.KeyProvider"][] | select(.providerId == "eddsa-generated")),
    metadata: ($keys[0].keys[] | select(.algorithm == "EdDSA")),
    accessToken: $tokens[0].access_token,
    idToken: $tokens[0].id_token
}' "$work/goldilocks/goldilocks-realm.json" > "$out/goldilocks.json"
echo "Recorded realms in $out"
