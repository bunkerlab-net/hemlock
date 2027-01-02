#!/usr/bin/env bash
# Measures Hemlock, and Keycloak 26.8.4 for comparison, in containers with the same processors and memory.
# docs/benchmarks.md says how to read the results.
#
# Usage: scripts/bench.sh [--seconds N] [--warmup N] [--users N] [--clients "N N"] [--image IMAGE] [--no-keycloak]
set -euo pipefail

seconds=10
warmup=20
users=1000
client_counts="1 8 32"
hemlock_image=ghcr.io/bunkerlab-net/hemlock:latest
keycloak_image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
postgres_image=docker.io/postgres:19-alpine
with_keycloak=true
while [ $# -gt 0 ]; do
    case $1 in
        --seconds) seconds=$2; shift 2 ;;
        --warmup) warmup=$2; shift 2 ;;
        --users) users=$2; shift 2 ;;
        --clients) client_counts=$2; shift 2 ;;
        --image) hemlock_image=$2; shift 2 ;;
        --no-keycloak) with_keycloak=false; shift ;;
        *) sed -n '2,5s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
    esac
done

# The server, its database and the load get processors of their own, so that none takes time from another.
server_cpus=${BENCH_SERVER_CPUS:-0-3}
database_cpus=${BENCH_DATABASE_CPUS:-4-5}
load_cpus=${BENCH_LOAD_CPUS:-6-$(($(nproc) - 1))}
if [ "$(nproc)" -lt 8 ] && [ -z "${BENCH_LOAD_CPUS:-}" ]; then
    echo "This machine has fewer than 8 processors. Set BENCH_SERVER_CPUS, BENCH_DATABASE_CPUS and BENCH_LOAD_CPUS, such as 0-1, 2 and 3." >&2
    exit 2
fi
memory=2g

cd "$(dirname "$0")/.."
name=hemlock-bench-$$
work=$(mktemp -d)
out=target/bench

cleanup() {
    docker rm -f -v "$name-server" "$name-db" > /dev/null 2>&1 || true
    docker network rm "$name" > /dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

mkdir -p "$out"
: > "$work/load.jsonl"
: > "$work/servers.jsonl"
blood build treadmill.main --release -o target/treadmill

# Everybody has the password "password", stored with Keycloak's default: Argon2id, 7 MiB, 5 iterations.
jq -n --argjson users "$users" '
    {type: "password",
     secretData: ({value: "Z78fRjflPGbYC26gomCcMYcxg56bs2S8T8Jl+fW1gn0=", salt: "3UUzllILroYN7ggEOfdTSg==", additionalParameters: {}} | tojson),
     credentialData: ({hashIterations: 5, algorithm: "argon2", additionalParameters: {hashLength: ["32"], memory: ["7168"], type: ["id"], version: ["1.3"], parallelism: ["1"]}} | tojson)} as $password
    | {realm: "bench", enabled: true, sslRequired: "none",
       clients: [
           {clientId: "bench-web", enabled: true, publicClient: true, redirectUris: ["http://127.0.0.1/done"]},
           {clientId: "bench-service", enabled: true, secret: "bench", serviceAccountsEnabled: true, standardFlowEnabled: false}],
       users: [range($users) | {username: "user\(.)", enabled: true, email: "user\(.)@example.org", emailVerified: true, firstName: "User", lastName: "\(.)", credentials: [$password]}]}' > "$work/bench-realm.json"
chmod 755 "$work"
chmod 644 "$work/bench-realm.json"
docker network create "$name" > /dev/null

start_database() {
    docker run -d --name "$name-db" --network "$name" --cpuset-cpus "$database_cpus" --memory "$memory" \
        -e POSTGRES_HOST_AUTH_METHOD=trust "$postgres_image" > /dev/null
    for _ in $(seq 120); do
        if docker exec "$name-db" pg_isready -q -h 127.0.0.1 -U postgres; then return; fi
        sleep 0.5
    done
    echo "PostgreSQL did not start" >&2
    exit 1
}

port_of() { docker port "$name-server" "$1/tcp" | sed -n '1s/.*://p'; }

# A published port can change with each start.
wait_until_ready() {
    local health
    health=$(port_of 9000)
    for _ in $(seq 30000); do
        if curl -fs -m 1 -o /dev/null "http://127.0.0.1:$health/health/ready"; then return; fi
        if [ "$(docker inspect -f '{{.State.Running}}' "$name-server")" != true ]; then break; fi
        sleep 0.01
    done
    echo "The server did not get ready:" >&2
    docker logs "$name-server" 2>&1 | sed -n '$!{h;d;};H;x;p' >&2
    exit 1
}

memory_mib() { docker stats --no-stream --format '{{.MemUsage}}' "$name-server" | sed 's/B \/.*//' | numfmt --from=iec-i --to-unit=Mi --format=%.0f; }

# load SERVER WORK TREADMILL_ARGUMENTS...
load() {
    local server=$1 work_name=$2 port clients report
    shift 2
    port=$(port_of 8080)
    if [ "$warmup" -gt 0 ]; then
        taskset -c "$load_cpus" target/treadmill --port "$port" --clients 32 --seconds "$warmup" "$@" > /dev/null || true
    fi
    for clients in $client_counts; do
        if ! report=$(taskset -c "$load_cpus" target/treadmill --port "$port" --clients "$clients" --seconds "$seconds" "$@"); then
            echo "$server failed at: $work_name with $clients clients: $report" >&2
            exit 1
        fi
        jq -c --arg server "$server" --arg work "$work_name" --argjson clients "$clients" '{server: $server, work: $work, clients: $clients} + .' <<< "$report" >> "$work/load.jsonl"
        jq -r --arg server "$server" --arg work "$work_name" --argjson clients "$clients" '"\($server): \($work), \($clients) clients: \(.per_second | round)/s, median \(.p50_ms) ms"' <<< "$report" >&2
    done
}

# measure SERVER IMAGE DOCKER_ARGUMENTS... -- COMMAND...
measure() {
    local server=$1 image=$2 began ready idle
    local options=()
    shift 2
    while [ "$1" != -- ]; do options+=("$1"); shift; done
    shift
    docker run -d --name "$name-server" --network "$name" --cpuset-cpus "$server_cpus" --memory "$memory" \
        -p 127.0.0.1::8080 -p 127.0.0.1::9000 "${options[@]}" "$image" "$@" > /dev/null
    wait_until_ready
    # The first start creates the tables and imports the realm, so the second one is measured.
    docker stop -t 60 "$name-server" > /dev/null
    docker start "$name-server" > /dev/null
    wait_until_ready
    ready=$(date +%s%N)
    began=$(date -d "$(docker inspect -f '{{.State.StartedAt}}' "$name-server")" +%s%N)
    sleep 5
    idle=$(memory_mib)

    load "$server" "Discovery document" --path /realms/bench/.well-known/openid-configuration
    load "$server" "Token for a service" --path /realms/bench/protocol/openid-connect/token --form 'grant_type=client_credentials&client_id=bench-service&client_secret=bench'
    load "$server" "Renew tokens" --sign-in bench --refresh --users "$users"
    load "$server" "Sign in with a password" --sign-in bench --users "$users"

    jq -nc --arg server "$server" --argjson start "$(((ready - began) / 1000000))" --argjson idle "$idle" --argjson loaded "$(memory_mib)" \
        '{server: $server, start_ms: $start, idle_mib: $idle, loaded_mib: $loaded}' >> "$work/servers.jsonl"
    docker rm -f -v "$name-server" "$name-db" > /dev/null 2>&1 || true
}

hemlock=(-v "$work:/import:ro" -e HEMLOCK_HOSTNAME=http://127.0.0.1:8080 -e HEMLOCK_IMPORT_DIR=/import -e HEMLOCK_IMPORT_REALM=true)

measure "Hemlock, SQLite" "$hemlock_image" "${hemlock[@]}" -e HEMLOCK_DB_URL=sqlite:bench.sqlite -- start
start_database
measure "Hemlock, PostgreSQL" "$hemlock_image" "${hemlock[@]}" -e "HEMLOCK_DB_URL=postgresql://postgres@$name-db/postgres?sslmode=disable" -- start
if $with_keycloak; then
    start_database
    measure "Keycloak, PostgreSQL" "$keycloak_image" -v "$work:/opt/keycloak/data/import:ro" \
        -e KC_HTTP_ENABLED=true -e KC_HEALTH_ENABLED=true -e KC_HOSTNAME=http://127.0.0.1:8080 \
        -e KC_DB=postgres -e KC_DB_URL_HOST="$name-db" -e KC_DB_URL_DATABASE=postgres -e KC_DB_USERNAME=postgres -- start --import-realm
fi

processor=$(sed -n 's/^model name[^:]*: //p' /proc/cpuinfo | sed -n 1p)
jq -n --arg date "$(date -u +%F)" --arg processor "$processor" --arg kernel "$(uname -sr)" \
    --arg cpus "$server_cpus" --arg memory "$memory" --argjson users "$users" --argjson seconds "$seconds" --argjson warmup "$warmup" \
    --arg hemlock "$(docker image inspect -f '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}{{.Id}}{{end}}' "$hemlock_image")" --arg keycloak "$keycloak_image" \
    --slurpfile servers "$work/servers.jsonl" --slurpfile load "$work/load.jsonl" \
    '{date: $date, processor: $processor, kernel: $kernel, server_cpus: $cpus, server_memory: $memory, users: $users, seconds: $seconds, warmup: $warmup, hemlock: $hemlock, keycloak: $keycloak, servers: $servers, load: $load}' > "$out/results.json"

jq -r '
    "Measured on \(.date) with a \(.processor), \(.kernel). Each server had the processors \(.server_cpus) and \(.server_memory) of memory, and the realm had \(.users) people. Each number comes from \(.seconds) seconds of load after \(.warmup) seconds to warm up.",
    "",
    "| Server | Start, ms | Memory when idle, MiB | Memory after the load, MiB |", "| --- | ---: | ---: | ---: |",
    (.servers[] | "| \(.server) | \(.start_ms) | \(.idle_mib) | \(.loaded_mib) |"),
    "",
    "| Work | Clients | Server | Per second | Median, ms | 99 of 100 within, ms |", "| --- | ---: | --- | ---: | ---: | ---: |",
    (.load | (map(.work) | reduce .[] as $w ([]; if index([$w]) then . else . + [$w] end)) as $order
        | to_entries | sort_by((.value.work as $w | $order | index([$w])), .value.clients, .key)[] | .value
        | "| \(.work) | \(.clients) | \(.server) | \(.per_second | round) | \(.p50_ms * 100 | round / 100) | \(.p99_ms * 100 | round / 100) |")
' "$out/results.json" | tee "$out/results.md"
