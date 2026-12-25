#!/usr/bin/env bash
# Records what the token endpoint of Keycloak 26.8.4 and its neighbours answer, for the tests of
# `vein`. Run it again when the reference version changes, and read the difference. Needs Docker,
# curl, jq 1.7, OpenSSL and socat.
#
# It writes these files to packages/vein/testdata:
#
#   clinic.json          The realm: clients, users and keys
#   counter.json         Client authentication and the token endpoint, UserInfo, introspection and
#                        revocation: one request on each line, with the answer and the events
#   discharge.json       The same for logouts, with what the clients received
#   discovery.json       The discovery documents
#   binding.json         Signed requests (DPoP), tokens that belong to a certificate, request objects and
#                        pushed requests
#   exchange.json        Token exchange, and assertions as a grant
#   device.json          Codes for devices, and the pages where somebody enters them
#   ciba.json            Users who are asked on their phone, with what the server that asks them received
#
# With the name of a file it writes only that file and the realm, for example: record-endpoints.sh binding
#
# Tokens are stored as their header and claims. The keys were made for this and protect nothing.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=packages/vein/testdata
name="hemlock-record-endpoints-$$"
work=$(mktemp -d)
host=http://vein.example
listener=

cleanup() {
    docker rm --force --volumes "$name" > /dev/null 2>&1 || true
    if [ -n "$listener" ]; then kill "$listener" 2> /dev/null || true; fi
    rm "${work:?}"/*
    rmdir "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# A key without its PEM lines.
bare() { grep -v -- ----- | tr -d '\n'; }
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$work/ca" -subj "/C=DE/O=Clinic/CN=Clinic CA" -days 36500 -out "$work/ca.crt" 2> /dev/null
for own in client stranger; do
    openssl req -newkey rsa:2048 -nodes -keyout "$work/$own" -subj "/C=DE/O=Clinic/OU=Ward 1/CN=$own" -out "$work/$own.csr" 2> /dev/null
done
openssl x509 -req -in "$work/client.csr" -CA "$work/ca.crt" -CAkey "$work/ca" -days 36500 -out "$work/client.crt" 2> /dev/null
openssl x509 -req -in "$work/stranger.csr" -signkey "$work/stranger" -days 36500 -out "$work/stranger.crt" 2> /dev/null
modulus=$(openssl rsa -in "$work/client" -noout -modulus 2> /dev/null | sed 's/^Modulus=//' | basenc --base16 --decode | base64 --wrap 0 | tr '+/' '-_' | tr -d '=')
for own in one two; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$work/$own" 2> /dev/null; done

# A client that takes logout requests, and the server that asks a user on their phone. It writes each request
# down and answers as its path says. It also has the request object that `serve` gives it.
port=$((20000 + RANDOM % 5000))
listen=$((port + 5000))
cat << 'HANDLER' > "$work/handler"
read -r _ path _
length=0
while read -r line; do
    line=${line%$'\r'}
    [ -n "$line" ] || break
    case ${line,,} in content-length:*) length=${line#*: } ;; content-type:*) type=${line#*: } ;; authorization:*) bearer=${line#*: Bearer } ;; esac
done
IFS= read -r -N "$length" body || true
printf '%s\t%s\t%s\t%s\n' "$path" "$type" "$body" "${bearer:-}" >> "$(dirname "$0")/received"
case $path in
    */broken) echo "HTTP/1.1 500 Broken" ;;
    */quiet) echo "HTTP/1.1 204 Done" ;;
    /channel) echo "HTTP/1.1 $(< "$(dirname "$0")/mood") Heard" ;;
    *) echo "HTTP/1.1 200 OK" ;;
esac
case $path in
    */object*) printf 'Content-Length: %s\r\nConnection: close\r\n\r\n%s' "$(wc -c < "$(dirname "$0")/object")" "$(< "$(dirname "$0")/object")" ;;
    *) printf 'Content-Length: 0\r\nConnection: close\r\n\r\n' ;;
esac
HANDLER
: > "$work/received"
: > "$work/object"
echo 201 > "$work/mood"
socat "TCP-LISTEN:$listen,bind=127.0.0.1,fork,reuseaddr" "EXEC:bash $work/handler" 2> /dev/null &
listener=$!

chmod 755 "$work"
chmod 644 "$work/ca.crt"
# Keycloak has to reach the client above, and many firewalls drop what comes from a container. So it uses
# the network of this machine, and listens on the loopback address only. The container's own time limit
# removes it if this script is killed.
docker run --detach --rm --name "$name" --memory 1g --network host --add-host app.example:127.0.0.1 \
    --volume "$work/ca.crt:/opt/clinic.crt:ro" --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
    --entrypoint timeout "$image" 1500 /opt/keycloak/bin/kc.sh start --db=dev-file --cache=local --http-enabled=true --http-host=127.0.0.1 --http-port="$port" \
    --hostname="$host" --hostname-backchannel-dynamic=false --proxy-headers=xforwarded --truststore-paths=/opt/clinic.crt --spi-x509cert-lookup--provider=rfc9440 \
    --spi-ciba-auth-channel--ciba-http-auth-channel--http-authentication-channel-uri="http://app.example:$listen/channel" > /dev/null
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

admin_expires=0
# admin METHOD PATH [JSON]. It has to succeed.
admin() {
    if [ "$(date +%s)" -gt "$admin_expires" ]; then
        pass=$(browse --fail "$host/realms/master/protocol/openid-connect/token" \
            --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
        admin_expires=$(($(date +%s) + 40))
    fi
    printf '%s' "${3:-}" > "$work/request.json"
    local status
    status=$(browse --request "$1" "$host/admin/realms$2" --output "$work/admin" --write-out '%{http_code}' \
        --header "Authorization: Bearer $pass" ${3:+--header "Content-Type: application/json" --data-binary "@$work/request.json"})
    case $status in 2*) ;; *) echo "$1 $2 gave $status: $(< "$work/admin")" >&2; docker logs --tail 30 "$name" >&2; exit 1 ;; esac
}

jq --null-input --raw-output \
    --arg refresh "$(openssl rand -base64 64 | tr -d '\n=' | tr '+/' '-_')" --arg own "$(openssl pkcs8 -topk8 -nocrypt -in "$work/client" | bare)" \
    --arg realm "$(openssl genrsa 2048 2> /dev/null | openssl pkcs8 -topk8 -nocrypt | bare)" \
    --arg one "$(openssl pkcs8 -topk8 -nocrypt -in "$work/one" | bare)" --arg two "$(openssl pkcs8 -topk8 -nocrypt -in "$work/two" | bare)" \
    --arg modulus "$modulus" --arg certificate "$(bare < "$work/client.crt")" --arg stranger "$(bare < "$work/stranger.crt")" --arg ca "$(bare < "$work/ca.crt")" '
def client($id; $more): {
    id: $id, clientId: $id, secret: "s", protocol: "openid-connect", enabled: true, publicClient: false, fullScopeAllowed: true,
    standardFlowEnabled: true, implicitFlowEnabled: false, directAccessGrantsEnabled: true, serviceAccountsEnabled: false,
    redirectUris: ["http://app.example/*"], webOrigins: ["http://app.example"], attributes: {}
} * $more;
def jwks($alg): {keys: [{kty: "RSA", kid: "own", use: "sig", n: $modulus, e: "AQAB"} + $alg]} | tojson;
def jwt($id; $more): client($id; {clientAuthenticatorType: "client-jwt", serviceAccountsEnabled: true, attributes: ({"use.jwks.string": "true", "jwks.string": jwks({alg: "RS256"})} + $more)});
# Without the setting for patterns, the subject is a pattern.
def tls($id; $subject; $more): client($id; {clientAuthenticatorType: "client-x509", serviceAccountsEnabled: true, attributes: ({"x509.subjectdn": $subject} + $more)});
def away($id; $more): client($id; {attributes: ({"post.logout.redirect.uris": "http://app.example/bye*"} + $more)});
def trader($id; $more): client($id; {serviceAccountsEnabled: true, attributes: ({"standard.token.exchange.enabled": "true"} + $more)});
def panel($id; $more): client($id; {attributes: ({"oauth2.device.authorization.grant.enabled": "true", "oauth2.device.polling.interval": "1"} + $more)});
# Puts a client into the audience of the tokens.
def audience($client): {name: ("for " + $client), protocol: "openid-connect", protocolMapper: "oidc-audience-mapper", config: {"included.client.audience": $client, "access.token.claim": "true"}};
{
    realm: {realm: "clinic", enabled: true, attributes: {}, eventsEnabled: true, revokeRefreshToken: false, enabledEventTypes: [
        ("LOGIN", "CODE_TO_TOKEN", "CLIENT_LOGIN", "REFRESH_TOKEN", "USER_INFO_REQUEST", "INTROSPECT_TOKEN", "REVOKE_GRANT", "LOGOUT", "REGISTER_NODE", "UNREGISTER_NODE",
            "PUSHED_AUTHORIZATION_REQUEST", "TOKEN_EXCHANGE", "JWT_AUTHORIZATION_GRANT", "OAUTH2_DEVICE_AUTH", "OAUTH2_DEVICE_VERIFY_USER_CODE", "OAUTH2_DEVICE_CODE_TO_TOKEN",
            "AUTHREQID_TO_TOKEN") | ., . + "_ERROR"
    ]},
    keys: [
        {name: "realm key", providerId: "rsa", providerType: "org.keycloak.keys.KeyProvider", config: {priority: ["500"], algorithm: ["RS256"], privateKey: [$realm]}},
        {name: "refresh key", providerId: "hmac-generated", providerType: "org.keycloak.keys.KeyProvider", config: {priority: ["500"], algorithm: ["HS512"], kid: ["refresh"], secret: [$refresh], secretSize: ["64"]}}
    ],
    clientKey: $own, proofKeys: {one: $one, two: $two}, certificates: {client: $certificate, stranger: $stranger, ca: $ca},
    clients: [
        client("nurse"; {serviceAccountsEnabled: true}), client("porter"; {}), client("open"; {publicClient: true, secret: null}), client("off"; {enabled: false}),
        client("bearer"; {bearerOnly: true}), client("saml"; {protocol: "saml"}), client("odd"; {clientId: "odd:id +%", secret: "a:b c+%41é"}),
        client("basic-only"; {attributes: {"client.secret.authentication.allowed.method": "client_secret_basic"}}),
        client("post-only"; {attributes: {"client.secret.authentication.allowed.method": "client_secret_post"}}),
        client("late"; {attributes: {"client.secret.expiration.time": "1"}}),
        client("robot-refresh"; {serviceAccountsEnabled: true, attributes: {"client_credentials.use_refresh_token": "true"}}),
        client("shy"; {consentRequired: true}), client("strict"; {directAccessGrantsEnabled: false, standardFlowEnabled: false}),
        jwt("jwt"; {}), jwt("jwt-ps"; {"token.endpoint.auth.signing.alg": "PS256", "jwks.string": jwks({}), "token.endpoint.auth.signing.max.exp": "300"}),
        jwt("jwt-cert"; {"use.jwks.string": "false", "jwt.credential.certificate": $certificate}), jwt("jwt-none"; {"use.jwks.string": "false"}),
        client("jwt-secret"; {clientAuthenticatorType: "client-secret-jwt", serviceAccountsEnabled: true, secret: "a secret of thirty-two characters or more, which HMAC wants."}),
        tls("tls"; "CN=client,OU=Ward 1,O=Clinic,C=DE"; {"x509.allow.regex.pattern.comparison": "false"}),
        tls("tls-pattern"; ".*CN=cl.*"; {"x509.allow.regex.pattern.comparison": "true"}),
        tls("tls-part"; "CN=cl.*"; {"x509.allow.regex.pattern.comparison": "true"}),
        tls("tls-forward"; "C=DE,O=Clinic,OU=Ward 1,CN=client"; {}), tls("tls-backward"; "CN=client, OU=Ward 1, O=Clinic, C=DE"; {}),
        tls("tls-ca"; "CN=client, OU=Ward 1, O=Clinic, C=DE"; {"x509.allow.regex.pattern.comparison": "false", "x509.casubjectdn": "CN=Clinic CA, O=Clinic, C=DE"}),
        tls("tls-other-ca"; "CN=client, OU=Ward 1, O=Clinic, C=DE"; {"x509.allow.regex.pattern.comparison": "false", "x509.casubjectdn": "CN=Other CA, O=Clinic, C=DE"}),
        client("inspector"; {attributes: {"allow.token.introspection.without.audience.check": "true"}}),
        client("signed"; {attributes: {"user.info.response.signature.alg": "RS256"}}),
        client("sealed"; {attributes: {"user.info.encrypted.response.alg": "RSA-OAEP", "use.jwks.string": "true", "jwks.string": ({keys: [{kty: "RSA", kid: "own", use: "enc", alg: "RSA-OAEP", n: $modulus, e: "AQAB"}]} | tojson)}}),
        client("sealed-badly"; {attributes: {"user.info.encrypted.response.alg": "RSA-OAEP", "use.jwks.string": "true", "jwks.string": "{\"keys\":[]}"}}),
        away("leaver"; {}), away("asks"; {"logout.confirmation.enabled": "true"}),
        away("told"; {"backchannel.logout.url": "http://app.example/told/ok", "backchannel.logout.session.required": "true", "backchannel.logout.revoke.offline.tokens": "true"}),
        away("told-little"; {"backchannel.logout.url": "http://app.example/told/quiet"}),
        away("told-broken"; {"backchannel.logout.url": "http://app.example/told/broken", "backchannel.logout.session.required": "true"}),
        (away("framed"; {"frontchannel.logout.url": "http://app.example/framed?a=b", "frontchannel.logout.session.required": "true"}) * {frontchannelLogout: true, name: "Framed <b>"}),
        (away("framed-little"; {"frontchannel.logout.url": "https://tls.example:8443/framed", "frontchannel.logout.session.required": "false"}) * {frontchannelLogout: true}),
        client("adapter"; {adminUrl: "http://app.example/adapter"}),
        # Tokens that belong to a key or a certificate.
        client("signs"; {serviceAccountsEnabled: true, attributes: {"dpop.bound.access.tokens": "true"}}),
        client("signs-open"; {publicClient: true, secret: null, attributes: {"dpop.bound.access.tokens": "true"}}),
        client("holds"; {serviceAccountsEnabled: true, attributes: {"tls.client.certificate.bound.access.tokens": "true"}}),
        # Request objects and pushed requests.
        client("asks-jar"; {attributes: {"use.jwks.string": "true", "jwks.string": jwks({}), "request.uris": "http://app.example/object/*##http://app.example/object"}}),
        client("asks-rs"; {attributes: {"use.jwks.string": "true", "jwks.string": jwks({}), "request.object.signature.alg": "RS256"}}),
        client("asks-object"; {attributes: {"request.object.required": "request only"}}),
        client("asks-uri"; {attributes: {"request.object.required": "request_uri only"}}),
        client("asks-either"; {attributes: {"request.object.required": "request or request_uri"}}),
        client("pushes"; {attributes: {"require.pushed.authorization.requests": "true"}}),
        # Token exchange. The tokens of `teller` are for all who trade, but not for `trader-lone`.
        client("ward"; {}), client("archive"; {}), client("closed"; {enabled: false}),
        client("teller"; {protocolMappers: ["trader", "trader-late", "trader-renews", "trader-shy", "trader-open", "trader-holds", "trader-signs", "nurse"] | map(audience(.))}),
        client("teller-acts"; {protocolMappers: [audience("trader"), {name: "act", protocol: "openid-connect", protocolMapper: "oidc-hardcoded-claim-mapper",
            config: {"claim.name": "may_act", "claim.value": "{\"sub\":\"x\"}", "jsonType.label": "JSON", "access.token.claim": "true"}}]}),
        trader("trader"; {}), trader("trader-lone"; {}), trader("trader-open"; {}) * {publicClient: true, secret: null, serviceAccountsEnabled: false},
        trader("trader-late"; {"standard.token.exchange.allowTokenExpirationAfterSubjectTokenExpiration": "true", "access.token.lifespan": "3000"}),
        trader("trader-renews"; {"standard.token.exchange.enableRefreshRequestedTokenType": "SAME_SESSION", "access.token.lifespan": "3000"}),
        trader("trader-shy"; {}) * {consentRequired: true},
        trader("trader-holds"; {"standard.token.exchange.enableRefreshRequestedTokenType": "SAME_SESSION", "tls.client.certificate.bound.access.tokens": "true"}),
        trader("trader-signs"; {"dpop.bound.access.tokens": "true"}),
        # Assertions as a grant.
        client("asserts"; {attributes: {"oauth2.jwt.authorization.grant.enabled": "true"}}),
        client("asserts-open"; {publicClient: true, secret: null, attributes: {"oauth2.jwt.authorization.grant.enabled": "true"}}),
        # Devices without a browser.
        panel("panel"; {}), panel("panel-shy"; {}) * {consentRequired: true, name: "Shy panel"}, panel("panel-bearer"; {}) * {bearerOnly: true},
        panel("panel-open"; {"pkce.code.challenge.method": "S256"}) * {publicClient: true, secret: null}, panel("panel-late"; {"oauth2.device.code.lifespan": "1"}),
        # Users who are asked on their phone.
        client("pager"; {attributes: {"oidc.ciba.grant.enabled": "true"}}), client("pager-shy"; {consentRequired: true, attributes: {"oidc.ciba.grant.enabled": "true"}}),
        client("pager-open"; {publicClient: true, secret: null, attributes: {"oidc.ciba.grant.enabled": "true"}}),
        client("pager-ping"; {attributes: {"oidc.ciba.grant.enabled": "true", "ciba.backchannel.token.delivery.mode": "ping", "ciba.backchannel.client.notification.endpoint": "http://app.example/ping/quiet"}}),
        client("pager-broken"; {attributes: {"oidc.ciba.grant.enabled": "true", "ciba.backchannel.token.delivery.mode": "ping", "ciba.backchannel.client.notification.endpoint": "http://app.example/ping/broken"}}),
        client("pager-signs"; {attributes: {"oidc.ciba.grant.enabled": "true", "ciba.backchannel.auth.request.signing.alg": "RS256", "use.jwks.string": "true", "jwks.string": jwks({}), "request.uris": "http://app.example/object"}})
    ],
    roles: [{client: "ward", name: "see"}, {client: "ward", name: "write"}, {client: "archive", name: "read"}],
    users: [
        {id: "u-ann", username: "ann", enabled: true, email: "ann@example.org", emailVerified: true, firstName: "Ann", lastName: "Müller", credentials: [{type: "password", value: "pw"}]},
        {id: "u-tom", username: "tom", enabled: true, email: "tom@example.org", firstName: "Tom", lastName: "Ito", credentials: [{type: "password", value: "pw"}], clientRoles: {ward: ["see"], archive: ["read"]},
            realmRoles: ["offline_access"]},
        {id: "u-bob", username: "bob", enabled: true, email: "bob@example.org", firstName: "Bob", lastName: "Lee", credentials: [{type: "password", value: "pw"}]},
        {id: "u-gone", username: "gone", enabled: false, email: "gone@example.org", firstName: "G", lastName: "One", credentials: [{type: "password", value: "pw"}]},
        {id: "u-busy", username: "busy", enabled: true, email: "busy@example.org", firstName: "B", lastName: "Usy", credentials: [{type: "password", value: "pw"}], requiredActions: ["UPDATE_PASSWORD"]}
    ]
} | del(..|nulls) | "{", ([to_entries[] | (.key | tojson) + ": " + (if .value | type == "array" then "[\n" + (.value | map(tojson) | join(",\n")) + "\n]" else .value | tojson end)] | join(",\n")), "}"' > "$out/clinic.json"

admin POST "" "$(jq --arg port "$listen" '.realm + {clients, users, roles: {client: (.roles | group_by(.client) | map({(.[0].client): map({name})}) | add)}}
    | walk(if type == "string" and test("^http://app\\.example/(told|ping)") then sub("app.example"; "app.example:" + $port) else . end)
    | .clients |= map((if .adminUrl then .adminUrl |= sub("app.example"; "app.example:" + $port) else . end)
        | (if .attributes["request.uris"] then .attributes["request.uris"] |= gsub("app.example"; "app.example:" + $port) else . end))' "$out/clinic.json")"
admin PUT "/clinic/authentication/required-actions/VERIFY_PROFILE" '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
while read -r body; do admin POST "/clinic/components" "$body"; done < <(jq --compact-output '.keys[]' "$out/clinic.json")

: > "$work/steps"
declare -A held
now() { date +%s; }
encode() { base64 --wrap 0 | tr '+/' '-_' | tr -d '='; }

# Signs the assertion that JSON describes. Its times count from now. `key` names a key pair, or is
# the text of a secret.
sign() {
    local alg key head claims
    alg=$(jq --raw-output .alg <<< "$1")
    key=$(jq --raw-output .key <<< "$1")
    head=$(jq --compact-output '{alg, typ: "JWT"} + if .kid then {kid} else {} end' <<< "$1" | tr -d '\n' | encode)
    claims=$(jq --compact-output --argjson now "$(now)" '.claims | with_entries(if .key == "iat" or .key == "exp" or .key == "nbf" then .value += $now else . end)' <<< "$1" | tr -d '\n' | encode)
    case $alg in
        RS256) printf '%s.%s.%s' "$head" "$claims" "$(printf '%s.%s' "$head" "$claims" | openssl dgst -sha256 -sign "$work/$key" | encode)" ;;
        PS256) printf '%s.%s.%s' "$head" "$claims" "$(printf '%s.%s' "$head" "$claims" | openssl dgst -sha256 -sigopt rsa_padding_mode:pss -sigopt rsa_pss_saltlen:32 -sign "$work/$key" | encode)" ;;
        HS256) printf '%s.%s.%s' "$head" "$claims" "$(printf '%s.%s' "$head" "$claims" | openssl dgst -sha256 -mac HMAC -macopt "key:$key" -binary | encode)" ;;
        none) printf '%s.%s.' "$head" "$claims" ;;
    esac
}

# The public half of a key for proofs, as a JWK.
point() {
    openssl pkey -in "$work/$1" -pubout -outform DER | tail --bytes 64 > "$work/point"
    jq --null-input --compact-output --arg x "$(head --bytes 32 "$work/point" | encode)" --arg y "$(tail --bytes 32 "$work/point" | encode)" '{kty: "EC", crv: "P-256", x: $x, y: $y}'
}

# Signs the proof that JSON describes. `header` and `claims` add to the usual ones, and null takes one away.
# `ath` names the token.
prove() {
    local key head claims hash number
    key=$(jq --raw-output '.key // "one"' <<< "$1")
    head=$(jq --compact-output --argjson jwk "$(point "$key")" '{typ: "dpop+jwt", alg: "ES256", jwk: $jwk} * (.header // {}) | with_entries(select(.value != null))' <<< "$1" | tr -d '\n' | encode)
    hash=$(jq --raw-output '.claims.ath // ""' <<< "$1")
    if [ -n "$hash" ]; then hash=$(printf '%s' "${held[$hash]:-gone}" | openssl dgst -sha256 -binary | encode); fi
    claims=$(jq --compact-output --argjson now "$(now)" --arg hash "$hash" '.claims | (if .iat then .iat += $now else . end) | (if .ath then .ath = $hash else . end) | with_entries(select(.value != null))' <<< "$1" | tr -d '\n' | encode)
    printf '%s.%s.' "$head" "$claims"
    printf '%s.%s' "$head" "$claims" | openssl dgst -sha256 -sign "$work/$key" | openssl asn1parse -inform DER | sed -n 's/.*INTEGER *://p' |
        while read -r number; do printf '%64s' "$number" | tr ' ' 0; done | basenc --base16 --decode | encode
}

# `@access:LABEL` stands for a token of an earlier step, `@jwt:JSON` for an assertion, and `@dpop:JSON` for a
# proof. One that has the same `as` in both places is the same token.
value() {
    local text=$1 mark
    case $text in
        @jwt:*)
            mark=$(jq --raw-output '.as // ""' <<< "${text#@jwt:}")
            if [ -z "$mark" ]; then sign "${text#@jwt:}"; else printf '%s' "${held[jwt:$mark]}"; fi
            ;;
        @dpop:*) prove "${text#@dpop:}" ;;
        @cert:*) printf ':%s:' "$(bare < "$work/${text#@cert:}.crt")" ;;
        @*) printf '%s' "${held[${text#@}]:-gone}" ;;
        *) printf '%s' "$text" ;;
    esac
}

# Shows the tokens in an answer as their parts. An encrypted token stays as it is.
decode='def part: gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson;
    def shown: walk(if type == "string" and test("^eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+$") then split(".") | {header: (.[0] | part), claims: (.[1] | part)} else . end);'

# What a page says: its text, the ways out of it, and the frames in it. With `is_whole=1`, also its title, its
# messages, its fields and what somebody agrees to.
is_whole=
page() {
    tr '\n' ' ' < "$work/answer" | jq --raw-input --slurp --arg whole "$is_whole" '
        def unescaped: gsub("&amp;"; "&") | gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&quot;"; "\"") | gsub("&#39;"; "'"'"'") | gsub("&laquo;"; "«");
        def all($pattern): [match($pattern; "g").captures[0].string | unescaped | sub("^\\s+"; "") | sub("\\s+$"; "")];
        {page: (all("class=\"instruction\">([^<]*)")[0] // ""), links: all("<a (?:id=\"continue\" [^>]*)?href=\"(http://app[^\"]*)\""), frames: all("<iframe src=\"([^\"]*)\""),
         confirms: test("name=\"confirmLogout\""), code: (all("id=\"code\"[^>]*value=\"([^\"]*)\"")[0]), problem: (all("id=\"error\">([^<]*)")[0])}
        + (if $whole == "" then {} else {title: (all("<h1[^>]*id=\"kc-page-title\"[^>]*>(?:\\s|<!--.*?-->|<p>)*([^<]*)")[0]), alerts: all("kc-feedback-text\"?>([^<]*)"), fields: all("<input[^>]*name=\"([^\"]*)\""),
            scopes: all("<li>\\s*<span>([^<]*)"), again: all("<a [^>]*href=\"(http://vein[^\"]*/device)\"")} end) | del(..|nulls)'
}

# ask LABEL METHOD PATH [-h HEADER]... [-c BROWSER] [-j JSON] [NAME=VALUE]... below the address of the realm.
# The event list of the realm is empty again afterwards.
serial=0
ask() {
    serial=$((serial + 1))
    local label=$1 method=$2 path=$3 arguments=() shown=() pairs=() jar="" pair kind json=""
    shift 3
    while [ $# -gt 0 ]; do
        case $1 in
            -h) shown+=("$2"); if [[ $2 == *@* ]]; then arguments+=(--header "${2%%@*}$(value "@${2#*@}")"); else arguments+=(--header "$2"); fi; shift 2 ;;
            -c) jar=$2; touch "$work/jar-$jar"; arguments+=(--cookie "$work/jar-$jar" --cookie-jar "$work/jar-$jar"); shift 2 ;;
            -j) json=$2; shown+=("Content-Type: application/json"); arguments+=(--header "Content-Type: application/json" --data-raw "$2"); shift 2 ;;
            *) pairs+=("$1"); arguments+=(--data-urlencode "${1%%=*}=$(value "${1#*=}")"); shift ;;
        esac
    done
    # A query can name a token too.
    local target=$path mark
    while [[ $target == *"{"*"}"* ]]; do
        mark=${target#*\{}
        mark=${mark%%\}*}
        # The address of a form is a whole path. Everything else is one value in a query.
        # The quotes matter: without them, bash puts the mark itself where the value has an ampersand.
        case $mark in
            confirm:* | action:* | onward:*) target=${target/"{$mark}"/"$(value "@$mark")"} ;;
            *) target=${target/"{$mark}"/"$(jq --null-input --raw-output --arg text "$(value "@$mark")" '$text | @uri')"} ;;
        esac
    done
    : > "$work/received"
    : > "$work/answer"
    local at status
    at=$(now)
    status=$(browse --request "$method" "$host/realms/clinic$target" --output "$work/answer" --dump-header "$work/headers" --write-out '%{http_code}' "${arguments[@]}")
    for kind in access id refresh; do
        held[$kind:$label]=$(jq --raw-output --arg kind "${kind}_token" 'if type == "object" then .[$kind] // empty else empty end' "$work/answer" 2> /dev/null || true)
    done
    if grep --quiet --ignore-case '^content-type: text/html' "$work/headers"; then
        page > "$work/shown"
        held[code:$label]=$({ grep -o 'name="session_code" value="[^"]*"' "$work/answer" || true; } | sed 's/.*value="//; s/"$//')
        held[confirm:$label]=$({ grep -o 'action="[^"]*logout-confirm[^"]*"' "$work/answer" || true; } | sed "s/^action=\"//; s/\"\$//; s/&amp;/\\&/g; s|^$host||; s|^/realms/clinic||")
        held[action:$label]=$({ grep -o ' action="[^"]*"' "$work/answer" || true; } | sed "1!d; s/^ action=\"//; s/\"\$//; s/&amp;/\\&/g; s|^$host||; s|^/realms/clinic||")
    else
        { jq . "$work/answer" 2> /dev/null || jq --raw-input --slurp . "$work/answer"; } > "$work/shown"
        held[uri:$label]=$(jq --raw-output 'if type == "object" then .request_uri // empty else empty end' "$work/answer" 2> /dev/null || true)
        for kind in user_code device_code auth_req_id; do held[$kind:$label]=$(jq --raw-output --arg kind "$kind" 'if type == "object" then .[$kind] // empty else empty end' "$work/answer" 2> /dev/null || true); done
    fi
    if grep --quiet --ignore-case '^location: http://app' "$work/headers"; then held[code:$label]=$(tr -d '\r' < "$work/headers" | sed -n 's/^location: .*[?&#]code=\([^&]*\).*/\1/Ip'); fi
    held[onward:$label]=$(tr -d '\r' < "$work/headers" | sed -n "s|^location: $host/realms/clinic||Ip")
    held[bearer:$label]=$(cut -f 4 "$work/received" | sed -n '$p')
    [ -s "$work/shown" ] || echo '""' > "$work/shown"
    tr -d '\r' < "$work/headers" | jq --raw-input --slurp '[splits("\n") | select(test("^(content-type|cache-control|pragma|www-authenticate|location|access-control-[a-z-]+|set-cookie|allow):"; "i"))
        | [(.[:index(":")] | ascii_downcase), .[index(":") + 2:]]] | map(if .[0] == "set-cookie" then .[1] |= (.[:index("=")] + (if test("Max-Age=0") then " goes" else " comes" end)) else . end)' > "$work/kept"
    jq --raw-input --slurp '[splits("\n") | select(. != "") | split("\t") | {path: .[0], type: .[1], body: (.[2] | sub("^logout_token="; ""))} + (if .[3] == "" then {} else {bearer: .[3]} end)]' "$work/received" > "$work/told"
    admin GET "/clinic/events?max=100"
    mv "$work/admin" "$work/events"
    if [ "$(< "$work/events")" != "[]" ]; then admin DELETE /clinic/events; fi
    jq --null-input --compact-output --arg label "$label" --arg method "$method" --arg path "$path" --arg jar "$jar" --arg json "$json" --argjson at "$at" --argjson status "$status" \
        --argjson headers "$(printf '%s\n' "${shown[@]:-}" | jq --raw-input . | jq --slurp --compact-output 'map(select(. != ""))')" \
        --argjson form "$(for pair in "${pairs[@]:-}"; do jq --null-input --compact-output --arg pair "$pair" '$pair | if . == "" then empty else [.[:index("=")], .[index("=") + 1:]] end'; done | jq --slurp --compact-output .)" \
        --slurpfile body "$work/shown" --slurpfile kept "$work/kept" --slurpfile events "$work/events" --slurpfile told "$work/told" "$decode"'
        {do: "ask", label: $label, method: $method, path: $path, headers: $headers, form: $form, json: $json, browser: $jar, at: $at, status: $status, kept: $kept[0], body: ($body[0] | shown),
         events: [$events[0][] | {type, clientId, userId, hasSession: (.sessionId != null), error, details} | del(..|nulls)] | reverse, told: ($told[0] | shown)}
        | with_entries(select(.value != [] and .value != ""))' >> "$work/steps"
}

token=/protocol/openid-connect/token
look=$token/introspect
info=/protocol/openid-connect/userinfo
revoke=/protocol/openid-connect/revoke
leave=/protocol/openid-connect/logout
frame=/protocol/openid-connect/login-status-iframe.html
nodes=/clients-managements
# grant LABEL CLIENT NAME=VALUE... with the secret in the form.
grant() { local label=$1 client=$2; shift 2; ask "$label" POST "$token" "client_id=$client" client_secret=s "$@"; }

# change KIND JSON [CLIENT]
change() {
    case $1 in
        realm) admin PUT /clinic "$2" ;;
        client) admin GET "/clinic/clients/$3"; admin PUT "/clinic/clients/$3" "$(jq --argjson more "$2" '. * $more' "$work/admin")" ;;
        user) admin GET "/clinic/users/$3"; admin PUT "/clinic/users/$3" "$(jq --argjson more "$2" '. * $more' "$work/admin")" ;;
        flow)
            admin POST /clinic/authentication/flows '{"alias":"strict clients","providerId":"client-flow","topLevel":true,"builtIn":false}'
            admin POST "/clinic/authentication/flows/strict%20clients/executions/execution" '{"provider":"client-jwt"}'
            admin GET "/clinic/authentication/flows/strict%20clients/executions"
            admin PUT "/clinic/authentication/flows/strict%20clients/executions" "$(jq '.[0] | .requirement = "REQUIRED"' "$work/admin")"
            admin PUT /clinic '{"clientAuthenticationFlow":"strict clients"}'
            ;;
    esac
    admin DELETE /clinic/events
    jq --null-input --compact-output --arg kind "$1" --argjson set "$2" --arg id "${3:-}" --argjson at "$(now)" '{do: "change", kind: $kind, id: $id, set: $set, at: $at}' >> "$work/steps"
}
pause() { sleep "$1"; jq --null-input --compact-output --argjson seconds "$1" '{do: "pause", seconds: $seconds}' >> "$work/steps"; }
# hold NAME VALUE keeps a value for later steps, which take it as `@NAME`.
hold() { held[$1]=$(value "$2"); jq --null-input --compact-output --arg name "$1" --arg value "$2" --argjson at "$(now)" '{do: "hold", name: $name, value: $value, at: $at}' >> "$work/steps"; }
# serve VALUE is what the client answers at the address of its request object.
serve() { value "$1" > "$work/object"; jq --null-input --compact-output --arg value "$1" --argjson at "$(now)" '{do: "serve", value: $value, at: $at}' >> "$work/steps"; }
# phone STATUS is what the server that asks the users answers from now on.
phone() { echo "$1" > "$work/mood"; jq --null-input --compact-output --argjson status "$1" '{do: "phone", status: $status}' >> "$work/steps"; }

# enter LABEL BROWSER CLIENT USER SCOPE. Logs in with a browser, or uses the login that it has, and
# keeps the code. The next step takes it as `@code:LABEL`.
enter() {
    local label=$1 jar=$work/jar-$2 client=$3 user=$4 scope=$5 target
    touch "$jar"
    status=$(browse "$host/realms/clinic/protocol/openid-connect/auth?client_id=$client&response_type=code&scope=${scope// /%20}&nonce=n&redirect_uri=http://app.example/cb" \
        --cookie "$jar" --cookie-jar "$jar" --output "$work/page" --dump-header "$work/headers" --write-out '%{http_code}')
    if [ "$status" = 200 ]; then
        target=$({ grep -o 'action="[^"]*"' "$work/page" || true; } | sed -n '1{s/^action="//; s/"$//; s/&amp;/\&/g; p}')
        browse "$target" --cookie "$jar" --cookie-jar "$jar" --output "$work/page" --dump-header "$work/headers" --data "username=$user" --data password=pw
    fi
    target=$(tr -d '\r' < "$work/headers" | sed -n 's/^location: //Ip')
    held[code:$label]=$(sed -n 's/.*[?&]code=\([^&]*\).*/\1/p' <<< "$target")
    [ -n "${held[code:$label]}" ] || { echo "no code for $label: $target" >&2; exit 1; }
    admin DELETE /clinic/events
    jq --null-input --compact-output --arg label "$label" --arg browser "$2" --arg client "$client" --arg user "$user" --arg scope "$scope" --argjson at "$(now)" \
        '{do: "enter", label: $label, browser: $browser, client: $client, user: $user, scope: $scope, at: $at}' >> "$work/steps"
}
cb=redirect_uri=http://app.example/cb
exchange() { local label=$1 client=$2; shift 2; grant "$label" "$client" grant_type=authorization_code "code=@code:$label" "$cb" "$@"; }
# finish NAME writes the steps so far as a JSON list, one on each line.
finish() {
    jq --slurp --raw-output '"[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' "$work/steps" | sed "s/app\\.example:$listen/app.example/g" > "$out/$1.json"
    echo "$1.json: $(wc -l < "$work/steps") steps"
    : > "$work/steps"
}

admin DELETE /clinic/events
password=(grant_type=password username=ann password=pw)
service=grant_type=client_credentials
basic() { printf 'Authorization: Basic %s' "$(printf '%s' "$1" | base64 --wrap 0)"; }

part=${1:-all}
if [ "$part" = all ] || [ "$part" = counter ]; then
echo "The request"
ask x OPTIONS "$token" -h "Origin: http://any.example"
ask x GET "$token"
ask x PUT "$token"
ask x POST "$token"
ask x POST "$token" -h "Content-Type: application/json"
ask x POST "$token" -h "Content-Type: nonsense"
ask x POST "$token" client_id=nurse client_secret=s
ask x POST "$token" client_id=nurse client_secret=s grant_type=bogus -h "Origin: http://app.example"
ask x POST "$token" client_id=nurse client_secret=s grant_type=
grant x nurse "$service" "$service"
grant x nurse "$service" own=1 own=2
grant x nurse "$service" -h "Origin: http://app.example"
grant x nurse "$service" -h "Origin: http://evil.example"
grant x nurse "$service" -h "Origin: http://vein.example"
grant x nobody "$service" -h "Origin: http://evil.example"
grant x nurse "$service" -h "Accept: text/html"
grant x nurse "$service" "scope=$(printf 'x%.0s' $(seq 4001))"
grant x nurse "$service" "scope=openid bogus"
grant x nurse "$service" "scope=$(printf 'open\001id')"

echo "Secrets"
ask x POST "$token" "$service"
ask x POST "$token" "$service" client_id=nurse
ask x POST "$token" "$service" client_id=nurse client_secret=
ask x POST "$token" "$service" client_id=nurse client_secret=wrong
ask x POST "$token" "$service" client_id=nobody client_secret=s
ask x POST "$token" "$service" client_id=off client_secret=s
ask x POST "$token" "$service" client_id=off client_secret=wrong
ask x POST "$token" "$service" client_id=bearer client_secret=s
ask x POST "$token" "$service" client_id=saml client_secret=s
ask x POST "$token" "$service" client_id=open
ask x POST "$token" "$service" client_id=open client_secret=s
ask x POST "$token" "$service" client_id=late client_secret=s
ask x POST "$token" "$service" client_id=porter client_secret=s
ask x POST "$token" "$service" client_id=robot-refresh client_secret=s
ask x POST "$token" "$service" client_id=robot-refresh client_secret=s scope=openid
ask x POST "$token" "$service" -h "$(basic nurse:s)"
ask x POST "$token" "$service" -h "$(basic nurse:s | sed 's/Basic/bAsIc/')"
ask x POST "$token" "$service" -h "$(basic nurse:wrong)"
ask x POST "$token" "$service" -h "$(basic nurse)"
ask x POST "$token" "$service" -h "Authorization: Basic ###"
ask x POST "$token" "$service" -h "Authorization: Basic ###" client_id=nurse client_secret=s
ask x POST "$token" "$service" -h "Authorization: Bearer x" client_id=nurse client_secret=s
ask x POST "$token" "$service" -h "Authorization: Bearer x"
ask x POST "$token" "$service" -h "$(basic nurse:s)" client_id=nurse
ask x POST "$token" "$service" -h "$(basic porter:s)" client_id=nurse
ask x POST "$token" "$service" -h "$(basic nurse:s)" client_secret=wrong
ask x POST "$token" "$service" -h "$(basic nurse:wrong)" client_secret=s
ask x POST "$token" "${password[@]}" -h "$(basic 'odd%3Aid+%2B%25:a%3Ab+c%2B%2541%C3%A9')"
ask x POST "$token" "${password[@]}" -h "$(basic 'odd:id +%:a:b c+%41é')"
ask x POST "$token" "${password[@]}" "client_id=odd:id +%" "client_secret=a:b c+%41é"
ask x POST "$token" "${password[@]}" -h "$(basic basic-only:s)"
ask x POST "$token" "${password[@]}" client_id=basic-only client_secret=s
ask x POST "$token" "${password[@]}" -h "$(basic post-only:s)"
ask x POST "$token" "${password[@]}" client_id=post-only client_secret=s

echo "Assertions"
type=client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-bearer
issuer=$host/realms/clinic
# assert CLIENT MORE ALG KEY KID. MORE overrides claims, and null takes one away. Each step has an id
# of its own. It is counted in `ask`, because this runs in a subshell.
assert() {
    jq --null-input --compact-output --arg client "$1" --argjson more "$2" --arg alg "${3:-RS256}" --arg key "${4:-client}" --arg kid "${5-own}" --arg aud "$issuer" --arg serial "$serial" '
        {alg: $alg, key: $key, claims: ({iss: $client, sub: $client, aud: $aud, jti: ("j" + $serial), iat: 0, exp: 50} + $more | del(..|nulls))} + if $kid == "" then {} else {kid: $kid} end'
}
proven() { local text; text=$(assert "$@"); ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$text"; }
proven jwt '{}'
for audience in "$issuer$token" "$issuer$token/introspect" "$issuer/protocol/openid-connect/ext/par/request" "$issuer/protocol/openid-connect/ext/ciba/auth" "$issuer/" http://other.example; do proven jwt "$(jq --null-input --arg aud "$audience" '{$aud}')"; done
proven jwt "$(jq --null-input --arg aud "$issuer" '{aud: [$aud]}')"
proven jwt "$(jq --null-input --arg aud "$issuer" '{aud: [$aud, "x"]}')"
proven jwt '{"aud":null}'
proven jwt '{"exp":null}'
proven jwt '{"exp":-1}'
proven jwt '{"exp":-20}'
proven jwt '{"exp":3600}'
proven jwt '{"exp":3600,"iat":null}'
proven jwt '{"iat":null}'
proven jwt '{"iat":10}'
proven jwt '{"iat":30}'
proven jwt '{"iat":-55}'
proven jwt '{"iat":-70}'
proven jwt '{"nbf":10}'
proven jwt '{"nbf":30}'
proven jwt '{"jti":null}'
proven jwt '{"iss":"other"}'
proven jwt '{"iss":null}'
proven jwt '{"sub":null}'
proven jwt '{"sub":null,"iss":null}'
proven nobody '{}'
proven nurse '{}'
proven jwt '{}' RS256 stranger
proven jwt '{}' RS256 client other
proven jwt '{}' RS256 client ""
proven jwt '{}' PS256
proven jwt '{}' HS256 s
proven jwt '{}' none
proven jwt-ps '{}' PS256
proven jwt-ps '{}' RS256
proven jwt-ps '{"iat":-200}' PS256
proven jwt-cert '{}' RS256 client ""
proven jwt-cert '{}' RS256 client other
proven jwt-cert '{}' RS256 stranger ""
proven jwt-none '{}'
secret="a secret of thirty-two characters or more, which HMAC wants."
proven jwt-secret '{}' HS256 "$secret" ""
proven jwt-secret '{}' HS256 "$secret"
proven jwt-secret '{}' HS256 "another secret of thirty-two characters or more, also wrong." ""
proven jwt-secret '{}' RS256
used=$(assert jwt '{"jti":"used"}' | jq --compact-output '.as = "used"')
held[jwt:used]=$(sign "$used")
ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$used"
ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$used"
one=$(assert jwt '{}')
ask x POST "$token" "$service" "client_assertion=@jwt:$one"
ask x POST "$token" "$service" "client_assertion=@jwt:$one" client_id=jwt
ask x POST "$token" "$service" client_assertion_type=bogus "client_assertion=@jwt:$one" client_id=jwt
ask x POST "$token" "$service" "$type" client_id=jwt
ask x POST "$token" "$service" client_id=jwt
ask x POST "$token" "$service" client_id=jwt client_secret=s
ask x POST "$token" "$service" "$type" client_assertion=nonsense client_id=jwt
ask x POST "$token" "$service" "$type" client_assertion=nonsense
ask x POST "$token" "$service" "$type" client_assertion=a.b.c client_id=jwt
ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$(assert jwt '{}')" client_id=jwt
ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$(assert jwt '{}')" client_id=jwt-ps
ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$(assert jwt '{}')" client_id=nurse client_secret=s
ask x POST "$token" "$service" client_id=jwt-secret client_secret=x
change client '{"enabled":false}' jwt
proven jwt '{}'
change client '{"enabled":true}' jwt

echo "Certificates"
certified() { local client=$1; shift; ask x POST "$token" "$service" "client_id=$client" "$@"; }
certified tls -h "Client-Cert: @cert:client"
certified tls
certified tls -h "Client-Cert: @cert:stranger"
certified tls -h "Client-Cert: nonsense"
certified tls-pattern -h "Client-Cert: @cert:client"
certified tls-pattern -h "Client-Cert: @cert:stranger"
certified tls-part -h "Client-Cert: @cert:client"
certified tls-forward -h "Client-Cert: @cert:client"
certified tls-backward -h "Client-Cert: @cert:client"
certified tls-ca -h "Client-Cert: @cert:client"
certified tls-ca -h "Client-Cert: @cert:stranger"
certified tls-other-ca -h "Client-Cert: @cert:client"
certified nurse -h "Client-Cert: @cert:client"
ask x POST "$token" "$service" -h "Client-Cert: @cert:client"
ask x POST "$token?client_id=tls" "$service" -h "Client-Cert: @cert:client"
certified tls -h "Client-Cert: @cert:client" client_secret=s

echo "Codes and refresh tokens"
enter c1 a nurse ann openid
exchange c1 nurse -h "Origin: http://app.example"
exchange c1 nurse
ask r1 POST "$token" client_id=nurse client_secret=s grant_type=refresh_token refresh_token=@refresh:c1
enter c2 a nurse ann openid
exchange c2 porter
enter c2 a nurse ann openid
grant c2 nurse grant_type=authorization_code code=@code:c2
enter c2 a nurse ann openid
grant c2 nurse grant_type=authorization_code code=@code:c2 redirect_uri=http://app.example/other
grant x nurse grant_type=authorization_code
grant x nurse grant_type=authorization_code code=nonsense
grant x nurse grant_type=authorization_code code=a.b.c
enter c3 a nurse ann openid
exchange c3 nurse client_session_state=adapter-1 client_session_host=app.example
grant r3 nurse grant_type=refresh_token refresh_token=@refresh:c3
grant r3 nurse grant_type=refresh_token refresh_token=@refresh:c3 "scope=openid email"
grant r3 nurse grant_type=refresh_token refresh_token=@refresh:c3 "scope=openid bogus"
grant r3 porter grant_type=refresh_token refresh_token=@refresh:c3
grant r3 nurse grant_type=refresh_token refresh_token=@access:c3
grant r3 nurse grant_type=refresh_token refresh_token=nonsense
grant r3 nurse grant_type=refresh_token
enter c4 a nurse ann "openid offline_access"
exchange c4 nurse
grant r4 nurse grant_type=refresh_token refresh_token=@refresh:c4
enter c5 b open bob openid
ask c5 POST "$token" client_id=open grant_type=authorization_code code=@code:c5 "$cb"
ask r5 POST "$token" client_id=open grant_type=refresh_token refresh_token=@refresh:c5
change realm '{"revokeRefreshToken":true}'
enter c6 a nurse ann openid
exchange c6 nurse
grant r6 nurse grant_type=refresh_token refresh_token=@refresh:c6
grant x nurse grant_type=refresh_token refresh_token=@refresh:c6
change realm '{"revokeRefreshToken":false}'

echo "Passwords"
grant p1 nurse "${password[@]}"
grant p1 nurse "${password[@]}" scope=openid -h "Origin: http://app.example"
grant x nurse "${password[@]}" "scope=openid bogus"
grant x nurse "${password[@]}" "scope=openid offline_access"
grant x nurse grant_type=password username=ann password=wrong
grant x nurse grant_type=password username=ann
grant x nurse grant_type=password password=pw
grant x nurse grant_type=password username=nobody password=pw
grant x nurse grant_type=password username=gone password=pw
grant x nurse grant_type=password username=gone password=wrong
grant x nurse grant_type=password username=busy password=pw
grant x nurse grant_type=password username=ANN@example.org password=pw
grant x strict "${password[@]}"
grant x shy "${password[@]}"
ask x POST "$token" "${password[@]}" client_id=open

echo "UserInfo"
grant u nurse "${password[@]}" scope=openid
grant plain nurse "${password[@]}"
ask x OPTIONS "$info" -h "Origin: http://any.example"
ask x GET "$info"
ask x GET "$info" -h "Origin: http://any.example"
ask x GET "$info" -h "Authorization: Bearer @access:u"
ask x GET "$info" -h "Authorization: bEARER @access:u" -h "Origin: http://app.example"
ask x GET "$info" -h "Authorization: Bearer @access:u" -h "Origin: http://evil.example"
ask x GET "$info" -h "Authorization: Bearer @access:u" -h "Accept: text/html"
ask x GET "$info" -h "Authorization: Bearer @access:u" -h "Accept: application/jwt"
ask x GET "$info" -h "Authorization: Bearer nonsense"
ask x GET "$info" -h "Authorization: Bearer nonsense" -h "Origin: http://evil.example"
ask x GET "$info" -h "Authorization: Bearer"
ask x GET "$info" -h "Authorization: Bearer a b"
ask x GET "$info" -h "Authorization: Basic @access:u"
ask x GET "$info?access_token={access:u}"
ask x GET "$info" -h "Authorization: Bearer @access:plain"
ask x GET "$info" -h "Authorization: Bearer @refresh:u"
ask x GET "$info" -h "Authorization: Bearer @id:u"
ask x POST "$info" -h "Authorization: Bearer @access:u"
ask x POST "$info" access_token=@access:u
ask x POST "$info" access_token=@access:u -h "Origin: http://app.example"
ask x POST "$info" access_token=@access:u access_token=@access:u
ask x POST "$info" access_token=@access:u -h "Authorization: Bearer @access:u"
ask x POST "$info" other=1
ask x POST "$info"
for client in signed sealed sealed-badly; do
    grant "u-$client" "$client" "${password[@]}" scope=openid
    ask x GET "$info" -h "Authorization: Bearer @access:u-$client"
done
change user '{"enabled":false}' u-ann
ask x GET "$info" -h "Authorization: Bearer @access:u"
change user '{"enabled":true}' u-ann

echo "Introspection"
ask x GET "$look"
ask x POST "$look"
ask x POST "$look" token=@access:u
ask x POST "$look" client_id=inspector client_secret=s
ask x POST "$look" client_id=inspector client_secret=s token=@access:u
ask x POST "$look" -h "$(basic inspector:s)" token=@access:u
ask x POST "$look" client_id=inspector client_secret=s token=@access:u -h "Origin: http://app.example"
ask x POST "$look" client_id=inspector client_secret=s token=@access:u -h "Accept: text/html"
ask x POST "$look" client_id=inspector client_secret=wrong token=@access:u
ask x POST "$look" client_id=inspector token=@access:u
ask x POST "$look" client_id=nobody client_secret=s token=@access:u
ask x POST "$look" client_id=off client_secret=s token=@access:u
ask x POST "$look" client_id=open token=@access:u
ask x POST "$look" client_id=inspector client_secret=s token=@access:u token=x
ask x POST "$look" client_id=inspector client_secret=s token=@access:u token_type_hint=bogus
ask x POST "$look" client_id=inspector client_secret=s token=nonsense
ask x POST "$look" client_id=nurse client_secret=s token=@access:u
ask x POST "$look" client_id=nurse client_secret=s token=@refresh:u
ask x POST "$look" client_id=porter client_secret=s token=@refresh:u
ask x POST "$look" "$type" "client_assertion=@jwt:$(assert jwt '{}')" token=@access:u
ask x POST "$look" "$type" client_assertion=nonsense client_id=jwt token=@access:u

echo "Revocation"
ask x OPTIONS "$revoke" -h "Origin: http://any.example"
ask x POST "$revoke"
ask x POST "$revoke" -h "Content-Type: application/json"
ask x POST "$revoke" client_id=nurse client_secret=s
ask x POST "$revoke" client_id=nurse client_secret=wrong token=@access:u
ask x POST "$revoke" client_id=nurse client_secret=s token=nonsense -h "Origin: http://app.example"
ask x POST "$revoke" client_id=nurse client_secret=s token=@access:u token=x
ask x POST "$revoke" client_id=porter client_secret=s token=@access:u
ask x POST "$revoke" client_id=nurse client_secret=s token=@id:u
ask x POST "$revoke" client_id=nurse client_secret=s token=@access:u -h "Origin: http://app.example"
ask x POST "$revoke" client_id=nurse client_secret=s token=@access:u
ask x GET "$info" -h "Authorization: Bearer @access:u"
ask x POST "$look" client_id=inspector client_secret=s token=@access:u
ask x POST "$revoke" client_id=nurse client_secret=s token=@refresh:u token_type_hint=refresh_token
ask x POST "$revoke" client_id=nurse client_secret=s token=@refresh:u
ask x POST "$revoke" client_id=nurse client_secret=s token=@refresh:c4
grant r4 nurse grant_type=refresh_token refresh_token=@refresh:c4
ask x POST "$revoke" client_id=open token=nonsense

echo "Nodes"
ask x POST "$nodes/register-node" client_id=nurse client_secret=s client_cluster_host=app.example
ask x POST "$nodes/register-node" client_id=nurse client_secret=s client_cluster_host=evil.example
ask x POST "$nodes/register-node" client_id=nurse client_secret=s "client_cluster_host=[::1]"
ask x POST "$nodes/register-node" client_id=nurse client_secret=s client_cluster_host=
ask x POST "$nodes/register-node" client_id=nurse client_secret=s
ask x POST "$nodes/register-node" client_id=open client_cluster_host=app.example
ask x POST "$nodes/register-node" client_id=nurse client_secret=wrong client_cluster_host=app.example
ask x POST "$nodes/unregister-node" client_id=nurse client_secret=s client_cluster_host=app.example
ask x POST "$nodes/unregister-node" client_id=nurse client_secret=s client_cluster_host=unknown.example

echo "Realm settings"
change realm '{"sslRequired":"all"}'
ask x POST "$token" -h "Origin: http://any.example"
ask x GET "$info"
ask x POST "$look"
ask x POST "$revoke" -h "Origin: http://any.example"
ask x POST "$nodes/register-node"
change realm '{"sslRequired":"external","enabled":false}'
ask x POST "$token" -h "Origin: http://any.example"
ask x GET "$info" -h "Authorization: Bearer nonsense"
ask x POST "$look"
ask x POST "$revoke" -h "Origin: http://any.example"
ask x POST "$nodes/register-node"
change realm '{"enabled":true}'
change flow null
grant x nurse "$service"
ask x POST "$token" "$service" "$type" "client_assertion=@jwt:$(assert jwt '{}')"
change realm '{"clientAuthenticationFlow":"clients"}'
finish counter
fi

if [ "$part" = all ] || [ "$part" = binding ]; then
auth=/protocol/openid-connect/auth
push=/protocol/openid-connect/ext/par/request
# proof METHOD PATH [CLAIMS] [KEY] [HEADER] is a header with a new proof. As in `assert`, `ask` counts the ids.
proof() {
    local claims=${3:-} header=${5:-}
    printf 'DPoP: @dpop:'
    jq --null-input --compact-output --arg method "$1" --arg url "$host/realms/clinic$2" --argjson more "${claims:-"{}"}" --arg key "${4:-one}" --argjson header "${header:-"{}"}" --arg serial "$serial" \
        '{key: $key, header: $header, claims: ({jti: ("p" + $serial), htm: $method, htu: $url, iat: 0} + $more)}'
}

echo "Proofs"
ask d POST "$token" client_id=signs client_secret=s "$service" scope=openid -h "$(proof POST "$token")"
ask x POST "$token" client_id=signs client_secret=s "$service"
ask x POST "$token" client_id=signs client_secret=s "$service" -h "DPoP: nonsense"
ask x POST "$token" client_id=signs client_secret=s "$service" -h "DPoP: a.b.c"
ask n POST "$token" client_id=nurse client_secret=s "$service" scope=openid -h "$(proof POST "$token")"
ask x POST "$token" client_id=nurse client_secret=s "$service" -h "DPoP: nonsense"
for more in '{"iat":-20}' '{"iat":-40}' '{"iat":10}' '{"iat":40}' '{"iat":null}' '{"jti":null}' '{"jti":" "}' '{"htm":null}' '{"htu":null}' '{"htm":"GET"}' '{"htu":"http://vein.example/other"}' '{"htu":"http://vein.example/realms/clinic/protocol/openid-connect/token?a=b#c"}' \
    '{"htu":"HTTP://VEIN.EXAMPLE/realms/clinic/protocol/openid-connect/token"}' '{"htu":"no address"}' '{"nonce":"n","other":1}' '{"ath":"access:d"}'; do
    ask x POST "$token" client_id=signs client_secret=s "$service" -h "$(proof POST "$token" "$more")"
done
for more in '{"typ":null}' '{"typ":"JWT"}' '{"alg":null}' '{"alg":"none"}' '{"alg":"HS256"}' '{"alg":"ES384"}' '{"jwk":null}' '{"jwk":{"kty":"oct"}}' '{"jwk":{"d":"AAAA"}}' '{"jwk":{"x":"AAAA"}}'; do
    ask x POST "$token" client_id=signs client_secret=s "$service" -h "$(proof POST "$token" "" one "$more")"
done
hold proof:once "$(proof POST "$token" '{"jti":"once"}' | sed 's/^DPoP: //')"
ask x POST "$token" client_id=signs client_secret=s "$service" -h "DPoP: @proof:once"
ask x POST "$token" client_id=signs client_secret=s "$service" -h "DPoP: @proof:once"
grant pd signs "${password[@]}" scope=openid -h "$(proof POST "$token")"
grant rd signs grant_type=refresh_token refresh_token=@refresh:pd -h "$(proof POST "$token")"
grant x signs grant_type=refresh_token refresh_token=@refresh:pd -h "$(proof POST "$token" "" two)"
grant x signs grant_type=refresh_token refresh_token=@refresh:pd
ask po POST "$token" client_id=signs-open "${password[@]}" scope=openid -h "$(proof POST "$token")"
ask ro POST "$token" client_id=signs-open grant_type=refresh_token refresh_token=@refresh:po -h "$(proof POST "$token")"
ask x POST "$token" client_id=signs-open grant_type=refresh_token refresh_token=@refresh:po -h "$(proof POST "$token" "" two)"
ask x POST "$token" client_id=signs-open grant_type=refresh_token refresh_token=@refresh:po
ask pn POST "$token" client_id=open "${password[@]}" scope=openid -h "$(proof POST "$token")"
ask x POST "$token" client_id=open grant_type=refresh_token refresh_token=@refresh:pn
ask x POST "$token" client_id=open grant_type=refresh_token refresh_token=@refresh:pn -h "$(proof POST "$token" "" two)"
ask pp POST "$token" client_id=open "${password[@]}" scope=openid
ask x POST "$token" client_id=open grant_type=refresh_token refresh_token=@refresh:pp -h "$(proof POST "$token")"

echo "Proofs at UserInfo and introspection"
ask x GET "$info" -h "Authorization: DPoP @access:pd" -h "$(proof GET "$info" '{"ath":"access:pd"}')"
ask x GET "$info" -h "Authorization: dpop @access:pd" -h "$(proof GET "$info" '{"ath":"access:pd"}')" -h "Origin: http://app.example"
ask x GET "$info" -h "Authorization: DPoP @access:pd" -h "$(proof GET "$info")"
ask x GET "$info" -h "Authorization: DPoP @access:pd" -h "$(proof GET "$info" '{"ath":"access:po"}')"
ask x GET "$info" -h "Authorization: DPoP @access:pd" -h "$(proof GET "$info" '{"ath":"access:pd"}' two)"
ask x GET "$info" -h "Authorization: DPoP @access:pd" -h "$(proof POST "$info" '{"ath":"access:pd"}')"
ask x GET "$info" -h "Authorization: DPoP @access:pd"
ask x GET "$info" -h "Authorization: Bearer @access:pd" -h "$(proof GET "$info" '{"ath":"access:pd"}')"
ask x GET "$info" -h "Authorization: Bearer @access:pd"
ask x GET "$info" -h "Authorization: DPoP @access:pp" -h "$(proof GET "$info" '{"ath":"access:pp"}')"
ask x GET "$info" -h "Authorization: DPoP nonsense"
ask x POST "$info" access_token=@access:pd -h "$(proof POST "$info" '{"ath":"access:pd"}')"
ask x POST "$info" -h "Authorization: DPoP @access:pd" -h "$(proof POST "$info" '{"ath":"access:pd"}')"
ask x POST "$look" client_id=inspector client_secret=s token=@access:pd
ask x POST "$look" client_id=signs client_secret=s token=@refresh:pd
ask x POST "$look" client_id=inspector client_secret=s token=@access:pp
ask x POST "$revoke" client_id=signs client_secret=s token=@access:pd
ask x GET "$info" -h "Authorization: DPoP @access:pd" -h "$(proof GET "$info" '{"ath":"access:pd"}')"
ask x POST "$leave" client_id=signs client_secret=s refresh_token=@refresh:rd

echo "Certificates"
mine="Client-Cert: @cert:client"
other="Client-Cert: @cert:stranger"
grant h holds "${password[@]}" scope=openid -h "$mine"
grant x holds "${password[@]}" scope=openid
grant x holds "$service" -h "$mine"
grant hr holds grant_type=refresh_token refresh_token=@refresh:h -h "$mine"
grant x holds grant_type=refresh_token refresh_token=@refresh:h -h "$other"
grant x holds grant_type=refresh_token refresh_token=@refresh:h
ask x GET "$info" -h "Authorization: Bearer @access:h" -h "$mine"
ask x GET "$info" -h "Authorization: Bearer @access:h" -h "$other"
ask x GET "$info" -h "Authorization: Bearer @access:h"
ask x POST "$look" client_id=inspector client_secret=s token=@access:h
grant x nurse "${password[@]}" -h "$mine"
ask x POST "$leave" client_id=holds client_secret=s refresh_token=@refresh:h
ask x POST "$leave" client_id=holds client_secret=s refresh_token=@refresh:h -h "$mine"

echo "Keys for codes"
enter first s nurse ann openid
go="$auth?response_type=code&scope=openid&redirect_uri=http%3A%2F%2Fapp.example%2Fcb&state=s"
hold jkt:one "$(point one | jq --compact-output --join-output '{crv, kty, x, y}' | openssl dgst -sha256 -binary | encode)"
for key in one two; do
    ask "j$key" GET "$go&client_id=nurse&dpop_jkt={jkt:one}" -c s
    exchange "j$key" nurse -h "$(proof POST "$token" "" "$key")"
done
ask j3 GET "$go&client_id=nurse&dpop_jkt={jkt:one}" -c s
exchange j3 nurse

echo "Request objects"
# object CLAIMS [ALG] [KEY] is a value with a request object.
object() {
    printf '@jwt:'
    jq --null-input --compact-output --argjson claims "$1" --arg alg "${2:-RS256}" --arg key "${3:-client}" '{alg: $alg, key: $key, kid: "own", claims: $claims}'
}
# jar CLIENT CLAIMS [ALG] [KEY] [MORE]
jar() {
    hold object "$(object "$2" "${3:-}" "${4:-}")"
    ask x GET "$auth?client_id=$1&request={object}${5-"&response_type=code&scope=openid"}" -c s
}
whole='{"client_id":"asks-jar","response_type":"code","redirect_uri":"http://app.example/cb","scope":"openid","state":"inside"}'
jar asks-jar "$whole"
jar asks-jar "$whole" RS256 stranger
jar asks-jar "$whole" none
jar asks-jar "$whole" HS256 s
jar asks-jar "$whole" PS256
jar asks-jar "$whole" RS256 client ""
jar asks-jar "$whole" RS256 client "&response_type=code&scope=openid&state=outside&redirect_uri=http%3A%2F%2Fapp.example%2Fother"
jar asks-jar "$whole" RS256 client "&response_type=token&scope=openid"
jar asks-jar '{"redirect_uri":"http://app.example/cb"}' RS256 client "&response_type=code&scope=openid&state=outside"
jar asks-jar "$(jq '.client_id = "nurse"' <<< "$whole")"
jar asks-jar "$(jq '.request_uri = "http://app.example/object"' <<< "$whole")"
jar asks-jar "$(jq '.redirect_uri = "http://evil.example/"' <<< "$whole")"
jar asks-jar "$(jq '.max_age = 100 | .claims = {id_token: {email: null}}' <<< "$whole")"
jar asks-jar "$(jq '.max_age = "soon"' <<< "$whole")"
jar asks-rs "$(jq '.client_id = "asks-rs"' <<< "$whole")"
jar asks-rs "$(jq '.client_id = "asks-rs"' <<< "$whole")" none
jar asks-rs "$(jq '.client_id = "asks-rs"' <<< "$whole")" PS256
jar nurse "$(jq '.client_id = "nurse"' <<< "$whole")"
jar nurse "$(jq '.client_id = "nurse"' <<< "$whole")" none
jar asks-object "$(jq '.client_id = "asks-object"' <<< "$whole")" none
for client in asks-object asks-uri asks-either; do ask x GET "$go&client_id=$client" -c s; done
ask x GET "$go&client_id=asks-jar&request=nonsense" -c s
ask x GET "$go&client_id=asks-jar&request=nonsense&request_uri=http%3A%2F%2Fapp.example%2Fobject" -c s
ask x GET "$go&client_id=asks-jar&authorization_details=%5B%7B%22type%22%3A%22ward%22%7D%5D" -c s
ask x GET "$go&client_id=asks-jar&authorization_details=nonsense" -c s
ask x GET "$go&client_id=asks-jar&authorization_details=%5B%5D" -c s

echo "Pushed requests"
# pushed LABEL CLIENT NAME=VALUE... with the usual parameters
usual=(response_type=code scope=openid state=pushed redirect_uri=http://app.example/cb)
pushed() { local label=$1 client=$2; shift 2; ask "$label" POST "$push" "client_id=$client" client_secret=s "$@"; }
ask x GET "$push"
ask x POST "$push"
ask x POST "$push" -h "Content-Type: application/json"
pushed w nurse "${usual[@]}" -h "Origin: http://app.example"
ask x GET "$auth?client_id=porter&request_uri={uri:w}" -c s
ask x GET "$auth?client_id=nurse&request_uri=urn:ietf:params:oauth:request_uri:nonsense" -c s
ask x GET "$auth?client_id=nurse&request_uri={uri:w}&prompt=none" -c s
ask x GET "$auth?client_id=nurse&request_uri={uri:w}&prompt=none" -c s
pushed w nurse "${usual[@]}"
ask x GET "$auth?client_id=nurse&request_uri={uri:w}&prompt=none&state=outside" -c s
pushed x nurse "${usual[@]}" client_secret=s
pushed x nurse "${usual[@]}" request_uri=urn:ietf:params:oauth:request_uri:x
pushed x nurse response_type=code scope=openid
pushed x nurse scope=openid redirect_uri=http://app.example/cb
pushed x nurse response_type=code scope=openid redirect_uri=http://evil.example/
pushed x nurse response_type=nonsense scope=openid redirect_uri=http://app.example/cb
pushed x nurse response_type=token scope=openid redirect_uri=http://app.example/cb
pushed x nurse response_type=code "scope=openid bogus" redirect_uri=http://app.example/cb
pushed x nurse "${usual[@]}" code_challenge=short code_challenge_method=S256
pushed x nurse "${usual[@]}" "state=$(printf 'x%.0s' $(seq 4001))"
pushed x nurse response_type=code scope=openid redirect_uri=http://app.example/cb "nonce=$(printf 'x%.0s' $(seq 4001))"
pushed x nurse "${usual[@]}" max_age=soon
pushed x nurse "${usual[@]}" one=1 two=2 three=3 four=4 five=5 six=6
pushed x nurse "${usual[@]}" "one=$(printf 'x%.0s' $(seq 2001))"
ask x POST "$push" client_id=nurse client_secret=wrong "${usual[@]}"
ask x POST "$push" client_id=nobody client_secret=s "${usual[@]}"
ask x POST "$push" client_id=open "${usual[@]}"
ask x POST "$push" client_id=bearer client_secret=s "${usual[@]}"
ask x GET "$go&client_id=pushes" -c s
pushed w pushes "${usual[@]}"
ask x GET "$auth?client_id=pushes&request_uri={uri:w}&prompt=none" -c s
hold object "$(object "$(jq '.state = "object"' <<< "$whole")")"
pushed w asks-jar request=@object state=outside response_type=token
ask x GET "$auth?client_id=asks-jar&request_uri={uri:w}&prompt=none" -c s
hold object "$(object "$whole" RS256 stranger)"
pushed x asks-jar request=@object
pushed x asks-jar request=nonsense
pushed x asks-object "${usual[@]}"
pushed x asks-uri "${usual[@]}"
pushed w nurse "${usual[@]}" -h "$(proof POST "$push")"
ask w GET "$auth?client_id=nurse&request_uri={uri:w}&prompt=none" -c s
exchange w nurse
pushed w nurse "${usual[@]}" "dpop_jkt=@jkt:one" -h "$(proof POST "$push")"
ask w GET "$auth?client_id=nurse&request_uri={uri:w}&prompt=none" -c s
exchange w nurse -h "$(proof POST "$token")"
pushed x nurse "${usual[@]}" "dpop_jkt=@jkt:one" -h "$(proof POST "$push" "" two)"
pushed x nurse "${usual[@]}" -h "DPoP: nonsense"
change realm '{"attributes":{"parRequestUriLifespan":"1"}}'
pushed w nurse "${usual[@]}"
pause 2
ask x GET "$auth?client_id=nurse&request_uri={uri:w}&prompt=none" -c s
change realm '{"attributes":{"parRequestUriLifespan":"60"},"sslRequired":"all"}'
pushed x nurse "${usual[@]}"
change realm '{"sslRequired":"external","enabled":false}'
pushed x nurse "${usual[@]}"
change realm '{"enabled":true}'

echo "Request objects at an address"
for path in object object/one other; do hold "at:$path" "http://app.example:$listen/$path"; done
there="response_type=code&scope=openid&request_uri="
serve "$(object "$whole")"
for path in object object/one other; do ask x GET "$auth?client_id=asks-jar&$there{at:$path}" -c s; done
ask x GET "$auth?client_id=nurse&$there{at:object}" -c s
serve nonsense
ask x GET "$auth?client_id=asks-jar&$there{at:object}" -c s
finish binding
fi

if [ "$part" = all ] || [ "$part" = exchange ]; then
kind=urn:ietf:params:oauth:token-type
# trade LABEL CLIENT SUBJECT NAME=VALUE...
trade() {
    local label=$1 client=$2 subject=$3
    shift 3
    grant "$label" "$client" grant_type=urn:ietf:params:oauth:grant-type:token-exchange "subject_token=@$subject" "subject_token_type=$kind:access_token" "$@"
}
tom=(grant_type=password username=tom password=pw)
swap=grant_type=urn:ietf:params:oauth:grant-type:token-exchange

echo "Exchanges"
grant s teller "${tom[@]}" "scope=openid"
trade t1 trader access:s
trade t2 trader access:s scope=openid -h "Origin: http://app.example"
trade x trader access:s -h "Origin: http://evil.example"
trade x trader access:s "requested_token_type=$kind:access_token"
trade x trader access:s "requested_token_type=$kind:id_token"
trade x trader access:s "requested_token_type=$kind:id_token" scope=openid audience=ward
trade x trader access:s "requested_token_type=$kind:refresh_token"
trade x trader access:s "requested_token_type=$kind:saml2"
trade x trader access:s "requested_token_type=$kind:jwt"
trade t3 trader access:s audience=ward
trade x trader access:s audience=ward audience=archive
trade x trader access:s audience=ward audience=ward
trade x trader access:s audience=nobody
trade x trader access:s audience=closed
trade x trader access:s audience=teller
trade x trader access:s audience=ward audience=teller
trade x trader access:s audience=
trade x trader access:s resource=http://a.example resource=http://b.example
trade x trader access:s "scope=openid bogus"
# An exchanged token ends with the old one, so these start with a fresh one.
grant fresh teller "${tom[@]}" "scope=openid"
trade x trader access:fresh "scope=openid email phone"
trade x trader access:fresh "scope=openid offline_access"
trade x trader access:s requested_subject=ann
trade x trader access:s requested_issuer=idp
trade x trader access:s subject_issuer=idp
trade x trader access:s actor_token=x "actor_token_type=$kind:access_token"
trade x trader access:fresh "subject_token_type=$kind:access_token"
grant x trader "$swap"
grant x trader "$swap" subject_token=@access:s
grant x trader "$swap" subject_token=@access:s "subject_token_type=$kind:jwt"
grant x trader "$swap" subject_token=@id:s "subject_token_type=$kind:id_token"
grant x trader "$swap" subject_token=nonsense "subject_token_type=$kind:access_token"
trade x trader id:s
trade x trader refresh:s
trade x nurse access:s
trade x trader-lone access:s
ask x POST "$token" client_id=trader-open "$swap" subject_token=@access:s "subject_token_type=$kind:access_token"
ask x POST "$token" client_id=trader client_secret=wrong "$swap" subject_token=@access:s "subject_token_type=$kind:access_token"
trade x trader-shy access:s
trade x trader-shy access:s scope=openid
trade x trader-late access:s
grant sa teller-acts "${tom[@]}"
trade x trader access:sa

echo "What an exchanged token is good for"
# The times of the tokens count from the first one in a row.
grant s teller "${tom[@]}" "scope=openid"
trade t1 trader access:s
trade t2 trader access:s scope=openid
trade t3 trader access:s audience=ward
ask x GET "$info" -h "Authorization: Bearer @access:t1"
ask x GET "$info" -h "Authorization: Bearer @access:t2"
ask x POST "$look" client_id=inspector client_secret=s token=@access:t1
ask x POST "$look" client_id=ward client_secret=s token=@access:t3
ask x POST "$look" client_id=archive client_secret=s token=@access:t3
trade t4 trader access:t1
trade x trader-late access:t1
ask x POST "$revoke" client_id=trader client_secret=s token=@access:t1
ask x GET "$info" -h "Authorization: Bearer @access:t1"
trade x trader access:t1
ask x POST "$look" client_id=inspector client_secret=s token=@access:t4

echo "Exchanges with a refresh token"
grant s teller "${tom[@]}" "scope=openid"
trade r1 trader-renews access:s
trade r2 trader-renews access:s "requested_token_type=$kind:refresh_token"
trade x trader-renews access:s "requested_token_type=$kind:refresh_token" "scope=openid offline_access"
trade r3 trader-renews access:s "requested_token_type=$kind:refresh_token" scope=openid audience=ward
trade x trader-renews access:s
trade x trader-renews access:s "scope=openid offline_access"
trade x trader-renews access:s "requested_token_type=$kind:id_token" scope=openid
grant x trader-renews grant_type=refresh_token refresh_token=@refresh:r2
grant r4 trader-renews grant_type=refresh_token refresh_token=@refresh:r3
ask x POST "$look" client_id=trader-renews client_secret=s token=@refresh:r3
ask x POST "$look" client_id=inspector client_secret=s token=@access:r1
ask x POST "$look" client_id=inspector client_secret=s token=@access:r3
ask x GET "$info" -h "Authorization: Bearer @access:r3"
ask x POST "$revoke" client_id=teller client_secret=s token=@access:s
ask x POST "$look" client_id=inspector client_secret=s token=@access:r1
ask x POST "$look" client_id=inspector client_secret=s token=@access:r3
grant x trader-renews grant_type=refresh_token refresh_token=@refresh:r3
trade x trader access:s

echo "Exchanges and the end of a session"
grant s teller "${tom[@]}" "scope=openid"
trade e1 trader-renews access:s "requested_token_type=$kind:refresh_token"
trade e2 trader access:s
ask x POST "$revoke" client_id=teller client_secret=s token=@refresh:s
ask x POST "$look" client_id=inspector client_secret=s token=@access:e1
ask x POST "$look" client_id=inspector client_secret=s token=@access:e2
grant s teller "${tom[@]}" "scope=openid"
trade e3 trader access:s
ask x POST "$leave" client_id=teller client_secret=s refresh_token=@refresh:s
ask x POST "$look" client_id=inspector client_secret=s token=@access:e3
trade x trader access:s

echo "Exchanges of other tokens"
grant o teller "${tom[@]}" "scope=openid offline_access"
trade o1 trader access:o
trade x trader-renews access:o "requested_token_type=$kind:refresh_token"
trade x trader-renews access:o scope=openid
ask x POST "$look" client_id=inspector client_secret=s token=@access:o1
ask x GET "$info" -h "Authorization: Bearer @access:o1"
grant c trader "$service" scope=openid
trade c1 trader access:c
trade x trader access:c scope=openid audience=ward
grant c trader-renews "$service"
trade x trader-renews access:c "requested_token_type=$kind:refresh_token"
ask x POST "$look" client_id=inspector client_secret=s token=@access:c1
grant s teller "${tom[@]}" "scope=openid"
change user '{"enabled":false}' u-tom
trade x trader access:s
change user '{"enabled":true}' u-tom
change client '{"enabled":false}' teller
trade x trader access:s
change client '{"enabled":true}' teller

echo "Exchanges of bound tokens"
proof() {
    printf 'DPoP: @dpop:'
    jq --null-input --compact-output --arg url "$host/realms/clinic$token" --arg key "${1:-one}" --arg serial "$serial" '{key: $key, header: {}, claims: {jti: ("e" + $serial), htm: "POST", htu: $url, iat: 0}}'
}
mine="Client-Cert: @cert:client"
other="Client-Cert: @cert:stranger"
trade x trader-holds access:s
trade h1 trader-holds access:s -h "$mine"
trade h2 trader-holds access:s "requested_token_type=$kind:refresh_token" -h "$mine"
trade x trader-holds access:h1 -h "$mine"
trade x trader-holds access:h1 -h "$other"
trade x trader access:h1
grant x trader-holds grant_type=refresh_token refresh_token=@refresh:h2 -h "$other"
grant x trader-holds grant_type=refresh_token refresh_token=@refresh:h2 -h "$mine"
trade x trader-signs access:s
trade g1 trader-signs access:s -h "$(proof)"
trade x trader-signs access:g1 -h "$(proof)"
trade x trader-signs access:g1 -h "$(proof two)"
trade x trader access:g1 -h "$(proof)"
trade x trader access:s -h "$(proof)"
grant g2 trader "${tom[@]}" -h "$(proof)"
trade x trader access:g2
trade x trader access:g2 -h "$(proof two)"
trade x trader access:g2 -h "$(proof)"

echo "Assertions as a grant"
bearer=grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer
# claim JSON is an assertion with these claims.
claim() { printf 'assertion=@jwt:'; jq --null-input --compact-output --argjson more "$1" '{alg: "RS256", key: "client", kid: "own", claims: ({iss: "http://idp.example", sub: "tom", aud: "http://vein.example/realms/clinic", jti: "a", iat: 0, exp: 50} + $more | del(..|nulls))}'; }
grant x asserts "$bearer"
grant x asserts "$bearer" assertion=nonsense
grant x asserts "$bearer" "$(claim '{}')" -h "Origin: http://app.example"
grant x asserts "$bearer" "$(claim '{"iss":null}')"
grant x asserts "$bearer" "$(claim '{"sub":null}')"
grant x asserts "$bearer" "$(claim '{"iss":"http://vein.example/realms/clinic"}')"
grant x nurse "$bearer" "$(claim '{}')"
ask x POST "$token" client_id=asserts-open "$bearer" "$(claim '{}')"
finish exchange
fi

if [ "$part" = all ] || [ "$part" = device ]; then
is_whole=1
echo "Codes for devices"
begin=/protocol/openid-connect/auth/device
device=grant_type=urn:ietf:params:oauth:grant-type:device_code
proven=(code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM code_challenge_method=S256)
ask x OPTIONS "$begin" -h "Origin: http://any.example"
ask x POST "$begin" -h "Content-Type: application/json"
ask x POST "$begin"
ask x POST "$begin" client_id=nobody client_secret=s
ask x POST "$begin" client_id=panel client_secret=wrong
ask x POST "$begin" client_id=off client_secret=s
ask x POST "$begin" client_id=nurse client_secret=s
ask x POST "$begin" client_id=panel-bearer client_secret=s
ask x POST "$begin" client_id=saml client_secret=s
ask x POST "$begin" client_id=panel client_secret=s scope=bogus
ask x POST "$begin" client_id=panel client_secret=s scope=openid scope=email
ask x POST "$begin" client_id=panel client_secret=s request=a request_uri=b
ask x POST "$begin" client_id=panel client_secret=s request=nonsense
ask x POST "$begin" client_id=panel client_secret=s code_challenge_method=S256
ask x POST "$begin" client_id=panel-open
ask x POST "$begin" client_id=panel client_secret=s scope=openid -h "Origin: http://app.example"
ask x POST "$begin" client_id=panel client_secret=s scope=openid -h "Origin: http://evil.example"
ask d1 POST "$begin" client_id=panel client_secret=s "scope=openid email" nonce=n own=1

echo "Asking for the tokens"
poll() { local label=$1 client=$2 of=$3; shift 3; grant "$label" "$client" "$device" "device_code=@device_code:$of" "$@"; }
poll x nurse d1
grant x panel "$device"
grant x panel "$device" device_code=
grant x panel "$device" device_code=nonsense
poll x panel-shy d1
poll x panel d1
poll x panel d1
pause 2
poll x panel d1 -h "Origin: http://app.example"

echo "The page for the code"
ask x GET /device
ask x GET "/device?user_code="
ask x GET "/device?user_code=nonsense"
as_browser=(-h "Accept: text/html")
ask x POST /device "${as_browser[@]}" device_user_code=
ask x POST /device "${as_browser[@]}" device_user_code=AAAA-AAAA
ask x POST /device "${as_browser[@]}"
ask x GET /device/status
ask x GET "/device/status?error=access_denied"
ask x GET "/device/status?error=expired_token"
ask x GET "/device/status?error=server_error"
ask x GET "/device/status?error=nonsense"
ask x GET "/device/status?error="

# agree LABEL BROWSER USER CODE yes|no [quick]. Enters a code, logs in unless the browser has a login, and answers.
agree() {
    local label=$1 browser=$2 user=$3 code=$4 answer=accept=Yes
    [ "$5" = yes ] || answer=cancel=No
    ask "$label-code" POST /device "${as_browser[@]}" -c "$browser" "device_user_code=@user_code:$code"
    ask "$label-login" GET "{onward:$label-code}" -c "$browser"
    if [ -n "${6:-}" ]; then
        ask "$label-page" GET "{onward:$label-login}" -c "$browser"
    else
        ask "$label-sent" POST "{action:$label-login}" -c "$browser" "username=$user" password=pw
        ask "$label-page" GET "{onward:$label-sent}" -c "$browser"
    fi
    ask "$label-end" POST "{action:$label-page}" -c "$browser" "session_code=@code:$label-page" "$answer"
    ask "$label-status" GET "{onward:$label-end}" -c "$browser"
}
echo "Agreeing"
agree one panels ann d1 yes
ask x POST /device "${as_browser[@]}" device_user_code=@user_code:d1
pause 2
poll t1 panel d1 -h "Origin: http://app.example"
poll x panel d1
ask x GET "$info" -h "Authorization: Bearer @access:t1"
grant x panel grant_type=refresh_token refresh_token=@refresh:t1

echo "Refusing"
ask d2 POST "$begin" client_id=panel-shy client_secret=s "scope=openid email"
agree two panels ann d2 no quick
ask x GET "/device?user_code={user_code:d2}"
poll x panel-shy d2
pause 2
poll x panel-shy d2

echo "Agreeing with a login that is there, and to scopes"
ask d3 POST "$begin" client_id=panel-shy client_secret=s "scope=openid email"
agree three panels ann d3 yes quick
poll t3 panel-shy d3
ask d4 POST "$begin" client_id=panel-shy client_secret=s scope=openid
ask x GET "/device?user_code={user_code:d4}" -c panels

echo "Without a scope, and for a public client"
ask d5 POST "$begin" client_id=panel-open "${proven[@]}"
agree five others tom d5 yes
ask x POST "$token" client_id=panel-open "$device" device_code=@device_code:d5
pause 2
ask x POST "$token" client_id=panel-open "$device" device_code=@device_code:d5 code_verifier=wrong
pause 2
ask t5 POST "$token" client_id=panel-open "$device" device_code=@device_code:d5 code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk

echo "Settings and users that change"
ask d6 POST "$begin" client_id=panel client_secret=s scope=openid
agree six bob-panels bob d6 yes
change user '{"enabled":false}' u-bob
poll x panel d6
change user '{"enabled":true}' u-bob
pause 2
poll x panel d6
ask d7 POST "$begin" client_id=panel client_secret=s scope=openid
change client '{"attributes":{"oauth2.device.authorization.grant.enabled":"false"}}' panel
poll x panel d7
change client '{"attributes":{"oauth2.device.authorization.grant.enabled":"true","oauth2.device.polling.interval":""}}' panel
change realm '{"oauth2DeviceCodeLifespan":70,"oauth2DevicePollingInterval":9,"attributes":{"shortVerificationUri":"http://short.example/d"}}'
ask x POST "$begin" client_id=panel client_secret=s
ask d8 POST "$begin" client_id=panel-late client_secret=s
ask x GET "/device?user_code={user_code:d8}"
pause 2
ask x GET "/device?user_code={user_code:d8}"
poll x panel-late d8
is_whole=
finish device
fi

if [ "$part" = all ] || [ "$part" = ciba ]; then
echo "Asking a user on the phone"
call=/protocol/openid-connect/ext/ciba/auth
back=$call/callback
ciba=grant_type=urn:openid:params:grant-type:ciba
ring() { local label=$1 client=$2; shift 2; ask "$label" POST "$call" "client_id=$client" client_secret=s "$@"; }
hint=login_hint=ann
change realm '{"attributes":{"cibaInterval":"1"}}'
ask x OPTIONS "$call"
ask x POST "$call"
ask x POST "$call" -h "Content-Type: application/json"
ask x POST "$call" client_id=nobody client_secret=s
ask x POST "$call" client_id=pager client_secret=wrong
ask x POST "$call" client_id=pager-open scope=openid "$hint"
ring x nurse scope=openid "$hint"
ring x bearer scope=openid "$hint"
ring x pager
ring x pager "$hint"
ring x pager scope=openid
ring x pager scope=openid login_hint=nobody
ring x pager scope=openid login_hint=gone
ring x pager scope=openid login_hint=
ring x pager scope=bogus "$hint"
ring x pager scope=openid "$hint" "$hint"
ring x pager scope=openid "$hint" "binding_message=no spaces"
ring x pager scope=openid "$hint" "binding_message=$(printf 'x%.0s' $(seq 51))"
ring x pager scope=openid "$hint" binding_message=
ring x pager scope=openid "$hint" user_code=1
ring x pager scope=openid "$hint" client_notification_token=a
ring x pager scope=openid "$hint" requested_expiry=soon
ring x pager scope=openid "$hint" sub=other
ring x pager scope=openid "$hint" auth_result_id=other
ring x pager-ping scope=openid "$hint"
ring x pager-ping scope=openid "$hint" "client_notification_token=$(printf 'x%.0s' $(seq 1025))"
phone 200
ring x pager scope=openid "$hint"
phone 500
ring x pager scope=openid "$hint"
phone 201
ring c1 pager "scope=openid phone" login_hint=ann@example.org binding_message=W4-7 acr_values=gold requested_expiry=60 own=1 empty= two=b three=c four=d five=e
ring c2 pager-shy scope=openid "$hint" -h "Origin: http://app.example"

echo "Request objects"
wish() { printf 'request=@jwt:'; jq --null-input --compact-output --arg alg "$1" --arg key "$2" --argjson more "$3" '{alg: $alg, key: $key, kid: "own", claims: ({iss: "pager-signs", aud: "http://vein.example/realms/clinic", jti: "a", iat: 0, nbf: 0, exp: 50, scope: "openid", login_hint: "ann"} + $more)}'; }
ring x pager-signs "$(wish RS256 client '{"own":1}')"
ring x pager-signs "$(wish RS256 client '{"binding_message":"signed"}')" binding_message=plain scope=email
ring x pager-signs "$(wish PS256 client '{}')"
ring x pager-signs "$(wish none '' '{}')"
ring x pager-signs "$(wish HS256 s '{}')"
ring x pager-signs "$(wish RS256 stranger '{}')"
ring x pager-signs request=nonsense
ring x pager "$(wish RS256 client '{}')"
ring x pager-signs "$(wish RS256 client '{}')" request_uri=http://app.example/object
ring x pager-signs request_uri=http://evil.example/object

echo "Asking for the tokens"
take() { local label=$1 client=$2 of=$3; shift 3; grant "$label" "$client" "$ciba" "auth_req_id=@auth_req_id:$of" "$@"; }
take x nurse c1
ask x POST "$token" client_id=pager-open "$ciba" auth_req_id=@auth_req_id:c1
grant x pager "$ciba"
grant x pager "$ciba" auth_req_id=
grant x pager "$ciba" auth_req_id=nonsense
take x pager-shy c1
take x pager c1 -h "Origin: http://app.example"
take x pager c1

echo "The answer of the user"
answered() { local label=$1 of=$2 json=$3; shift 3; ask "$label" POST "$back" -h "Authorization: Bearer @bearer:$of" -j "$json" "$@"; }
yes='{"status":"SUCCEED"}'
ask x POST "$back" -j "$yes"
ask x POST "$back" -h "Authorization: Bearer nonsense" -j "$yes"
grant other pager "${password[@]}" scope=openid
ask x POST "$back" -h "Authorization: Bearer @access:other" -j "$yes"
ask x POST "$back" -h "Authorization: Bearer @bearer:c1" status=SUCCEED
answered x c1 '{}'
answered x c1 '{"status":"NONSENSE"}'
answered x c1 'nonsense'
answered x c1 '{"status":"SUCCEED","more":"x"}'
pause 2
take t1 pager c1 -h "Origin: http://app.example"
take x pager c1
answered x c1 "$yes"
ask x GET "$info" -h "Authorization: Bearer @access:t1"
grant x pager grant_type=refresh_token refresh_token=@refresh:t1
answered x c2 "$yes"
answered x c2 "$yes"
take x pager-shy c2
ring c3 pager-shy "scope=openid email" "$hint"
answered x c3 "$yes"
take t3 pager-shy c3
for status in CANCELLED UNAUTHORIZED; do
    ring no pager scope=openid "$hint"
    answered x no "{\"status\":\"$status\"}"
    take x pager no
done

echo "Telling the client"
ring p1 pager-ping scope=openid "$hint" client_notification_token=notes
answered x p1 "$yes"
take x pager-ping p1
ring p2 pager-ping scope=openid "$hint" client_notification_token=notes
answered x p2 '{"status":"CANCELLED"}'
ring p3 pager-broken scope=openid "$hint" client_notification_token=notes
answered x p3 "$yes"
take x pager-broken p3

echo "Settings and users that change"
ring c4 pager scope=openid login_hint=busy
answered x c4 "$yes"
take x pager c4
ring c5 pager scope=openid login_hint=bob
answered x c5 "$yes"
change user '{"enabled":false}' u-bob
take x pager c5
change user '{"enabled":true}' u-bob
ring c6 pager scope=openid "$hint"
change client '{"attributes":{"oidc.ciba.grant.enabled":"false"}}' pager
take x pager c6
change client '{"attributes":{"oidc.ciba.grant.enabled":"true"}}' pager
change realm '{"attributes":{"cibaAuthRequestedUserHint":"id_token_hint"}}'
ring x pager scope=openid "$hint"
ring x pager scope=openid id_token_hint=@id:t1
change realm '{"attributes":{"cibaAuthRequestedUserHint":"login_hint_token"}}'
ring x pager scope=openid "$hint"
change realm '{"attributes":{"cibaAuthRequestedUserHint":"login_hint","cibaExpiresIn":"1","cibaInterval":"0"}}'
ring c7 pager scope=openid "$hint"
pause 2
take x pager c7
finish ciba
fi

if [ "$part" = all ] || [ "$part" = discharge ]; then
echo "Logout with a refresh token"
ask x OPTIONS "$leave" -h "Origin: http://any.example"
grant l nurse "${password[@]}" scope=openid
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=@refresh:l -h "Origin: http://app.example"
ask x GET "$info" -h "Authorization: Bearer @access:l"
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=@refresh:l
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=nonsense
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=
grant l nurse "${password[@]}" scope=openid
ask x POST "$leave" client_id=nurse client_secret=wrong refresh_token=@refresh:l
ask x POST "$leave" client_id=porter client_secret=s refresh_token=@refresh:l
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=@access:l
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=@refresh:l -h "Origin: http://evil.example"
ask x POST "$leave" refresh_token=@refresh:l
grant l nurse "${password[@]}" "scope=openid offline_access"
ask x POST "$leave" client_id=nurse client_secret=s refresh_token=@refresh:l
grant x nurse grant_type=refresh_token refresh_token=@refresh:l

echo "Clients that want to know"
enter t1 t told ann openid
exchange t1 told
enter t2 t told-little ann openid
exchange t2 told-little
enter t3 t told-broken ann openid
exchange t3 told-broken
enter t4 t framed ann openid
exchange t4 framed
enter t5 t leaver ann openid
exchange t5 leaver
ask x POST "$leave" client_id=leaver client_secret=s refresh_token=@refresh:t5
ask x GET "$info" -h "Authorization: Bearer @access:t1"
enter t6 t adapter ann openid
exchange t6 adapter client_session_state=adapter-1 client_session_host=app.example
ask x POST "$leave" client_id=adapter client_secret=s refresh_token=@refresh:t6

echo "Logout with a browser"
bye=post_logout_redirect_uri=http%3A%2F%2Fapp.example%2Fbye
ask x GET "$leave" -c n
ask x GET "$leave?$bye" -c n
ask x GET "$leave?client_id=leaver&$bye&state=s%201" -c n
ask x GET "$leave?client_id=nobody" -c n
ask x GET "$leave?client_id=nobody&$bye" -c n
ask x GET "$leave?client_id=off" -c n
ask x GET "$leave?client_id=leaver&post_logout_redirect_uri=http%3A%2F%2Fevil.example%2F" -c n
ask x GET "$leave?client_id=nurse&$bye" -c n
ask x GET "$leave?id_token_hint=nonsense" -c n
ask x GET "$leave?client_id=leaver&state=$(printf 'x%.0s' $(seq 4001))" -c n
enter b1 d leaver ann openid
exchange b1 leaver
ask x GET "$leave?id_token_hint={access:b1}" -c d
ask x GET "$leave?id_token_hint={id:b1}&client_id=nurse" -c d
ask x GET "$leave?id_token_hint={id:b1}&$bye&state=s%201" -c d
ask x GET "$leave?id_token_hint={id:b1}&$bye" -c d
enter b2 e leaver ann openid
exchange b2 leaver
ask confirm GET "$leave?client_id=leaver&$bye%3Fa%3Db&state=s" -c e
ask x GET "/protocol/openid-connect/logout/logout-confirm" -c e
ask x POST "{confirm:confirm}" -c e session_code=wrong
ask confirm GET "$leave?client_id=leaver&$bye%3Fa%3Db&state=s" -c e
ask x POST "{confirm:confirm}" -c e session_code=@code:confirm confirmLogout=Logout
ask x GET "$info" -h "Authorization: Bearer @access:b2"
ask x GET "/protocol/openid-connect/logout/logout-confirm" -c e
enter b3 f leaver ann openid
exchange b3 leaver
ask x POST "$leave" -c f id_token_hint=@id:b3
enter b4 g asks ann openid
exchange b4 asks
ask x GET "$leave?id_token_hint={id:b4}&$bye&state=s" -c g
enter b5 h leaver ann openid
exchange b5 leaver
enter b6 h framed ann openid
exchange b6 framed
enter b7 h framed-little ann openid
exchange b7 framed-little
enter b8 h told ann openid
exchange b8 told
ask x GET "$leave?id_token_hint={id:b5}&$bye&state=s" -c h
enter b9 i framed ann openid
exchange b9 framed
ask x GET "$leave?id_token_hint={id:b9}" -c i
enter b10 j leaver ann openid
exchange b10 leaver
ask x GET "$leave?id_token_hint={id:b10}&$bye" -c nobody
ask x GET "$info" -h "Authorization: Bearer @access:b10"
enter b11 k leaver ann openid
exchange b11 leaver
enter b12 l leaver ann openid
exchange b12 leaver
ask x GET "$leave?id_token_hint={id:b11}&$bye" -c l

echo "Logout from outside, and the small pages"
ask x POST "$leave/backchannel-logout"
ask x POST "$leave/backchannel-logout" logout_token=nonsense
ask x POST "$leave/backchannel-logout" logout_token=@id:b1
ask x GET /protocol/openid-connect/oauth/oob?code=c%3Cb%3E1
ask x GET "/protocol/openid-connect/oauth/oob?error=access_denied&error_description=no"
ask x GET /protocol/openid-connect/oauth/oob
ask x GET "$frame/init?client_id=nurse&origin=http://app.example"
ask x GET "$frame/init?client_id=nurse&origin=http://vein.example"
ask x GET "$frame/init?client_id=nurse&origin=http://evil.example"
ask x GET "$frame/init?client_id=off&origin=http://app.example"
ask x GET "$frame/init?client_id=nobody&origin=http://app.example"
ask x GET "$frame/init"
for small in "$frame" /protocol/openid-connect/3p-cookies/step1.html /protocol/openid-connect/3p-cookies/step2.html; do
    ask x GET "$small"
    ask x GET "$small?version=wrong"
done
finish discharge
fi

if [ "$part" = all ] || [ "$part" = discovery ]; then
echo "Discovery"
for path in /.well-known/openid-configuration /.well-known/oauth-authorization-server /.well-known/nonsense; do
    ask x GET "$path"
    ask x GET "$path" -h "Origin: http://any.example"
    ask x OPTIONS "$path" -h "Origin: http://any.example"
    ask x GET "$path" -h "Accept: text/html"
done
change realm '{"registrationAllowed":true,"attributes":{"acr.loa.map":"{\"silver\":1,\"gold\":2}"}}'
ask x GET /.well-known/openid-configuration
change realm '{"sslRequired":"all"}'
ask x GET /.well-known/openid-configuration
change realm '{"sslRequired":"external","enabled":false}'
ask x GET /.well-known/openid-configuration
finish discovery
fi
