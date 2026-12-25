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

# A client that takes logout requests. It writes each one down and answers as its path says.
port=$((20000 + RANDOM % 5000))
listen=$((port + 5000))
cat << 'HANDLER' > "$work/handler"
read -r _ path _
length=0
while read -r line; do
    line=${line%$'\r'}
    [ -n "$line" ] || break
    case ${line,,} in content-length:*) length=${line#*: } ;; content-type:*) type=${line#*: } ;; esac
done
IFS= read -r -N "$length" body || true
printf '%s\t%s\t%s\n' "$path" "$type" "$body" >> "$(dirname "$0")/received"
case $path in */broken) echo "HTTP/1.1 500 Broken" ;; */quiet) echo "HTTP/1.1 204 Done" ;; *) echo "HTTP/1.1 200 OK" ;; esac
printf 'Content-Length: 0\r\nConnection: close\r\n\r\n'
HANDLER
: > "$work/received"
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
    --hostname="$host" --hostname-backchannel-dynamic=false --proxy-headers=xforwarded --truststore-paths=/opt/clinic.crt --spi-x509cert-lookup--provider=rfc9440 > /dev/null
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
{
    realm: {realm: "clinic", enabled: true, attributes: {}, eventsEnabled: true, revokeRefreshToken: false, enabledEventTypes: [
        ("LOGIN", "CODE_TO_TOKEN", "CLIENT_LOGIN", "REFRESH_TOKEN", "USER_INFO_REQUEST", "INTROSPECT_TOKEN", "REVOKE_GRANT", "LOGOUT", "REGISTER_NODE", "UNREGISTER_NODE") | ., . + "_ERROR"
    ]},
    keys: [
        {name: "realm key", providerId: "rsa", providerType: "org.keycloak.keys.KeyProvider", config: {priority: ["500"], algorithm: ["RS256"], privateKey: [$realm]}},
        {name: "refresh key", providerId: "hmac-generated", providerType: "org.keycloak.keys.KeyProvider", config: {priority: ["500"], algorithm: ["HS512"], kid: ["refresh"], secret: [$refresh], secretSize: ["64"]}}
    ],
    clientKey: $own, certificates: {client: $certificate, stranger: $stranger, ca: $ca},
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
        client("adapter"; {adminUrl: "http://app.example/adapter"})
    ],
    users: [
        {id: "u-ann", username: "ann", enabled: true, email: "ann@example.org", emailVerified: true, firstName: "Ann", lastName: "Müller", credentials: [{type: "password", value: "pw"}]},
        {id: "u-bob", username: "bob", enabled: true, email: "bob@example.org", firstName: "Bob", lastName: "Lee", credentials: [{type: "password", value: "pw"}]},
        {id: "u-gone", username: "gone", enabled: false, email: "gone@example.org", firstName: "G", lastName: "One", credentials: [{type: "password", value: "pw"}]},
        {id: "u-busy", username: "busy", enabled: true, email: "busy@example.org", firstName: "B", lastName: "Usy", credentials: [{type: "password", value: "pw"}], requiredActions: ["UPDATE_PASSWORD"]}
    ]
} | del(..|nulls) | "{", ([to_entries[] | (.key | tojson) + ": " + (if .value | type == "array" then "[\n" + (.value | map(tojson) | join(",\n")) + "\n]" else .value | tojson end)] | join(",\n")), "}"' > "$out/clinic.json"

admin POST "" "$(jq --arg port "$listen" '.realm + {clients, users} | walk(if type == "string" and startswith("http://app.example/told") then sub("app.example"; "app.example:" + $port) else . end)
    | .clients |= map(if .adminUrl then .adminUrl |= sub("app.example"; "app.example:" + $port) else . end)' "$out/clinic.json")"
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

# `@access:LABEL` stands for a token of an earlier step, and `@jwt:JSON` for an assertion. One that
# has the same `as` in both places is the same token.
value() {
    local text=$1 mark
    case $text in
        @jwt:*)
            mark=$(jq --raw-output '.as // ""' <<< "${text#@jwt:}")
            if [ -z "$mark" ]; then sign "${text#@jwt:}"; else printf '%s' "${held[jwt:$mark]}"; fi
            ;;
        @cert:*) printf ':%s:' "$(bare < "$work/${text#@cert:}.crt")" ;;
        @*) printf '%s' "${held[${text#@}]:-gone}" ;;
        *) printf '%s' "$text" ;;
    esac
}

# Shows the tokens in an answer as their parts. An encrypted token stays as it is.
decode='def part: gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson;
    def shown: walk(if type == "string" and test("^eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+$") then split(".") | {header: (.[0] | part), claims: (.[1] | part)} else . end);'

# What a page says: its text, the ways out of it, and the frames in it.
page() {
    tr '\n' ' ' < "$work/answer" | jq --raw-input --slurp '
        def unescaped: gsub("&amp;"; "&") | gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&quot;"; "\"") | gsub("&#39;"; "'"'"'") | gsub("&laquo;"; "«");
        def all($pattern): [match($pattern; "g").captures[0].string | unescaped | sub("^\\s+"; "") | sub("\\s+$"; "")];
        {page: (all("class=\"instruction\">([^<]*)")[0] // ""), links: all("<a (?:id=\"continue\" [^>]*)?href=\"(http://app[^\"]*)\""), frames: all("<iframe src=\"([^\"]*)\""),
         confirms: test("name=\"confirmLogout\""), code: (all("id=\"code\"[^>]*value=\"([^\"]*)\"")[0]), problem: (all("id=\"error\">([^<]*)")[0])} | del(..|nulls)'
}

# ask LABEL METHOD PATH [-h HEADER]... [-c BROWSER] [NAME=VALUE]... below the address of the realm.
# The event list of the realm is empty again afterwards.
serial=0
ask() {
    serial=$((serial + 1))
    local label=$1 method=$2 path=$3 arguments=() shown=() pairs=() jar="" pair kind
    shift 3
    while [ $# -gt 0 ]; do
        case $1 in
            -h) shown+=("$2"); if [[ $2 == *@* ]]; then arguments+=(--header "${2%%@*}$(value "@${2#*@}")"); else arguments+=(--header "$2"); fi; shift 2 ;;
            -c) jar=$2; touch "$work/jar-$jar"; arguments+=(--cookie "$work/jar-$jar" --cookie-jar "$work/jar-$jar"); shift 2 ;;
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
            confirm:*) target=${target/"{$mark}"/"$(value "@$mark")"} ;;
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
    else
        { jq . "$work/answer" 2> /dev/null || jq --raw-input --slurp . "$work/answer"; } > "$work/shown"
    fi
    [ -s "$work/shown" ] || echo '""' > "$work/shown"
    tr -d '\r' < "$work/headers" | jq --raw-input --slurp '[splits("\n") | select(test("^(content-type|cache-control|pragma|www-authenticate|location|access-control-[a-z-]+|set-cookie|allow):"; "i"))
        | [(.[:index(":")] | ascii_downcase), .[index(":") + 2:]]] | map(if .[0] == "set-cookie" then .[1] |= (.[:index("=")] + (if test("Max-Age=0") then " goes" else " comes" end)) else . end)' > "$work/kept"
    jq --raw-input --slurp '[splits("\n") | select(. != "") | split("\t") | {path: .[0], type: .[1], body: (.[2] | sub("^logout_token="; ""))}]' "$work/received" > "$work/told"
    admin GET "/clinic/events?max=100"
    mv "$work/admin" "$work/events"
    if [ "$(< "$work/events")" != "[]" ]; then admin DELETE /clinic/events; fi
    jq --null-input --compact-output --arg label "$label" --arg method "$method" --arg path "$path" --arg jar "$jar" --argjson at "$at" --argjson status "$status" \
        --argjson headers "$(printf '%s\n' "${shown[@]:-}" | jq --raw-input . | jq --slurp --compact-output 'map(select(. != ""))')" \
        --argjson form "$(for pair in "${pairs[@]:-}"; do jq --null-input --compact-output --arg pair "$pair" '$pair | if . == "" then empty else [.[:index("=")], .[index("=") + 1:]] end'; done | jq --slurp --compact-output .)" \
        --slurpfile body "$work/shown" --slurpfile kept "$work/kept" --slurpfile events "$work/events" --slurpfile told "$work/told" "$decode"'
        {do: "ask", label: $label, method: $method, path: $path, headers: $headers, form: $form, browser: $jar, at: $at, status: $status, kept: $kept[0], body: ($body[0] | shown),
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
if [ "$part" = all ]; then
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
