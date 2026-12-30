#!/usr/bin/env bash
# A disposable single-node cluster. Never consult the caller's kubeconfig.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .tmp
# shellcheck source=/dev/null
. scripts/kind-context.sh hemlock-operator
# shellcheck source=/dev/null
. scripts/operator-kind.sh
declare context cluster first password dbpass image
space=default
scratch=$(mktemp -d .tmp/operator.XXXXXXXX)
forward=

cleanup() {
    if [[ -n $forward ]]; then kill "$forward" 2>/dev/null || true; fi
    if [[ $created == yes ]]; then delete_cluster; fi
    rm -f "$scratch/hemlock" "$scratch/forward"
    rm -f "$scratch/private" "$scratch/public" "$scratch/monitor.yaml"
    rmdir "$scratch"
}
created=no
trap cleanup EXIT
build_image
postgres=$(yq '.spec.template.spec.containers[0].image | select(. != null)' deploy/operator/examples/database.yaml)
new_cluster
created=yes
load_image
trap 'k get pod,job,sts; k logs -l app=hemlock-operator --tail=8' ERR
curl -fsSL --max-time 60 https://raw.githubusercontent.com/prometheus-operator/prometheus-operator/v0.83.0/example/prometheus-operator-crd/monitoring.coreos.com_servicemonitors.yaml -o "$scratch/monitor.yaml"
echo "015d587a7d248c36d4d18fca87b92d2a82b5811371e361c2e5574f0a7d917acb  $scratch/monitor.yaml" | sha256sum -c -
k create -f "$scratch/monitor.yaml"
k wait --for=condition=Established crd/servicemonitors.monitoring.coreos.com --timeout=60s
install_operator
k create -f deploy/operator/examples/server.yaml
operator_ready
k get service/example-service service/example-discovery ingress/example-ingress networkpolicy/example-network-policy secret/example-initial-admin -o name

# Use BusyBox from the PostgreSQL image already on the node. Both clients start outside the server namespace.
k create namespace clients
for role in gateway outsider; do
    k -n clients run "$role" --labels="role=$role" --image="$postgres" --restart=Never --command -- /bin/busybox sleep 1200
done
k -n clients wait --for=condition=Ready pods --all --timeout=60s
request() {
    k -n clients exec "$1" -- /bin/busybox wget -q -T 3 -O - "http://example-service.default.svc:$2"
}
request outsider 8080/robots.txt >/dev/null
request outsider 9000/health/ready >/dev/null
k patch kc/example --type=merge -p '{"spec":{"networkPolicy":{"http":[{"namespaceSelector":{"matchLabels":{"kubernetes.io/metadata.name":"clients"}},"podSelector":{"matchLabels":{"role":"gateway"}}}]}}}'
k wait --for=jsonpath='{.spec.ingress[0].from[0].podSelector.matchLabels.role}'=gateway networkpolicy/example-network-policy --timeout=60s
blocked() {
    for _ in {1..6}; do
        if ! request outsider 8080/robots.txt >/dev/null 2>&1; then return 0; fi
        sleep 1
    done
    return 1
}
blocked || { echo 'Kind did not enforce the peer rule' >&2; exit 1; }
request gateway 8080/robots.txt >/dev/null
request outsider 9000/health/ready >/dev/null
echo 'Default access and restricted HTTP peers passed'

import_shop
signin() {
    local address scheme=${1:-http} port=8080
    local -a trust=()
    if [[ $scheme == https ]]; then
        port=8443
        trust=(--cacert "$scratch/public" --pinnedpubkey "sha256//$(openssl x509 -in "$scratch/public" -pubkey -noout | openssl pkey -pubin -outform DER | openssl dgst -sha256 -binary | openssl base64 -A)")
    fi
    local_cluster
    kubectl --kubeconfig "$KUBECONFIG" --context "$context" port-forward --address 127.0.0.1 service/example-service ":$port" >"$scratch/forward" &
    forward=$!
    for _ in {1..100}; do
        address=$(awk '/Forwarding from/{print $3; exit}' "$scratch/forward")
        [[ -n $address ]] && break
        sleep 0.1
    done
    [[ $address == 127.0.0.1:* ]]
    printf '%s' "$password" | curl --noproxy '*' -fsS --max-time 20 --connect-to "localhost:$port:$address" "${trust[@]}" \
        --data 'grant_type=password&client_id=till&username=ann' --data-urlencode password@- \
        "$scheme://localhost:$port/realms/shop/protocol/openid-connect/token" | jq -e '.access_token | type == "string"' >/dev/null
    kill "$forward"
    wait "$forward" || true
    forward=
    echo "Signed in to shop over $scheme"
}
signin
k scale kc/example --replicas=2
k wait --for=jsonpath='{.status.instances}'=2 kc/example --timeout=180s
operator_ready
update_shop
signin
[[ $(leader) == "$first" ]]
k delete pod "$first" --wait=true
for _ in {1..40}; do
    replacement=$(leader)
    [[ -n $replacement && $replacement != "$first" ]] && break
    sleep 2
done
[[ -n $replacement && $replacement != "$first" ]]
k scale kc/example --replicas=1
k wait --for=jsonpath='{.status.instances}'=1 kc/example --timeout=180s
operator_ready
signin

certificate() {
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -days 1 -subj /CN=localhost \
        -addext subjectAltName=DNS:localhost -addext basicConstraints=critical,CA:FALSE -keyout "$scratch/private" -out "$scratch/public" 2>/dev/null
    k create secret tls endpoint --cert="$scratch/public" --key="$scratch/private" --dry-run=client -o json | k apply --server-side -f -
}
certificate
k patch kc/example --type=merge -p '{"spec":{"http":{"httpEnabled":false,"tlsSecret":"endpoint"},"hostname":{"hostname":"https://localhost:8443"}}}'
k wait --for=jsonpath='{.spec.template.spec.containers[0].ports[0].containerPort}'=8443 sts/example --timeout=180s
k rollout status sts/example --timeout=240s
operator_ready
signin https
k get pod example-0 -o json | jq -e '.spec.containers[0] | [.startupProbe,.readinessProbe,.livenessProbe] | all(.httpGet.scheme=="HTTP" and .httpGet.port=="management")' >/dev/null
for path in started live ready; do request outsider "9000/health/$path" >/dev/null; done
metrics=$(k get servicemonitor/example -o json | jq -er '.spec.endpoints[0] | select(.scheme=="http" and .port=="management").path')
request outsider "9000$metrics" | grep -E '^hemlock_database_up 1(\.0+)?$' >/dev/null
echo 'Probes and ServiceMonitor endpoint passed over plain HTTP with application TLS'
generation=$(k get sts/example -o jsonpath='{.metadata.generation}')
old=$(k get pod example-0 -o jsonpath='{.metadata.uid}')
certificate
k wait --for=jsonpath='{.metadata.generation}'="$((generation + 1))" sts/example --timeout=120s
k rollout status sts/example --timeout=240s
operator_ready
[[ $(k get pod example-0 -o jsonpath='{.metadata.uid}') != "$old" ]]
signin https
echo 'Replacement certificate served by a new pod'
diagnostics=$(k logs -l app=hemlock-operator --tail=-1; k get events -o json; k get kc,keycloakrealmimports -o json | jq '.items[].status')
if [[ $diagnostics == *"$password"* || $diagnostics == *"$dbpass"* ]]; then
    echo 'Credential found in diagnostics' >&2; exit 1
fi
k delete -f deploy/operator/examples/realm.yaml -f deploy/operator/examples/server.yaml
k wait --for=delete sts/example job/shop job/example-update-job service/example-service service/example-discovery ingress/example-ingress networkpolicy/example-network-policy secret/example-initial-admin secret/example-shop-realm --timeout=120s
k delete -f deploy/operator/examples/database.yaml
k delete secret login database endpoint
k delete namespace clients
k delete -f "$scratch/monitor.yaml"
helm template operator deploy/operator -n "$space" --set-string "image=$image" | k delete -f -
k delete -f deploy/operator/crds
k wait --for=delete pod -l app=hemlock-operator --timeout=90s
trap - ERR
cleanup
trap - EXIT
[[ -z $(docker ps -aq --filter "label=io.x-k8s.kind.cluster=$cluster") ]]
echo 'Operator lifecycle passed'
