#!/usr/bin/env bash
# Measures decisions and filtered lists of `lymph` with many resources, policies and users, in a release build. It uses
# SQLite, and PostgreSQL 19 when Docker is available. It prints the shortest of three times.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
container=

cleanup() {
    if [ -n "$container" ]; then docker rm --force "$container" > /dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT

mkdir -p target
scripts/heavy.sh blood build treadmill.authorization.main --release -o target/bench-lymph

echo "SQLite"
timeout 900 target/bench-lymph "$work/bench.db" "$@"

if ! docker info > /dev/null 2>&1; then
    echo "PostgreSQL 19: not measured, because Docker is not available"
    exit
fi
# The container's own time limit removes it if this script is killed.
container=$(docker run --detach --rm --publish 127.0.0.1::5432 --env POSTGRES_HOST_AUTH_METHOD=trust \
    --entrypoint timeout docker.io/postgres:19-alpine 1200 docker-entrypoint.sh postgres)
tries=0
until docker exec "$container" pg_isready --quiet --host 127.0.0.1 --username postgres; do
    tries=$((tries + 1))
    if [ "$tries" -gt 120 ]; then
        echo "PostgreSQL did not start" >&2
        exit 1
    fi
    sleep 0.5
done
port=$(docker port "$container" 5432/tcp | sed -n '1s/.*://p')
echo "PostgreSQL 19"
timeout 900 target/bench-lymph "postgresql://postgres@127.0.0.1:$port/postgres?sslmode=disable" "$@"
