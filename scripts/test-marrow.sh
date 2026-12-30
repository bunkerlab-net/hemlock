#!/usr/bin/env bash
# Runs the tests of every package that stores something, on SQLite and on PostgreSQL 19. It fails if any of the tests
# did not really use PostgreSQL. Needs Docker.
#
# POSTGRES_CONTAINER names a running container to use, as CI does. Without it, the script starts
# one and removes it again. Arguments go to `blood test`, for example: scripts/test-marrow.sh -k lease
set -euo pipefail
cd "$(dirname "$0")/.."

container="${POSTGRES_CONTAINER:-}"
if [ -z "$container" ]; then
    container="hemlock-marrow-test-$$"
    trap 'docker rm --force "$container" > /dev/null 2>&1 || true' EXIT
    trap 'exit 130' INT TERM
    # `fsync=off` is safe here because nothing outlives the container. The container's own time limit
    # removes it if this script is killed. It covers the waits of every part for `scripts/heavy.sh`.
    docker run --detach --rm --name "$container" --publish 127.0.0.1::5432 \
        --env POSTGRES_PASSWORD=marrow --entrypoint timeout docker.io/postgres:19-alpine \
        10800 docker-entrypoint.sh postgres -c fsync=off -c max_connections=300 > /dev/null
fi

# The image starts a temporary server first, which only listens on its Unix socket.
tries=0
until docker exec "$container" pg_isready --quiet --host 127.0.0.1 --username postgres; do
    tries=$((tries + 1))
    if [ "$tries" -gt 120 ]; then
        echo "PostgreSQL did not start" >&2
        docker logs "$container" >&2
        exit 1
    fi
    sleep 0.5
done

# A container of CI also listens on IPv6, which is a second line.
port="$(docker port "$container" 5432/tcp | sed -n '1s/.*://p')"
echo "Testing on PostgreSQL 19, port $port"

# How a test takes a PostgreSQL schema of its own.
uses='let pool = \([a-z]*\.\)\{0,1\}postgres_specimen(url)?'
# GitHub runs all tests here, so that none runs twice. Other tools set `CI` too.
packages=()
if [ -z "${GITHUB_ACTIONS:-}" ]; then mapfile -t packages < <(grep -l "$uses" packages/*/src/*_tests.blood | cut -d / -f 1,2 | sort -u); fi
mapfile -t parts < <(scripts/test-parts.sh "${packages[@]}")
# With an argument such as `-k`, few tests are left, and most parts would have none.
if [ "$#" -gt 0 ]; then parts=("${packages[*]}"); fi
if [ -n "${TEST_PART:-}" ]; then
    if [ "${TEST_PART#*/}" != "${#parts[@]}" ]; then
        echo "TEST_PART is $TEST_PART, but scripts/test-parts.sh makes ${#parts[@]} parts" >&2
        exit 1
    fi
    parts=("${parts[${TEST_PART%/*} - 1]}")
fi

# Tests that need other servers, or the sources of Keycloak.
left_out=outside
if [ ! -d "${HEMLOCK_KEYCLOAK_SRC:-.tmp/ref/keycloak}" ]; then left_out+=,keycloak; fi

files=()
for part in "${parts[@]}"; do
    read -ra targets <<< "$part"
    for target in "${targets[@]}"; do if [ -d "$target" ]; then files+=("$target"/src/*_tests.blood); else files+=("$target"); fi; done
    # Blood would otherwise repeat the verdict of a run without a database.
    BLOOD_NO_VERDICT_CACHE=1 \
    HEMLOCK_TEST_PG_URL="postgres://postgres:marrow@127.0.0.1:$port/postgres?sslmode=disable" \
        scripts/heavy.sh blood test "${targets[@]}" --skip-tag "$left_out" --timeout 120 --slowest 15 "$@"
done

# Each test that uses PostgreSQL creates a schema of its own, so the server knows how many did.
used="$(docker exec "$container" psql --username postgres --tuples-only --no-align \
    --command "SELECT count(*) FROM pg_namespace WHERE nspname LIKE 't\_%'")"
expected=1
if [ "$#" -eq 0 ]; then
    expected="$(cat "${files[@]}" | grep -c "$uses")" || true
    # One test also needs a Keycloak checkout, which CI does not have.
    if [[ " ${files[*]} " == *" packages/marrow/src/keycloak_tests.blood "* ]] && [ ! -d "${HEMLOCK_KEYCLOAK_SRC:-.tmp/ref/keycloak}" ]; then
        echo "Storing Keycloak's test realms WAS NOT TESTED: set HEMLOCK_KEYCLOAK_SRC"
        expected=$((expected - 1))
    fi
fi
if [ "$used" -lt "$expected" ]; then
    echo "PostgreSQL WAS NOT TESTED: $used of $expected tests used it" >&2
    exit 1
fi
echo "$used tests used PostgreSQL"
