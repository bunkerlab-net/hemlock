#!/usr/bin/env bash
# A disposable single-node cluster. Never consult the caller's kubeconfig.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .tmp
export KUBECONFIG="$PWD/.tmp/kubeconfig"
cluster=hemlock-operator
context=kind-$cluster
node=$cluster-control-plane
image=localhost/hemlock:operator-test
upgrade=localhost/hemlock:operator-next
scratch=$(mktemp -d .tmp/operator.XXXXXXXX)
forward=

local_cluster() {
    [[ $(kubectl --kubeconfig .tmp/kubeconfig config current-context) == "$context" ]] &&
        [[ $(kubectl --kubeconfig .tmp/kubeconfig config view --minify -o jsonpath='{.clusters[0].cluster.server}') == "https://$(docker port "$node" 6443/tcp)" ]] &&
        [[ $(docker inspect -f '{{index .Config.Labels "io.x-k8s.kind.cluster"}}' "$node") == "$cluster" ]]
}
k() {
    local_cluster || { echo 'Not the disposable operator cluster' >&2; exit 1; }
    kubectl --kubeconfig .tmp/kubeconfig --context "$context" "$@"
}
cleanup() {
    if [[ -n $forward ]]; then kill "$forward" 2>/dev/null || true; fi
    if local_cluster; then
        kind delete cluster --name "$cluster" --kubeconfig .tmp/kubeconfig
        rm -f .tmp/kubeconfig
    fi
    rm -f "$scratch/hemlock" "$scratch/forward" "$scratch/postgres.tar"
    rm -f "$scratch/private" "$scratch/public" "$scratch/monitor.yaml"
    rmdir "$scratch"
}
if [[ -e .tmp/kubeconfig || -L .tmp/kubeconfig ]] || [[ -n $(docker ps -aq --filter "label=io.x-k8s.kind.cluster=$cluster") ]]; then
    echo 'Refusing to reuse a cluster or kubeconfig' >&2
    exit 1
fi
if [[ -n ${OPERATOR_BINARY:-} ]]; then cp "$OPERATOR_BINARY" "$scratch/hemlock"
else scripts/heavy.sh blood build hemlock.main --dev -o "$scratch/hemlock"; fi
docker build -t "$image" -t "$upgrade" -f deploy/operator/Dockerfile.kind "$scratch"
docker run --rm "$image" operator --help >/dev/null
postgres=$(yq '.spec.template.spec.containers[0].image | select(. != null)' deploy/operator/examples/database.yaml)
docker image inspect "$postgres" >/dev/null 2>&1 || docker pull "$postgres"
docker tag "$postgres" localhost/hemlock-operator-postgres:19
kind create cluster --kubeconfig .tmp/kubeconfig --name "$cluster" --image "$(yq '.nodes[0].image' deploy/kind/cluster.yaml)" --wait 120s
trap cleanup EXIT
local_cluster
kind load docker-image --name "$cluster" "$image" "$upgrade"
# The multi-architecture index also lists layers Docker didn't download.
docker image save --platform "$(docker version --format '{{.Server.Os}}/{{.Server.Arch}}')" -o "$scratch/postgres.tar" localhost/hemlock-operator-postgres:19
local_cluster
kind load image-archive --name "$cluster" "$scratch/postgres.tar"
trap 'k get pod,job,sts; k logs -l app=hemlock-operator --tail=8' ERR
curl -fsSL --max-time 60 https://raw.githubusercontent.com/prometheus-operator/prometheus-operator/v0.83.0/example/prometheus-operator-crd/monitoring.coreos.com_servicemonitors.yaml -o "$scratch/monitor.yaml"
echo "015d587a7d248c36d4d18fca87b92d2a82b5811371e361c2e5574f0a7d917acb  $scratch/monitor.yaml" | sha256sum -c -
k create -f "$scratch/monitor.yaml"
k wait --for=condition=Established crd/servicemonitors.monitoring.coreos.com --timeout=60s
k create -f deploy/operator/crds
k wait --for=condition=Established crd/keycloaks.k8s.keycloak.org crd/keycloakrealmimports.k8s.keycloak.org --timeout=60s
helm template operator deploy/operator --set-string "image=$image" | k create -f -
k rollout status deploy/hemlock-operator --timeout=120s
k wait --for=jsonpath='{.spec.holderIdentity}' lease/hemlock-operator --timeout=60s
leader() { k get lease/hemlock-operator -o jsonpath='{.spec.holderIdentity}'; }
first=$(leader)
[[ -n $first ]]
password=$(openssl rand -hex 24)
dbpass=$(openssl rand -hex 24)
printf '%s' "$password" | k create secret generic login --from-file=password=/dev/stdin
printf '%s' "$dbpass" | k create secret generic database --from-literal=username=hemlock --from-file=password=/dev/stdin
yq 'with(select(.kind == "Deployment"); .spec.template.spec.containers[0].image = "localhost/hemlock-operator-postgres:19")' deploy/operator/examples/database.yaml | k create -f -
k rollout status deployment/database --timeout=120s
k create -f deploy/operator/examples/server.yaml
ready() {
    k wait --for=condition=Ready kc/example --timeout=240s
    k get kc/example -o json | jq -e '.status.observedGeneration == .metadata.generation and .status.instances == .spec.instances' >/dev/null
}
ready
k get service/example-service service/example-discovery ingress/example-ingress networkpolicy/example-network-policy secret/example-initial-admin -o name

# Use BusyBox from the PostgreSQL image already on the node. Both clients start outside the server namespace.
k create namespace clients
for role in gateway outsider; do
    k -n clients run "$role" --labels="role=$role" --image=localhost/hemlock-operator-postgres:19 --restart=Never --command -- /bin/busybox sleep 1200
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

k create -f deploy/operator/examples/realm.yaml
k wait --for=condition=Done keycloakrealmimport/shop --timeout=180s
k wait --for=condition=Complete job/shop --timeout=30s
signin() {
    local address scheme=${1:-http} port=8080
    local -a trust=()
    if [[ $scheme == https ]]; then
        port=8443
        trust=(--cacert "$scratch/public" --pinnedpubkey "sha256//$(openssl x509 -in "$scratch/public" -pubkey -noout | openssl pkey -pubin -outform DER | openssl dgst -sha256 -binary | openssl base64 -A)")
    fi
    local_cluster
    kubectl --kubeconfig .tmp/kubeconfig --context "$context" port-forward --address 127.0.0.1 service/example-service ":$port" >"$scratch/forward" &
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
ready
k patch kc/example --type=merge -p "{\"spec\":{\"image\":\"$upgrade\"}}"
k wait --for=jsonpath='{.spec.template.spec.containers[0].image}'="$upgrade" sts/example --timeout=180s
k rollout status sts/example --timeout=240s
k wait --for=condition=Complete job/example-update-job --timeout=30s
ready
k get kc/example -o json | jq -e '.status.conditions[] | select(.type=="RecreateUpdateUsed").status == "False"' >/dev/null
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
ready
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
ready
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
ready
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
helm template operator deploy/operator --set-string "image=$image" | k delete -f -
k delete -f deploy/operator/crds
k wait --for=delete pod -l app=hemlock-operator --timeout=90s
trap - ERR
cleanup
trap - EXIT
[[ -z $(docker ps -aq --filter "label=io.x-k8s.kind.cluster=$cluster") ]]
echo 'Operator lifecycle passed'
