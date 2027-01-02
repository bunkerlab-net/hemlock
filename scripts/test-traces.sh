#!/usr/bin/env bash
# Check all three signals in a real OpenTelemetry collector and stop it during logins.
#
# Pass an existing binary or let this build one. Needs Docker and jq.
set -eu
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
binary=${1:-target/hemlock}
if [ "$#" -eq 0 ]; then scripts/heavy.sh blood build hemlock.main -o "$binary"; fi

image=docker.io/otel/opentelemetry-collector:0.139.0@sha256:8ac5df2a931e9264667b236d65bf7591fa4ba633a7a634e6caa2f0a4fc549c07
work="$(mktemp -d)"
own=
server=
cleanup() {
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    rm -f "$work/spans.json" "$work/trees" "$work/records" "$work/server.log" "$work/hemlock.db"* "$work/scrape"
    rmdir "$work"
    if [ -n "$own" ]; then docker stop -t 1 "$own" > /dev/null 2>&1 || true; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The collector writes every span to its standard output, one JSON document for each message.
config='
receivers: {otlp: {protocols: {grpc: {endpoint: 0.0.0.0:4317}, http: {endpoint: 0.0.0.0:4318}}}}
exporters: {file: {path: /dev/stdout, flush_interval: 100ms}}
service:
  telemetry: {metrics: {level: none}}
  pipelines:
    traces: {receivers: [otlp], exporters: [file]}
    logs: {receivers: [otlp], exporters: [file]}
    metrics: {receivers: [otlp], exporters: [file]}'
own="$(docker run --detach --rm --memory 256m --publish 127.0.0.1::4317 --publish 127.0.0.1::4318 \
    --env CONFIG="$config" "$image" --config env:CONFIG)"

tries=0
until docker logs "$own" 2>&1 | grep -q 'Everything is ready'; do
    tries=$((tries + 1))
    if [ "$tries" -gt 60 ]; then
        echo "the collector did not start" >&2
        docker logs "$own" >&2 || true
        exit 1
    fi
    sleep 0.5
done

HEMLOCK_TEST_OTLP_GRPC_PORT="$(docker port "$own" 4317/tcp | sed -n '1s/.*://p')"
HEMLOCK_TEST_OTLP_HTTP_PORT="$(docker port "$own" 4318/tcp | sed -n '1s/.*://p')"
# Blood would otherwise repeat the verdict of a run without a collector.
BLOOD_NO_VERDICT_CACHE=1
export HEMLOCK_TEST_OTLP_GRPC_PORT HEMLOCK_TEST_OTLP_HTTP_PORT BLOOD_NO_VERDICT_CACHE
scripts/heavy.sh blood test packages/heart -k "a real collector"
sleep 1

docker logs "$own" 2> /dev/null | grep '^{"resourceSpans"' > "$work/spans.json"
for name in hemlock-grpc hemlock-http hemlock-grpc-gzip hemlock-http-gzip; do
    jq --raw-output --slurp --arg name "$name" '
        [.[].resourceSpans[] | select(any(.resource.attributes[]; .key == "service.name" and .value.stringValue == $name)) | .scopeSpans[].spans[]] as $spans
        | ($spans[] | select(.name == "GET /call/{port}")) as $root
        | ($spans | map(select(.parentSpanId == $root.spanId and .traceId == $root.traceId)) | map(.name) | sort) as $children
        | if ($spans | length) == 3 and $children == ["GET", "SELECT"] then "\($name): \($root.name) > \($children | join(", "))"
          else "\($name): wrong tree: \($spans)\n" | halt_error end
    ' "$work/spans.json" | tee -a "$work/trees"
done
if [ "$(wc -l < "$work/trees")" -ne 4 ]; then
    echo "a trace is missing" >&2
    exit 1
fi
if grep -q hunter2 "$work/spans.json"; then
    echo "a span holds a query string" >&2
    exit 1
fi

grpc=$HEMLOCK_TEST_OTLP_GRPC_PORT
http=$HEMLOCK_TEST_OTLP_HTTP_PORT
unset HEMLOCK_TEST_OTLP_GRPC_PORT HEMLOCK_TEST_OTLP_HTTP_PORT
HEMLOCK_FEATURES=opentelemetry-logs,opentelemetry-metrics \
    HEMLOCK_METRICS_ENABLED=true HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0 \
    HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false \
    HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=reader HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=login-test-value \
    HEMLOCK_HTTP_ACCESS_LOG_ENABLED=true HEMLOCK_HTTP_ACCESS_LOG_MASKED_HEADERS=X-Probe \
    HEMLOCK_HTTP_ACCESS_LOG_PATTERN='probe %m %U %s %{i,X-Probe}' \
    HEMLOCK_TELEMETRY_SERVICE_NAME=collector-proof HEMLOCK_TELEMETRY_LOGS_ENABLED=true \
    HEMLOCK_TELEMETRY_LOGS_ENDPOINT="http://127.0.0.1:$grpc" HEMLOCK_TELEMETRY_LOGS_HEADER_X_TEST=private-header \
    HEMLOCK_TELEMETRY_METRICS_ENABLED=true HEMLOCK_TELEMETRY_METRICS_INTERVAL=1s \
    HEMLOCK_TELEMETRY_METRICS_ENDPOINT="http://127.0.0.1:$http" HEMLOCK_TELEMETRY_METRICS_PROTOCOL=http/protobuf \
    "$binary" start 2>"$work/server.log" &
server=$!
for _ in $(seq 100); do
    port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$work/server.log")
    if [ -n "$port" ] && curl -fs -m 1 -o /dev/null "http://127.0.0.1:$port/realms/master"; then break; fi
    sleep 0.1
done
management=$(sed -n 's/.*"hemlock.management.port":\([0-9]*\).*/\1/p' "$work/server.log")
login() {
    curl -fsS --max-time 1 -o /dev/null -H 'X-Probe: private-value' \
        -d 'client_id=admin-cli&grant_type=password&username=reader&password=login-test-value' \
        "http://127.0.0.1:$port/realms/master/protocol/openid-connect/token"
}
login
logged='probe POST /realms/master/protocol/openid-connect/token 200 ***'
for _ in $(seq 30); do
    docker logs "$own" 2>/dev/null >"$work/records"
    if grep -Fq "$logged" "$work/records" && grep -q http_server_requests_seconds "$work/records"; then break; fi
    sleep 0.2
done
grep -Fq "$logged" "$work/server.log"
if grep -qE 'private-value|private-header|login-test-value' "$work/server.log" "$work/records"; then
    echo "an unmasked field escaped" >&2
    exit 1
fi
jq -es --arg line "$logged" '
    def proof: any(.resource.attributes[]; .key == "service.name" and .value.stringValue == "collector-proof");
    any(.[].resourceLogs[]? | select(proof) | .scopeLogs[].logRecords[]; .body.stringValue == $line)
    and any(.[].resourceMetrics[]? | select(proof) | .scopeMetrics[].metrics[];
        .name == "http_server_requests_seconds" and any(.histogram.dataPoints[]; (.count | tonumber) > 0))
' "$work/records" >/dev/null

docker stop -t 1 "$own" >/dev/null
own=
login
# Sender retries after 1, 2, 4 and 8 seconds. Only then is a failed batch lost.
for _ in $(seq 50); do
    curl -fsS -m 1 "http://127.0.0.1:$management/metrics" >"$work/scrape"
    if [ "$(grep -cE '^hemlock_(logs|metric_points)_lost_total [1-9]' "$work/scrape")" -eq 2 ]; then break; fi
    sleep 0.5
done
login
grep -E '^hemlock_(logs|metric_points)_(sent|lost)_total ' "$work/scrape"
test "$(grep -cE '^hemlock_(logs|metric_points)_(sent|lost)_total [1-9]' "$work/scrape")" -eq 4
