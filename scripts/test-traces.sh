#!/bin/sh
# Sends traces to a real OpenTelemetry collector over gRPC and HTTP, and checks that each arrives as one
# tree with the request, a database call and an outbound call. Needs Docker and jq.
set -eu
cd "$(dirname "$0")/.."

image=docker.io/otel/opentelemetry-collector:0.139.0@sha256:8ac5df2a931e9264667b236d65bf7591fa4ba633a7a634e6caa2f0a4fc549c07
work="$(mktemp -d)"
own=
cleanup() {
    rm -f "$work/spans.json" "$work/trees"
    rmdir "$work"
    if [ -n "$own" ]; then docker rm --force "$own" > /dev/null 2>&1 || true; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The collector writes every span to its standard output, one JSON document for each message.
config='
receivers: {otlp: {protocols: {grpc: {endpoint: 0.0.0.0:4317}, http: {endpoint: 0.0.0.0:4318}}}}
exporters: {file: {path: /dev/stdout, flush_interval: 100ms}}
service: {telemetry: {metrics: {level: none}}, pipelines: {traces: {receivers: [otlp], exporters: [file]}}}'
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
timeout 300 blood test packages/heart -k "a real collector"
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
