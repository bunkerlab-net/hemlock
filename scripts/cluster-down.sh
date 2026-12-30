#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/kind-context.sh hemlock
delete_cluster
rm -f .tmp/gateway-api.yaml .tmp/metrics.yaml
