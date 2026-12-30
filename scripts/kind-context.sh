#!/usr/bin/env bash
# Sourced by the Kind scripts. Never fall back to the caller's context.
cluster=${1:-hemlock}
context=kind-$cluster
node=$cluster-control-plane
export KUBECONFIG="$PWD/.tmp/$context.yaml"
local_cluster() {
  [[ -f $KUBECONFIG && ! -L $KUBECONFIG ]] &&
    [[ $(kubectl config current-context) == "$context" ]] &&
    [[ $(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}') == "https://$(docker port "$node" 6443/tcp)" ]] &&
    [[ $(docker inspect -f '{{index .Config.Labels "io.x-k8s.kind.cluster"}}' "$node") == "$cluster" ]] || {
      echo "Refusing to use anything but the local $context cluster" >&2
      return 1
    }
}
k() {
  local_cluster || return 1
  kubectl --kubeconfig "$KUBECONFIG" --context "$context" "$@"
}
new_cluster() {
  local clusters
  clusters=$(kind get clusters)
  if [[ -e $KUBECONFIG || -L $KUBECONFIG ]] || grep -qx "$cluster" <<<"$clusters"; then
    echo "Refusing to replace an existing $cluster cluster or kubeconfig" >&2
    exit 1
  fi
  kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --config deploy/kind/cluster.yaml --wait 120s
}
delete_cluster() {
  local_cluster || return 1
  kind delete cluster --name "$cluster" --kubeconfig "$KUBECONFIG" || return 1
  rm -f "$KUBECONFIG"
}
