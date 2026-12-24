#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml"
if [[ ! -f $KUBECONFIG ]]; then
  echo 'No hemlock cluster kubeconfig in this checkout.' >&2
  exit 1
fi
kind delete cluster --name hemlock --kubeconfig "$KUBECONFIG"
rm -f "$KUBECONFIG" .tmp/policies.yaml .tmp/metrics.yaml
