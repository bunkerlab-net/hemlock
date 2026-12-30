#!/usr/bin/env bash
# Measures the release server with treadmill on SQLite, and on PostgreSQL 19 when Docker is available.
#
# Usage: scripts/bench.sh [paths] [seconds]
#
# Several paths are one argument, with spaces between them.
set -euo pipefail

paths=${1:-/robots.txt}
seconds=${2:-10}
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
root=$PWD
work=$(mktemp -d)
server=
container=

cleanup() {
    if [ -n "$server" ]; then kill -KILL "$server" 2>/dev/null || true; fi
    if [ -n "$container" ]; then docker rm -f "$container" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT

mkdir -p target
blood build hemlock.main --release -o target/hemlock
blood build treadmill.main --release -o target/treadmill

# The server refuses settings that it does not know, and these are for the tests.
# Port 0 asks the system for a free port, and the log names it. A fixed port could belong to another server.
export HEMLOCK_HOSTNAME=http://127.0.0.1 HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_SHUTDOWN_DELAY_MS=0

measure() {
    "$root/target/hemlock" start 2>"$work/server.log" &
    server=$!
    ports=
    for _ in $(seq 100); do
        ports=$(jq -r 'select(."server.port") | "\(."server.port") \(."hemlock.management.port")"' "$work/server.log" 2>/dev/null || true)
        if [ -n "$ports" ] && curl -fs -m 1 -o /dev/null "http://127.0.0.1:${ports#* }/health/ready"; then break; fi
        sleep 0.1
    done
    for path in $paths; do
        echo "$1, GET $path, $seconds s per run"
        for clients in 1 32 128; do
            printf '  %3d clients: ' "$clients"
            "$root/target/treadmill" --port "${ports% *}" --path "$path" --clients "$clients" --seconds "$seconds"
        done
    done
    kill -TERM "$server"
    wait "$server"
    server=
}

HEMLOCK_DB_URL="sqlite:$work/bench.db" measure SQLite

if docker info >/dev/null 2>&1; then
    container=$(docker run -d --rm -e POSTGRES_USER=hemlock -e POSTGRES_PASSWORD=bench -p 127.0.0.1::5432 docker.io/postgres:19-alpine)
    for _ in $(seq 60); do
        if docker exec "$container" pg_isready -q -h 127.0.0.1 -U hemlock; then break; fi
        sleep 0.5
    done
    port=$(docker port "$container" 5432 | sed 's/.*://')
    HEMLOCK_DB_URL="postgres://hemlock:bench@127.0.0.1:$port/hemlock?sslmode=disable" measure "PostgreSQL 19"
else
    echo "PostgreSQL 19: not measured, because Docker is not available"
fi
