#!/usr/bin/env bash
# Checks the HTTPS listener of the server with a fresh certificate and curl.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
work=$(mktemp -d)
server=
cleanup() {
    status=$?
    if [ -n "$server" ]; then kill -KILL "$server" 2>/dev/null || true; fi
    if [ "$status" != 0 ] && [ -f "$work/log" ]; then tail -n 5 "$work/log" >&2; fi
    rm -rf "$work"
}
trap cleanup EXIT

mkdir -p target
blood build hemlock.main --release -o target/hemlock
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -days 1 -subj /CN=localhost \
    -addext subjectAltName=DNS:localhost -addext basicConstraints=critical,CA:FALSE -keyout "$work/private" -out "$work/public" 2>/dev/null

# The server refuses settings that it does not know, and these are for the tests.
# Port 0 asks the system for a free port, and the log names it.
export HEMLOCK_DB_URL="sqlite:$work/test.db" HEMLOCK_HOSTNAME=https://localhost HEMLOCK_HTTP_ENABLED=false
export HEMLOCK_HTTPS_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_SHUTDOWN_DELAY_MS=0
export HEMLOCK_HTTPS_CERTIFICATE_FILE="$work/public" HEMLOCK_HTTPS_CERTIFICATE_KEY_FILE="$work/private"

if HEMLOCK_HTTPS_CERTIFICATE_FILE="$work/private" timeout 10 target/hemlock start 2>"$work/refused"; then
    echo 'a key was accepted as a certificate' >&2
    exit 1
fi
grep -q 'the HTTPS certificate or its private key cannot be used' "$work/refused"

HEMLOCK_HTTPS_CIPHER_SUITES=TLS_AES_256_GCM_SHA384 target/hemlock start 2>"$work/log" &
server=$!
port=
for _ in $(seq 100); do
    port=$(jq -r 'select(."hemlock.https.port") | ."hemlock.https.port"' "$work/log" 2>/dev/null || true)
    if [ -n "$port" ]; then break; fi
    sleep 0.1
done
get() { curl --noproxy '*' --max-time 5 -sS --cacert "$work/public" -o /dev/null "$@"; }
[ "$(get -v -w '%{http_code}' "https://localhost:$port/robots.txt" 2>"$work/trace")" = 200 ]
grep -q 'TLSv1.3 / TLS_AES_256_GCM_SHA384' "$work/trace"
if get --tls-max 1.2 "https://localhost:$port/robots.txt" 2>/dev/null; then
    echo 'TLS 1.2 was accepted' >&2
    exit 1
fi
kill -TERM "$server"
wait "$server"
server=
echo 'HTTPS: TLS 1.3 with the chosen suite, a bad certificate refused, clean stop'
