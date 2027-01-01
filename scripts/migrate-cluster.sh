#!/usr/bin/env bash
# Both moves of docs/migration.md in a Kind cluster, with the operator of Keycloak 26.8.4 and `hemlock migrate` as a Job: into
# a namespace beside Keycloak, back again, and then in place. Somebody who signed in at Keycloak has to stay signed in, and the
# script measures how long nobody could.
#
# Usage: scripts/migrate-cluster.sh [CLUSTER]
#
# Needs kind, kubectl, helm, docker, curl and jq, and the network for the resources of Keycloak. OPERATOR_BINARY can name a
# binary of Hemlock that links to glibc, in place of a new build.
set -euo pipefail
cd "$(dirname "$0")/.."
set -- "${1:-move}"
declare cluster context image
# shellcheck disable=SC1091
. scripts/kind-context.sh
# shellcheck disable=SC1091
. scripts/operator-kind.sh
resources='https://github.com/keycloak/keycloak-k8s-resources/kubernetes?ref=26.8.4'
database_image=docker.io/postgres:19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8
scratch=$(mktemp -d)
forward=

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    if [ -n "$forward" ]; then kill "$forward" 2> /dev/null || true; fi
    if [ -n "${KEEP:-}" ]; then echo "kept the cluster $cluster" >&2; else delete_cluster || true; fi
    rm -rf "$scratch"
}
passed=0 failed=0
check() {
    if "${@:2}"; then passed=$((passed + 1)); else
        failed=$((failed + 1))
        echo "FAILED: $1"
    fi
}
same() { [ "$1" = "$2" ] || { echo "  '${1:0:300}' is not '$2'"; return 1; }; }
has() { [[ "$1" == *"$2"* ]] || { echo "  '${1:0:300}' has no '$2'"; return 1; }; }

new_cluster
trap cleanup EXIT
build_image
load_image

port=18480
base=http://127.0.0.1:$port
realm=$base/realms/garden
# open NAMESPACE: sends the address of the servers to this namespace, as a gateway would.
open() {
    if [ -n "$forward" ]; then kill "$forward" 2> /dev/null || true; wait "$forward" 2> /dev/null || true; fi
    kubectl --kubeconfig "$KUBECONFIG" --context "$context" -n "$1" port-forward service/login-service "$port:8080" > /dev/null 2>&1 &
    forward=$!
}
answers() { for _ in $(seq 600); do if curl -fs -m 2 -o /dev/null "$base/realms/master"; then return; fi; sleep 0.2; done; echo 'nobody answers' >&2; return 1; }
now() { date +%s; }

for space in keycloak target; do
    k create namespace "$space"
    k -n "$space" create secret generic database --from-literal=username=owner --from-literal=password="$(openssl rand -hex 16)"
    jq -n --arg image "$database_image" '{apiVersion: "v1", kind: "List", items: [
        {apiVersion: "apps/v1", kind: "Deployment", metadata: {name: "database"}, spec: {selector: {matchLabels: {app: "database"}}, template: {metadata: {labels: {app: "database"}}, spec: {containers: [
            {name: "postgres", image: $image, readinessProbe: {exec: {command: ["pg_isready", "-h", "127.0.0.1", "-U", "owner"]}, periodSeconds: 1},
             env: [{name: "POSTGRES_DB", value: "accounts"}, ("USER username", "PASSWORD password" | split(" ") | {name: "POSTGRES_\(.[0])", valueFrom: {secretKeyRef: {name: "database", key: .[1]}}})]}]}}}},
        {apiVersion: "v1", kind: "Service", metadata: {name: "database"}, spec: {selector: {app: "database"}, ports: [{port: 5432}]}}]}' | k -n "$space" create -f -
done
for space in keycloak target; do k -n "$space" rollout status deploy/database --timeout=240s; done
k apply --server-side -k "$resources" -n keycloak
k -n keycloak rollout status deploy/keycloak-operator --timeout=300s
jq -n --arg url "$base" '{apiVersion: "k8s.keycloak.org/v2beta1", kind: "Keycloak", metadata: {name: "login"}, spec: {instances: 1, http: {httpEnabled: true}, hostname: {hostname: $url}, ingress: {enabled: false},
    db: {vendor: "postgres", host: "database", database: "accounts", usernameSecret: {name: "database", key: "username"}, passwordSecret: {name: "database", key: "password"}}}}' | k -n keycloak create -f -
k -n keycloak wait --for=condition=Ready kc/login --timeout=400s
open keycloak
answers
secret() { k -n keycloak get secret login-initial-admin -o json | jq -r ".data.$1 | @base64d"; }
ADMIN=$(secret username) PASSWORD=$(secret password) scripts/operator-migration-fill.sh "$base" > /dev/null
token=$(curl -fsS "$base/realms/master/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=password --data-urlencode "username=$(secret username)" --data-urlencode "password=$(secret password)" | jq -r .access_token)
park=$(curl -fsS -H "Authorization: Bearer $token" "$base/admin/realms/garden/clients?clientId=park" | jq -r '.[0].id')
curl -fsS -X PUT -H "Authorization: Bearer $token" -H 'Content-Type: application/json' -d '{"redirectUris": ["http://localhost/back"]}' "$base/admin/realms/garden/clients/$park"

# A browser, as in scripts/migrate-e2e.sh.
authorize() { curl -fsS -b "$1" -c "$1" -w '\n%{redirect_url}' --get "$realm/protocol/openid-connect/auth" -d client_id=park -d response_type=code -d scope=openid -d redirect_uri=http://localhost/back; }
form_of() { tr '\n' ' ' | grep -o '<form[^>]*id="kc-form-login"[^>]*>' | sed -n 's/.*action="\([^"]*\)".*/\1/p' | sed -n '1s/&amp;/\&/gp'; }
code_of() { sed -n '$s/.*[?&]code=\([^&]*\).*/\1/p'; }
trade() { curl -sS "$realm/protocol/openid-connect/token" -d client_id=park -d grant_type=authorization_code -d redirect_uri=http://localhost/back --data-urlencode "code=$1"; }
refresh() { curl -sS "$realm/protocol/openid-connect/token" -d client_id=park -d grant_type=refresh_token --data-urlencode "refresh_token=$1"; }
sign_in() {
    local form address
    form=$(authorize "$1" | form_of)
    form=$(curl -fsS -b "$1" -c "$1" "$form" -d username=ivy | form_of)
    address=$(curl -fsS -b "$1" -c "$1" -o /dev/null -w '%{redirect_url}' "$form" -d username=ivy -d password=Garden-123)
    trade "$(code_of <<< "$address")"
}
stays() {
    local tokens
    tokens=$(trade "$(code_of <<< "$(authorize "$scratch/$1.jar")")")
    check "the browser of $1 is still signed in" has "$tokens" access_token
    check "the refresh token of $1 still works" has "$(refresh "$2")" access_token
}

# A user who can only read, and its password in the namespaces that copy.
word=$(openssl rand -hex 16)
k -n keycloak exec -i deploy/database -- psql -q -v ON_ERROR_STOP=1 -v word="$word" -U owner accounts << 'SQL'
CREATE ROLE hemlock_reader LOGIN PASSWORD :'word';
GRANT CONNECT ON DATABASE accounts TO hemlock_reader;
GRANT USAGE ON SCHEMA public TO hemlock_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO hemlock_reader;
CREATE DATABASE destination;
SQL
for space in keycloak target; do printf %s "$word" | k -n "$space" create secret generic keycloak-reader --from-file=password=/dev/stdin; done
# copy NAMESPACE DATABASE JOB: one run of `hemlock migrate` in a pod without a token for the API.
copy() {
    jq -n --arg image "$image" --arg database "$2" --arg name "$3" '{apiVersion: "batch/v1", kind: "Job", metadata: {name: $name}, spec: {backoffLimit: 0, template: {spec: {
        automountServiceAccountToken: false, restartPolicy: "Never", containers: [{name: "migrate", image: $image, args: ["migrate"], env: [
            {name: "HEMLOCK_DB_URL_HOST", value: "database"}, {name: "HEMLOCK_DB_URL_DATABASE", value: $database},
            ("username", "password" | {name: ("HEMLOCK_DB_" + ascii_upcase), valueFrom: {secretKeyRef: {name: "database", key: .}}}),
            {name: "HEMLOCK_MIGRATE_FROM_URL_HOST", value: "database.keycloak"}, {name: "HEMLOCK_MIGRATE_FROM_URL_DATABASE", value: "accounts"},
            {name: "HEMLOCK_MIGRATE_FROM_USERNAME", value: "hemlock_reader"},
            {name: "HEMLOCK_MIGRATE_FROM_PASSWORD", valueFrom: {secretKeyRef: {name: "keycloak-reader", key: "password"}}}]}]}}}}' | k -n "$1" create -f - > /dev/null
    for _ in $(seq 600); do
        case $(k -n "$1" get job "$3" -o jsonpath='{.status.succeeded}/{.status.failed}') in 1/*) break ;; */1) k -n "$1" logs "job/$3"; return 1 ;; esac
        sleep 0.2
    done
    k -n "$1" logs "job/$3" | grep -o 'copied the realm.*' | cut -c1-160
}
stop_keycloak() {
    k -n keycloak scale deploy/keycloak-operator --replicas=0
    k -n keycloak wait --for=delete pod -l app.kubernetes.io/name=keycloak-operator --timeout=3m
    k -n keycloak scale sts/login --replicas=0
    k -n keycloak wait --for=delete pod/login-0 --timeout=3m
}

echo '== Side by side'
ada=$(sign_in "$scratch/ada.jar")
check 'somebody signed in at Keycloak' has "$ada" access_token
copy target accounts first
helm --kubeconfig "$KUBECONFIG" --kube-context "$context" install hemlock-operator deploy/operator -n target --skip-crds --set-string image="$image" > /dev/null
k -n keycloak get kc login -o json | jq '{apiVersion, kind, metadata: {name: .metadata.name}, spec} | del(.spec.image, .spec.unsupported, .spec.startOptimized)' | k -n target create -f -
k -n target wait --for=condition=Ready kc/login --timeout=4m
# Somebody signs in after the first copy, so only the last one can bring them.
late=$(sign_in "$scratch/late.jar")
begin=$(now)
stop_keycloak > /dev/null
stopped=$(now)
copy target accounts last
open target
answers
side=$(($(now) - begin))
echo "nobody could sign in for $side s: $((stopped - begin)) s until Keycloak had stopped, $((side - stopped + begin)) s for the last copy and the switch"
stays ada "$(jq -r .refresh_token <<< "$ada")"
stays late "$(jq -r .refresh_token <<< "$late")"
check 'the pod of the copy has no token for the API' same "$(k -n target get pod -l job-name=last -o json | jq '[.items[0].spec.containers[0].volumeMounts // [] | .[] | select(.mountPath | contains("serviceaccount"))] | length')" 0

echo '== Back to Keycloak'
k -n target delete kc login --wait=true > /dev/null
k -n keycloak scale deploy/keycloak-operator --replicas=1
k -n keycloak wait --for=create pod/login-0 --timeout=3m
k -n keycloak wait --for=condition=Ready pod/login-0 --timeout=4m
open keycloak
answers
bo=$(sign_in "$scratch/bo.jar")
check 'somebody can sign in at Keycloak again' has "$bo" access_token

echo '== In place'
copy keycloak destination before
late=$(sign_in "$scratch/later.jar")
begin=$(now)
stop_keycloak > /dev/null
stopped=$(now)
copy keycloak destination final
copied=$(now)
k -n keycloak patch kc login --type=merge -p '{"metadata": {"annotations": {"operator.keycloak.org/adopt": "true"}}, "spec": {"image": null, "unsupported": null, "startOptimized": null, "db": {"database": "destination"}}}'
helm --kubeconfig "$KUBECONFIG" --kube-context "$context" install hemlock-operator deploy/operator -n keycloak --skip-crds --set-string image="$image" > /dev/null
k -n keycloak wait --for=create pod/login-0 --timeout=3m
k -n keycloak wait --for=condition=Ready pod/login-0 --timeout=3m
open keycloak
answers
place=$(($(now) - begin))
echo "no server was ready for $place s: $((stopped - begin)) s until Keycloak had stopped, $((copied - stopped)) s for the last copy, $((begin + place - copied)) s until Hemlock was ready"
check 'the server is Hemlock' same "$(k -n keycloak get pod login-0 -o jsonpath='{.spec.containers[0].image}')" "$image"
stays bo "$(jq -r .refresh_token <<< "$bo")"
stays later "$(jq -r .refresh_token <<< "$late")"

echo "$passed checks passed, $failed failed"
[ "$failed" = 0 ]
