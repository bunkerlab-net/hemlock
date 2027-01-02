#!/usr/bin/env bash
# Logs in with real client certificates through a real nginx, which passes them on, and checks who is refused. The lists
# of revoked certificates come from the same nginx, and the answers about single ones from `openssl ocsp`.
#
# Usage: scripts/test-certificates.sh. It needs Docker, curl, jq and OpenSSL 3.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
if [ "${1:-}" != --built ]; then
    mkdir -p target
    scripts/heavy.sh blood build hemlock.main -o target/hemlock
    exec timeout 240 bash scripts/test-certificates.sh --built
fi
image=docker.io/library/nginx:1.31-alpine@sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8
mkdir -p .tmp
work=$(mktemp -d "$PWD/.tmp/certificates.XXXXXXXX")
proxy='' server='' responder='' line=''

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    status=$?
    trap - EXIT
    if [ "$status" -ne 0 ]; then
        echo "The check failed${line:+ at line $line}." >&2
        for own in "$work"/*.said "$work/log"; do if [ -f "$own" ]; then tail -n 8 "$own" >&2; fi; done
    fi
    if [ -n "$proxy" ]; then docker rm -f "$proxy" > /dev/null 2>&1 || true; fi
    for own in $server $responder; do kill "$own" 2> /dev/null || true; wait "$own" 2> /dev/null || true; done
    rm -rf "$work"
    exit "$status"
}
trap cleanup EXIT
trap 'line=$LINENO' ERR
trap 'exit 130' INT TERM

# free_port. Prints a port of this machine that nobody has.
free_port() {
    local own
    while own=$(shuf -i 20000-30000 -n 1); (: < "/dev/tcp/127.0.0.1/$own") 2> /dev/null; do :; done
    echo "$own"
}
front=$(free_port) back=$(free_port) lists=$(free_port) answers=$(free_port)

scripts/pki.sh "$work/pki" "http://127.0.0.1:$lists"
cd "$work/pki"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=localhost -addext 'subjectAltName=IP:127.0.0.1' \
    -keyout front.key -out front.crt 2> /dev/null
# nginx passes on only the certificate itself, so Hemlock has to know the authority between it and the root.
cat trust.crt chain.crt > authorities.crt
openssl ocsp -index issuing.d/index -port "$answers" -CA issuing.crt -rsigner answers.crt -rkey answers.key -ndays 1 > ../responder.said 2>&1 &
responder=$!
cd - > /dev/null

# nginx is on the network of this machine, and calls Hemlock from an address that nobody else uses.
cat > "$work/nginx.conf" << END
pid /tmp/nginx.pid;
events {}
http {
    access_log off;
    large_client_header_buffers 4 16k;
    server {
        listen 127.0.0.1:$front ssl;
        ssl_certificate /pki/front.crt;
        ssl_certificate_key /pki/front.key;
        ssl_verify_client optional_no_ca;
        location / {
            proxy_pass http://127.0.0.1:$back;
            proxy_bind 127.0.0.2;
            proxy_set_header Host \$http_host;
            proxy_set_header X-Forwarded-For \$remote_addr;
            proxy_set_header X-Forwarded-Proto https;
            proxy_set_header X-Forwarded-Host \$http_host;
            proxy_set_header ssl-client-cert \$ssl_client_escaped_cert;
        }
    }
    server {
        listen 127.0.0.1:$lists;
        location /lists/ { root /pki; }
        location /ocsp { proxy_pass http://127.0.0.1:$answers/; }
    }
}
END
proxy=$(docker run --rm -d --memory 256m --network host -v "$work/nginx.conf:/etc/nginx/nginx.conf:ro" -v "$work/pki:/pki:ro" --entrypoint timeout "$image" 220 nginx -g 'daemon off;')

: > "$work/log"
HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=$back HEMLOCK_HTTP_MANAGEMENT_PORT=0 \
    HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=admin HEMLOCK_PROXY_HEADERS=xforwarded HEMLOCK_PROXY_TRUSTED_ADDRESSES=127.0.0.2 \
    HEMLOCK_SPI_X509CERT_LOOKUP__PROVIDER=nginx HEMLOCK_SPI_X509CERT_LOOKUP__NGINX__SSL_CLIENT_CERT=ssl-client-cert HEMLOCK_TRUSTSTORE_PATHS="$work/pki/authorities.crt" \
    timeout 230 target/hemlock start 2> "$work/log" &
server=$!
base=https://127.0.0.1:$front
ask() { curl -m 20 -sS --cacert "$work/pki/front.crt" "$@"; }
for _ in $(seq 150); do
    if ask -f -o /dev/null "$base/realms/master" 2> /dev/null; then break; fi
    sleep 0.1
done

token=$(ask -f -d grant_type=password -d client_id=admin-cli -d username=admin -d password=admin "$base/realms/master/protocol/openid-connect/token" | jq -er .access_token)
api() { ask -f -H "Authorization: Bearer $token" -H 'Content-Type: application/json' "$@"; }
api -d '{"realm":"ward","enabled":true,
    "users":[{"username":"ann","enabled":true,"email":"ann@clinic.test","firstName":"Ann","lastName":"Lee"},{"username":"bob","enabled":true,"email":"bob@clinic.test","firstName":"Bob","lastName":"Lee"}]}' "$base/admin/realms"

# made OPTIONS... Prints the id of what a request makes.
made() { api -o /dev/null -D - "$@" | sed -n 's|^[Ll]ocation: .*/\([^/]*\)\r$|\1|p'; }
realm=$base/admin/realms/ward

# gate CLIENT SETTINGS. A client whose users come in with a certificate, by the browser or with the direct grant.
gate() {
    local kind step flow config bindings='{}' settings
    settings=$(jq -n --argjson more "$2" '{"x509-cert-auth.mapping-source-selection": "Subject'"'"'s Alternative Name E-mail", "x509-cert-auth.casubjectdn": "CN=Clinic Root,O=Clinic,C=DE",
        "x509-cert-auth.confirmation-page-disallowed": "true"} + $more')
    for kind in browser direct_grant; do
        step=auth-x509-client-username-form
        if [ "$kind" = direct_grant ]; then step=direct-grant-auth-x509-username; fi
        flow=$(made -d "{\"alias\":\"$1 $kind\",\"providerId\":\"basic-flow\",\"topLevel\":true,\"builtIn\":false}" "$realm/authentication/flows")
        step=$(made -d "{\"authenticator\":\"$step\",\"requirement\":\"REQUIRED\",\"parentFlow\":\"$flow\",\"priority\":10}" "$realm/authentication/executions")
        config=$(jq -n --arg alias "$1 $kind" --argjson config "$settings" '{$alias, $config}')
        api -o /dev/null -d "$config" "$realm/authentication/executions/$step/config"
        bindings=$(jq --arg kind "$kind" --arg flow "$flow" '.[$kind] = $flow' <<< "$bindings")
    done
    api -d "$(jq -n --arg id "$1" --argjson flows "$bindings" '{clientId: $id, publicClient: true, directAccessGrantsEnabled: true, redirectUris: ["https://app.test/*"],
        authenticationFlowBindingOverrides: $flows}')" "$realm/clients"
}
gate lists '{"x509-cert-auth.crl-checking-enabled": "true", "x509-cert-auth.crldp-checking-enabled": "true"}'
gate answers '{"x509-cert-auth.ocsp-checking-enabled": "true"}'

# as NAME OPTIONS... A request with the certificate of somebody.
as() { local name=$1; shift; ask --cert "$work/pki/$name.crt" --key "$work/pki/$name.key" "$@"; }
tokens=$base/realms/ward/protocol/openid-connect/token
grant=(-d grant_type=password -d scope=openid)

# let_in CLIENT NAME
let_in() {
    as "$2" "${grant[@]}" -d "client_id=$1" "$tokens" > "$work/grant.said"
    [ "$(jq -r '.access_token | split(".")[1] | gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson | .preferred_username' "$work/grant.said")" = "$2" ]
}
# refused WORDS OPTIONS... A request for tokens that fails and says this.
refused() {
    local words=$1
    shift
    "$@" "${grant[@]}" > "$work/refused.said"
    if jq -e .access_token "$work/refused.said" > /dev/null 2>&1; then echo "somebody got in and should not: $words" >&2; return 1; fi
    grep -qF "$words" "$work/refused.said"
}

let_in lists ann
let_in answers ann
login="$base/realms/ward/protocol/openid-connect/auth?client_id=lists&response_type=code&scope=openid&redirect_uri=https%3A%2F%2Fapp.test%2F"
as ann -o /dev/null -c "$work/jar" -w '%{redirect_url}' "$login" > "$work/browser.said"
grep -q '^https://app.test/?.*code=' "$work/browser.said"
echo 'ok: a valid certificate lets its user in, in a browser and with the direct grant'

refused 'has been revoked' as bob -d client_id=lists "$tokens"
refused 'been revoked' as bob -d client_id=answers "$tokens"
as bob -o "$work/bob.said" -c "$work/jar.bob" -w '%{redirect_url}' "$login" > "$work/browser.said"
if grep -q 'code=' "$work/browser.said"; then exit 1; fi
echo 'ok: a revoked certificate is refused by the list and by the responder'

missing='X509 client certificate is missing.'
refused "$missing" as twin -d client_id=lists "$tokens"
# nginx refuses this one itself.
refused 'The SSL certificate error' as late -d client_id=lists "$tokens"
refused "$missing" as deep -d client_id=lists "$tokens"
echo 'ok: another authority with the same names, an old certificate and one of an unknown authority are refused'

# What nginx would send for ann, from somebody without her key.
stolen="ssl-client-cert: $(jq -sRr @uri "$work/pki/ann.crt")"
refused "$missing" ask -d client_id=lists "$tokens"
refused "$missing" ask -H "$stolen" -d client_id=lists "$tokens"
refused "$missing" ask -H "$stolen" -d client_id=lists "http://127.0.0.1:$back/realms/ward/protocol/openid-connect/token"
echo 'ok: the header counts only from nginx'

# The authority takes back the certificate of ann. The list that Hemlock has still counts.
cd "$work/pki"
openssl ca -batch -config issuing.d/settings -revoke ann.crt 2> ../revoke.said
openssl ca -batch -config issuing.d/settings -gencrl -crldays 30 -out lists/new.txt 2>> ../revoke.said
openssl crl -in lists/new.txt -outform DER -out lists/issuing.crl
cd - > /dev/null
let_in lists ann
api -X POST "$realm/clear-crl-cache"
refused 'has been revoked' as ann -d client_id=lists "$tokens"
echo 'ok: a new list counts as soon as an administrator empties the cache'
