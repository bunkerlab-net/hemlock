#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml"
k() { kubectl --context kind-hemlock "$@"; }

mkdir -p .tmp
clusters=$(kind get clusters)
if [[ -e $KUBECONFIG ]] || grep -qx hemlock <<<"$clusters"; then
  echo 'Refusing to replace an existing hemlock cluster or kubeconfig.' >&2
  exit 1
fi
kind create cluster --name hemlock --kubeconfig "$KUBECONFIG" --config deploy/kind/cluster.yaml --wait 120s
trap 'scripts/cluster-down.sh' EXIT

# Kind's default CNI routes packets but does not enforce NetworkPolicy.
addon() {
  curl -fsSL --max-time 60 "$1" -o ".tmp/$2.yaml"
  echo "$3  .tmp/$2.yaml" | sha256sum -c -
}
addon https://raw.githubusercontent.com/kubernetes-sigs/kube-network-policies/v1.2.0/install.yaml policies \
  640ec607b1251094106e417c426bc9c03063b79180eacfb18f22df5728176063
k apply -f .tmp/policies.yaml
addon https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.2/components.yaml metrics \
  2c8b89d78dadd8e0b73c8d00a684d5e5e067f622616ef0f6af9b0278638cf504
# Kind uses self-signed kubelet serving certificates.
sed '/- --kubelet-use-node-status-port/a\        - --kubelet-insecure-tls' .tmp/metrics.yaml | k apply -f -

istioctl --context kind-hemlock install -y --set tag=1.32.2 --set values.gateways.istio-ingressgateway.type=ClusterIP
k -n kube-system rollout status daemonset/kube-network-policies --timeout=120s
k -n kube-system rollout status deployment/metrics-server --timeout=120s
k create namespace hemlock
k label namespace hemlock istio-injection=enabled
password=$(openssl rand -hex 24)
printf 'password=%s\nurl=postgres://hemlock:%s@postgres.hemlock.svc.cluster.local:5432/hemlock?sslmode=disable\n' \
  "$password" "$password" | k -n hemlock create secret generic hemlock-db --from-env-file=/dev/stdin
printf 'KUBECONFIG=%q tilt up --context kind-hemlock\n' "$KUBECONFIG"
trap - EXIT
