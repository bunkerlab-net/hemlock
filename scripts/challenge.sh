#!/usr/bin/env bash
# Sends damaged requests to every endpoint of this tree's server, and saves damaged settings and uses them. It fails
# if a server ends, gives no answer, answers with 500 or more, or needs over two seconds. Each part of the work has a
# server of its own on SQLite, so a request can only disturb its own part.
#
# Usage: scripts/challenge.sh [options of the tool]
#
# Without options it takes about two minutes and saves one of 1000 damaged settings. --share 1000 saves all of them and
# takes hours. --only TEXT takes the endpoints and settings with this text, and --parts names what to try: routes,
# settings, protocols, pages, files, storm. The last one is random: several damaged values at once, settings that are
# saved first and used later, and valid requests in a wrong order, for --minutes N. --seed N chooses the random numbers,
# and what is wrong names its --round N, which repeats it: --parts storm --seed N --round N.
#
# CHALLENGE_SHARDS says how many servers run, by default 4. CHALLENGE_BINARY names a server that is already built.
# Don't run it in CI, because its log is public and shows requests that nobody has dealt with yet.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "$0")/clean-settings.sh"
cd "$(dirname "$0")/.."
shards=${CHALLENGE_SHARDS:-4}
binary=${CHALLENGE_BINARY:-target/hemlock}
work=$(mktemp -d)
export ASSAY_ADMIN_PASSWORD=challenge
servers=()

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    for server in "${servers[@]}"; do kill "$server" 2> /dev/null || true; done
    wait
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir -p target
if [ -z "${CHALLENGE_BINARY:-}" ]; then scripts/heavy.sh blood build hemlock.main -o target/hemlock >&2; fi
scripts/heavy.sh blood build assay.challenge.main -o target/challenge >&2

# Runs a server until it is told to stop, and starts it again when it ends by itself, so that the run goes on.
serve() {
    local name=$1 child=
    trap 'kill "$child" 2> /dev/null; wait "$child"; exit 0' TERM
    while true; do
        HEMLOCK_DB_URL="sqlite:$work/$name.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=$2 HEMLOCK_HTTP_MANAGEMENT_PORT=$3 \
            HEMLOCK_HOSTNAME_DEBUG=true HEMLOCK_FEATURES=docker,authzen,openapi,spiffe HEMLOCK_OPENAPI_ENABLED=true HEMLOCK_METRICS_ENABLED=true HEMLOCK_HEALTH_ENABLED=true \
            HEMLOCK_SPI_X509CERT_LOOKUP__PROVIDER=rfc9440 HEMLOCK_PROXY_HEADERS=xforwarded HEMLOCK_PROXY_TRUSTED_ADDRESSES=127.0.0.1 HEMLOCK_SHUTDOWN_DELAY_MS=0 \
            HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=$ASSAY_ADMIN_PASSWORD "$binary" start 2>> "$work/$name.log" &
        child=$!
        wait "$child" || echo "server $name ended with status $?" >> "$work/$name.log"
        sleep 0.2
    done
}

base=$(shuf -i 20000-30000 -n 1)
runs=()
for shard in $(seq 0 $((shards - 1))); do
    port=$((base + shard * 2))
    serve "$shard" "$port" $((port + 1)) &
    servers+=($!)
done
for shard in $(seq 0 $((shards - 1))); do
    port=$((base + shard * 2))
    for _ in $(seq 100); do
        if curl -fs -m 2 -o /dev/null "http://127.0.0.1:$port/realms/master"; then break; fi
        sleep 0.1
    done
    target/challenge --port "$port" --management $((port + 1)) --shard "$shard" --shards "$shards" "$@" &
    runs+=($!)
done
status=0
for run in "${runs[@]}"; do wait "$run" || status=1; done
for shard in $(seq 0 $((shards - 1))); do cp "$work/$shard.log" "target/challenge-$shard.log"; done
grep -h -A 3 'blood trap' target/challenge-*.log || true
# The answer hides what went wrong in the database, and it must not happen.
if grep -h 'a request failed in the database' target/challenge-*.log; then status=1; fi
# The parent process starts a server again in a moment, so a request beside the fatal one may not notice.
if grep -h 'the server stopped by a fault' target/challenge-*.log; then status=1; fi
exit "$status"
