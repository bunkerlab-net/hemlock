#!/usr/bin/env bash
declare requests failures sessions scratch refresh subject hemlock node cluster
load_image_name=localhost/treadmill:e2e
build_load() {
  scripts/heavy.sh mise exec -- blood build treadmill.main --dev -o "$scratch/hemlock"
  docker build -q -t "$load_image_name" -f deploy/operator/Dockerfile.kind "$scratch"
}
load_route() {
  local_cluster
  kind load docker-image --name "$cluster" "$load_image_name"
  # Treadmill sends its destination IP as Host. Render the chart's HTTP listener
  # for that address only; the sign-ins still go through HTTPS and the HTTPRoute.
  load_ip=$(k -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.clusterIP}')
  helm template hemlock deploy/helm/hemlock -n hemlock --set-string "gateway.host=$load_ip" \
    --show-only templates/gateway.yaml --show-only templates/virtualservice.yaml |
    yq '.metadata.name="load" | with(select(.kind=="VirtualService"); .spec.gateways=["load"])' |
    app create -f -
  for _ in {1..15}; do
    if [[ $(k exec outsider -- curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "http://$load_ip/realms/master") == 200 ]]; then return; fi
    sleep 1
  done
  echo 'HTTP load route did not become ready' >&2
  return 1
}
keep_alive() {
  k run "$1" --restart=Never --image="$load_image_name" --image-pull-policy=Never --dry-run=client -o json -- \
    --host "$load_ip" --port 80 --path /realms/master --clients 32 --seconds "$2" |
    jq '.spec.containers[0].resources.limits={cpu:"250m",memory:"128Mi"}' | k create -f -
  k wait --for=condition=Ready "pod/$1" --timeout=30s
  sleep 2
}
read_load() {
  local report
  [[ $(k get pod "$1" -o jsonpath='{.status.phase}') == Running ]]
  k wait --for=jsonpath='{.status.containerStatuses[0].state.terminated.exitCode}' "pod/$1" --timeout=120s
  report=$(k logs "$1")
  echo "$1 (32 keep-alive clients): $report"
  requests=$(( requests + $(jq -er '.requests+.failed' <<<"$report") ))
  failures=$(( failures + $(jq -er '.failed+.refused' <<<"$report") ))
  jq -e '.failed==0 and .refused==0 and .requests>0' <<<"$report" >/dev/null
}
replace_pods() {
  local victim draining pod
  case $1 in
    rollout) app rollout restart deployment/hemlock ;;
    loss)
      victim=$(pods | jq -er '.items[0].metadata.name')
      app delete pod "$victim" --force --grace-period=0
      app wait --for=jsonpath='{.status.readyReplicas}'=3 deploy/hemlock --timeout=90s
      ;;
  esac
  ready
  draining=$(pods | jq -r '.items[] | select(.metadata.deletionTimestamp) | .metadata.name')
  for pod in $draining; do app wait --for=delete "pod/$pod" --timeout=60s; done
}
under_load() {
  local name=$1 start=$requests bad=$failures active=$sessions saved user
  password_login
  saved=$refresh
  user=$subject
  keep_alive "$name" "$2"
  # Keep logging in until the last old pod exits. A second session spans the entire disruption.
  (trap 'touch "$scratch/$name"' EXIT; replace_pods "$name") &
  disruption=$!
  while [[ ! -e $scratch/$name ]]; do
    password_login
    finish ann
  done
  wait "$disruption"
  disruption=
  (( sessions > active ))
  refresh=$saved
  subject=$user
  finish ann
  read_load "$name"
  printf '%s: %d sessions, %d requests, %d failures; original session refreshed\n' "$name" \
    "$((sessions-active))" "$((requests-start))" "$((failures-bad))"
}
scrape() {
  k -n monitoring exec scrape -c curl -- curl -ksS --max-time 5 \
    --cert /etc/prom-certs/cert-chain.pem --key /etc/prom-certs/key.pem "$@"
}
database_up() {
  local ip ips
  ips=$(pods | jq -er '[.items[] | select(.metadata.deletionTimestamp == null) | .status.podIP] | select(length == 3)[]')
  for ip in $ips; do
    scrape -f "https://$ip:9000/metrics" | grep -E "^hemlock_database_up $1(\\.0+)?$" >/dev/null
  done
}
identity() {
  pods | jq -r '.items[] | select(.metadata.deletionTimestamp == null) |
    [.metadata.uid, .status.containerStatuses[].restartCount, .status.initContainerStatuses[].restartCount] | @tsv' | sort
}
sql() { app exec statefulset/hemlock-postgresql -c postgresql -- psql -qtA -U postgres -d hemlock -c "$1"; }
database_tls() {
  [[ $(sql "SELECT count(DISTINCT client_addr), bool_and(ssl) FROM pg_stat_ssl JOIN pg_stat_activity USING(pid) WHERE usename='hemlock'") == '3|t' ]]
  echo 'PostgreSQL 19: TLS verified with a private CA from all 3 pods'
}
restart_database() {
  local before pg container start down
  before=$(identity)
  password_login
  pg=$(app get pod hemlock-postgresql-0 -o json)
  container=$(jq -er '.status.containerStatuses[0].containerID | split("://")[1]' <<<"$pg")
  # A silent socket must not hold up liveness even for longer than its failure window.
  local_cluster
  docker exec "$node" ctr -n k8s.io tasks pause "$container"
  app wait --for=condition=Ready=false pod -l "$hemlock" --timeout=45s
  sleep 16
  database_up 0
  local_cluster
  docker exec "$node" ctr -n k8s.io tasks resume "$container"
  ready
  [[ $(identity) == "$before" ]]
  database_up 1
  echo 'PostgreSQL frozen and resumed: readiness went away, 0 Hemlock restarts'

  # Hold the StatefulSet at zero until even the last readiness probe has seen the outage.
  start=$SECONDS
  app scale sts/hemlock-postgresql --replicas=0
  app wait --for=delete pod/hemlock-postgresql-0 --timeout=60s
  app wait --for=condition=Ready=false pod -l "$hemlock" --timeout=45s
  down=$((SECONDS - start))
  database_up 0
  start=$SECONDS
  app scale sts/hemlock-postgresql --replicas=1
  app rollout status sts/hemlock-postgresql --timeout=90s
  ready
  recovery=$((SECONDS - start))
  [[ $(identity) == "$before" ]]
  database_up 1
  finish ann
  printf 'PostgreSQL restart: 3 unready after %ds; recovered in %ds; 0 Hemlock restarts, session retained\n' "$down" "$recovery"
}
