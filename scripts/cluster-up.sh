#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
declare context
# shellcheck source=/dev/null
. scripts/kind-context.sh hemlock
mkdir -p .tmp
new_cluster
trap 'scripts/cluster-down.sh' EXIT

addon() {
  curl -fsSL --max-time 60 "$1" -o ".tmp/$2.yaml"
  echo "$3  .tmp/$2.yaml" | sha256sum -c -
}
addon https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.5.1/standard-install.yaml gateway-api \
  751002b3b91a87f7ae3bd2517c79a47a8d7ed6702901808a1cf9bd97d284f9b8
k apply --server-side -f .tmp/gateway-api.yaml
k wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io --timeout=60s
addon https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.2/components.yaml metrics \
  2c8b89d78dadd8e0b73c8d00a684d5e5e067f622616ef0f6af9b0278638cf504
# Kind uses self-signed kubelet serving certificates. Its CNI enforces NetworkPolicy.
sed -e '/- --kubelet-use-node-status-port/a\        - --kubelet-insecure-tls' \
  -e '/image: registry.k8s.io/s/$/@sha256:4d9d1c00911c693b5c17f5306c76955822a9c4b822ae6e8d37ff6829b5eadbd1/' .tmp/metrics.yaml | k apply -f -

local_cluster
istioctl --kubeconfig "$KUBECONFIG" --context "$context" install -y -f deploy/kind/istio.yaml
k -n kube-system rollout status deployment/metrics-server --timeout=120s
k create namespace hemlock
k label namespace hemlock istio-injection=enabled
printf 'KUBECONFIG=%q tilt up --context kind-hemlock\n' "$KUBECONFIG"
trap - EXIT
