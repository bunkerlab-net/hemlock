#!/usr/bin/env bash
# One disposable cluster for the chart and operator. Each phase can run alone.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
phase=${1:-all}
case $phase in
  all|login|certificate|kerberos|rollout|database|chart|operator) ;;
  *) echo 'usage: cluster-e2e.sh [login|certificate|kerberos|rollout|database|chart|operator|all]' >&2; exit 2 ;;
esac
run() { [[ $phase == all || $phase == "$1" ]]; }
mkdir -p .tmp
scratch=$(mktemp -d "$PWD/.tmp/e2e.XXXXXX")
# shellcheck source=/dev/null
. scripts/kind-context.sh hemlock
# shellcheck source=/dev/null
. scripts/operator-kind.sh
# shellcheck source=/dev/null
. scripts/mesh-setup.sh
# shellcheck source=/dev/null
. scripts/mesh-login.sh
# shellcheck source=/dev/null
. scripts/mesh-faults.sh
# shellcheck source=/dev/null
. scripts/mesh-gateway.sh
# shellcheck source=/dev/null
. scripts/mesh-operator.sh
declare requests failures sessions
created=no
start=$SECONDS
cleanup() {
  local status=$?
  trap - ERR
  set +e
  if [[ -n ${disruption:-} ]]; then kill "$disruption" 2>/dev/null; wait "$disruption"; fi
  stop_clients
  if [[ $created == yes ]]; then
    if (( status != 0 )); then
      k get pods -A
      app get events --field-selector type=Warning | tail -15
      app logs -l app=hemlock-operator --tail=5
    fi
    scripts/cluster-down.sh || status=1
  fi
  rm -f "${scratch:?}"/*
  rmdir "$scratch" || status=1
  if (( status == 0 )) && [[ $phase == all ]]; then
    echo 'Passed: welcome and admin, PKCE, proxy headers, XFCC, Kerberos, rollout, forced loss, database, PQC, chart, operator and Prometheus'
  fi
  printf '%s %s: %d browser sessions, %d HTTP requests, %d unexpected failures%s, %ds total\n' \
    "$phase" "$(if ((status)); then echo FAILED; else echo PASSED; fi)" "$sessions" "$requests" "$failures" \
    "${recovery:+, PostgreSQL recovery ${recovery}s}" "$((SECONDS-start))"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
trap 'echo "Failure at ${BASH_SOURCE[0]}:$LINENO" >&2' ERR
build_image
if run rollout; then build_load; fi
if [[ $phase != operator ]]; then helm dependency build deploy/helm/hemlock; fi
if scripts/cluster-up.sh; then created=yes; else exit 1; fi
load_image
k apply -f deploy/kind/probes.yaml
gateway
if [[ $phase != operator ]]; then
  if run kerberos; then start_kdc; fi
  fixtures
  install_chart
  printf '3 replicas with native sidecars and rewritten probes ready in %ds\n' "$((SECONDS-start))"
  k wait --for=condition=Ready pod/outsider --timeout=90s
  k -n monitoring wait --for=condition=Ready pod/scrape --timeout=90s
  database_tls
  welcome
  create_realm mesh
  if run login; then public_login; network; fi
  if run certificate; then cert_login; fi
  if run kerberos; then ticket_login; fi
  if run rollout; then
    load_route
    under_load rollout 90
    under_load loss 35
    app delete gateway.networking.istio.io/load virtualservice/load
  fi
  if run database; then restart_database; fi
  if run chart; then chart_lifecycle; fi
  if run operator; then chart uninstall hemlock --wait; fi
fi
if run operator; then prometheus; operator_mesh; fi
