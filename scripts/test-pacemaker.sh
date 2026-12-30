#!/usr/bin/env bash
# Checks the parent process of the server with real processes: a server that stops by a fault starts again, and any other
# end goes to whoever started it. The server here has a fault on demand (packages/hemlock/src/relapse.blood).
#
# RELAPSE_BINARY names a server that is already built.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
work=$(mktemp -d)
binary=${RELAPSE_BINARY:-target/relapse}
parent=
crowd=()

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    for own in "${crowd[@]}"; do kill "$own" 2> /dev/null || true; done
    if [ -n "$parent" ]; then kill "$parent" 2> /dev/null || true; fi
    wait 2> /dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [ -z "${RELAPSE_BINARY:-}" ]; then
    mkdir -p target
    scripts/heavy.sh blood build hemlock.relapse.main -o target/relapse >&2
fi

# A core dump would hold the memory of the server.
ulimit -c 0

port=$(shuf -i 20000-30000 -n 1)
export HEMLOCK_DB_URL="${RELAPSE_DB_URL:-sqlite:$work/test.db}" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=$port HEMLOCK_HTTP_MANAGEMENT_PORT=$((port + 1))
export HEMLOCK_METRICS_ENABLED=true HEMLOCK_HEALTH_ENABLED=true HEMLOCK_SHUTDOWN_DELAY_MS=0 HEMLOCK_LOG_FORMAT=ecs
export HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=pacemaker RELAPSE_FUSE=$work/fuse
token=http://127.0.0.1:$port/realms/master/protocol/openid-connect/token

fail() {
    echo "FAILED: $1" >&2
    tail -n 5 "$work/log" >&2
    exit 1
}

now_ms() { date +%s%3N; }
is_up() { curl -fs -m 2 -o /dev/null "http://127.0.0.1:$port/realms/master"; }
sign_in() { curl -fs -m 5 -o /dev/null -d grant_type=password -d client_id=admin-cli -d username=admin -d password=pacemaker "$token"; }
metric() { curl -fs -m 5 "http://127.0.0.1:$((port + 1))/metrics" | sed -n "s/^$1 //p"; }
child() { pgrep -P "$parent" || true; }

await_up() {
    for _ in $(seq 1000); do
        if is_up; then return; fi
        sleep 0.01
    done
    fail 'the server does not answer'
}

# With `calm`, the server has no fault on demand and is what people run. The thread that waits for the fault begins before
# the server listens for signals, so a stop would end the process at once.
start() {
    : > "$work/log"
    if [ "${1:-}" = calm ]; then env -u RELAPSE_FUSE "$binary" start 2>> "$work/log" &
    else "$binary" start 2>> "$work/log" & fi
    parent=$!
    await_up
}

# Waits for the parent, at most $1 seconds, and leaves its exit code in `code`.
await_end() {
    for _ in $(seq $(($1 * 100))); do
        if ! kill -0 "$parent" 2> /dev/null; then
            code=0
            wait "$parent" || code=$?
            parent=
            return
        fi
        sleep 0.01
    done
    fail "the parent still runs after $1 seconds"
}

ignite() {
    touch "$work/fuse"
    for _ in $(seq 200); do
        if [ ! -e "$work/fuse" ]; then return; fi
        sleep 0.01
    done
    fail 'the server did not see the fuse'
}

echo 'a fault while others sign in'
start
for _ in $(seq 8); do
    while true; do sign_in || true; done &
    crowd+=($!)
done
sleep 1
before=$(child)
ignite
from=$(now_ms)
until sign_in; do
    if [ $(($(now_ms) - from)) -gt 5000 ]; then fail 'nobody can sign in after a fault'; fi
done
echo "  the next sign-in took $(($(now_ms) - from)) ms"
for own in "${crowd[@]}"; do kill "$own" 2> /dev/null || true; done
crowd=()
[ "$(child)" != "$before" ] || fail 'the child is the same as before'
line=$(grep 'started again' "$work/log") || fail 'the log does not say it'
[ "$(jq -r '[."log.level", (.process.exit_code // ."process.exit_code")] | join(" ")' <<< "$line")" = 'error 101' ] || fail "the log says $line"
[ "$(metric hemlock_restarts_total)" = 1 ] || fail "the metric says $(metric hemlock_restarts_total)"
echo "  the parent takes $(sed -n 's/^VmRSS:[[:space:]]*//p' "/proc/$parent/status")"

echo 'a crash'
kill -SEGV "$(child)"
sleep 0.3
await_up
grep -q '"hemlock.signal":11' "$work/log" || fail 'the log does not name the signal'

echo 'a fault again and again, then a stop during the pause'
for turn in 3 4 5 6 7; do
    ignite
    sleep 0.05
    if [ "$turn" = 7 ]; then break; fi
    from=$(now_ms)
    await_up
    echo "  start $turn answers after $(($(now_ms) - from)) ms"
    [ "$(metric hemlock_restarts_total)" = "$turn" ] || fail "the metric says $(metric hemlock_restarts_total) and not $turn"
done
[ -z "$(child)" ] || fail 'there is no pause'
kill -TERM "$parent"
await_end 1
[ "$code" = 0 ] || fail "a stop during the pause ends with $code"

echo 'a stop'
start calm
kill -TERM "$parent"
await_end 20
[ "$code" = 0 ] || fail "a stop ends with $code"
grep -q 'hemlock stopped' "$work/log" || fail 'the server did not stop in order'

echo 'a killed child'
start calm
kill -KILL "$(child)"
await_end 2
[ "$code" = 137 ] || fail "a killed child ends with $code"

echo 'a killed parent'
start calm
orphan=$(child)
kill -KILL "$parent"
wait "$parent" 2> /dev/null || true
parent=
for _ in $(seq 2000); do
    if ! kill -0 "$orphan" 2> /dev/null; then break; fi
    sleep 0.01
done
if kill -0 "$orphan" 2> /dev/null; then
    kill -KILL "$orphan"
    fail 'the child outlives its parent'
fi
grep -q 'hemlock stopped' "$work/log" || fail 'the child did not stop in order'

echo 'a fault at the start'
code=0
from=$(now_ms)
RELAPSE_AT_START=1 timeout 10 "$binary" start 2> "$work/log" || code=$?
[ "$code" = 101 ] || fail "a fault at the start ends with $code"
[ "$(grep -c 'blood trap' "$work/log")" = 1 ] || fail 'the server started more than once'

echo 'a wrong setting'
code=0
HEMLOCK_HTTP_PORT=none timeout 10 "$binary" start 2> "$work/log" || code=$?
[ "$code" = 1 ] || fail "a wrong setting ends with $code"

echo 'The parent process does what it should.'
