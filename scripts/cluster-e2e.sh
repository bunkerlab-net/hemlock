#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml"
k() { kubectl --context kind-hemlock "$@"; }
app() { k -n hemlock "$@"; }
upgrade() { helm --kube-context kind-hemlock upgrade hemlock deploy/helm/hemlock -n hemlock --reuse-values "$@"; }
# The database pod has the same instance label.
hemlock=app.kubernetes.io/instance=hemlock,app.kubernetes.io/name=hemlock
pods() { app get pods -l "$hemlock" -o json; }
ready() {
  app wait --for=jsonpath='{.spec.replicas}'=3 deployment/hemlock --timeout=90s
  app rollout status deployment/hemlock --timeout=180s
  pods | jq -e '[.items[] | select(.metadata.deletionTimestamp == null)
    | .status.conditions[] | select(.type == "Ready" and .status == "True")] | length == 3' >/dev/null
}
cleanup() {
  status=$?
  set +e
  if [[ -n ${forward:-} ]]; then kill "$forward"; fi
  if [[ $status != 0 ]]; then
    k get pods -A
    app get events --field-selector type=Warning
    app logs -l "$hemlock" -c hemlock --tail=12 --prefix
  fi
  rm -f "$scratch/outsider" "$scratch/private" "$scratch/public"
  rmdir "$scratch"
  scripts/cluster-down.sh || exit 1
}

image=ghcr.io/bunkerlab-net/hemlock:e2e
docker build -q -t "$image" .
docker build -q --build-arg ENTRY=treadmill.main -t localhost/treadmill:e2e .
docker image inspect "$image" --format 'Image size: {{.Size}} bytes'
start=$SECONDS
scripts/cluster-up.sh
scratch=$(mktemp -d .tmp/e2e.XXXXXX)
trap cleanup EXIT
k apply -f deploy/kind/probes.yaml
kind load docker-image --name hemlock "$image" localhost/treadmill:e2e
# Treadmill sends its IPv4 destination as Host. Keep the population fixed for fault tests.
gateway=$(k -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.clusterIP}')
app create secret generic first-admin --from-literal=HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin --from-literal=HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=e2e
helm dependency update deploy/helm/hemlock
helm --kube-context kind-hemlock install hemlock deploy/helm/hemlock -n hemlock --values deploy/kind/values.yaml \
  --set image.tag="${image#*:}",autoscaling.maxReplicas=3,extraEnvVarsSecret=first-admin --set-string gateway.host="$gateway"
ready
printf '3 replicas ready in %ss from cluster-up\n' "$((SECONDS - start))"
# Native sidecars start first and stop after all ordinary containers exit.
pods | jq -e 'all(.items[]; any(.spec.initContainers[]; .name == "istio-proxy" and .restartPolicy == "Always") and
  any(.spec.containers[]; .name == "hemlock" and
    ([.startupProbe, .readinessProbe, .livenessProbe] | all(.httpGet.port == 15020))))' >/dev/null
echo 'Kubelet probes rewritten; native Istio sidecars active'

# Ask the OS for a free loopback port. Duplicate the coprocess descriptor before forking.
coproc GATEWAY { exec kubectl --context kind-hemlock -n istio-system port-forward --address 127.0.0.1 service/istio-ingressgateway :80 :443; }
forward=$GATEWAY_PID
exec {output}<&"${GATEWAY[0]}"
read -r _ _ address _ <&"$output"
read -r _ _ secure _ <&"$output"
cat <&"$output" >/dev/null &
request() {
  curl --noproxy '*' --max-time 4 -sS -o /dev/null -w '%{http_code}' -H "Host: $gateway" "http://$address/$1"
}
expect() {
  local code
  code=$(request "$1")
  echo "/$1: $code"
  [[ $code == "$2" ]]
}
expect robots.txt 200
expect realms/master 200
expect realms/nobody 404
for path in health health/started health/ready health/live metrics; do expect "$path" 404; done

# A login takes two requests, and the gateway may give each one to another replica.
browse() { curl --noproxy '*' --max-time 10 -sS -H "Host: $gateway" -H 'Accept: text/html' -b "$jar" -c "$jar" "$@"; }
log_in() {
  local jar action
  jar=$(mktemp "$scratch/jar.XXXXXX")
  action=$(browse -G "http://$address/realms/master/protocol/openid-connect/auth" -d client_id=security-admin-console \
    -d response_type=code -d scope=openid --data-urlencode redirect_uri=http://hemlock.localhost:8080/admin/master/console/ \
    -d code_challenge_method=S256 -d code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM |
    grep -o 'action="[^"]*login-actions/authenticate[^"]*' | sed -e 's/^action="//' -e 's/&amp;/\&/g')
  browse -o /dev/null -w '%{redirect_url}' -d username=admin -d password="$1" "http://$address/realms/${action#*/realms/}"
  rm -f "$jar"
}
for _ in $(seq 5); do [[ $(log_in e2e) == *[?\&]code=* ]]; done
[[ -z $(log_in wrong) ]]
echo '5 logins through the gateway went through; a wrong password did not'

k wait --for=condition=Ready pod/outsider --timeout=120s
k -n monitoring wait --for=condition=Ready pod/scrape --timeout=120s
scrape() {
  k -n monitoring exec scrape -c curl -- curl -ksS --max-time 5 \
    --cert /etc/prom-certs/cert-chain.pem --key /etc/prom-certs/key.pem "$@"
}
ips=$(pods | jq -r '.items[].status.podIP')
for ip in $ips; do
  if k exec outsider -- curl -s --connect-timeout 2 --max-time 4 -o /dev/null "http://$ip:9000/metrics" 2>"$scratch/outsider"; then
    echo "Outsider reached $ip:9000" >&2
    exit 1
  else
    rc=$?
    if [[ $rc != 28 && $rc != 7 ]]; then
      cat "$scratch/outsider" >&2
      exit "$rc"
    fi
  fi
  scrape -f "https://$ip:9000/metrics" | grep -E '^hemlock_database_up 1(\.0+)?$'
  [[ $(scrape -o /dev/null -w '%{http_code}' "https://$ip:9000/health/ready") == 403 ]]
  echo "$ip:9000 denied outsider; Prometheus mTLS allowed only for metrics"
done

# Separate reports distinguish graceful termination from a forced pod kill.
load_failed=0
under_load() {
  local name=$1 seconds=$2 report draining code
  shift 2
  k run "$name" --restart=Never --image=localhost/treadmill:e2e --image-pull-policy=Never -- \
    --host "$gateway" --port 80 --path /realms/master --clients 32 --seconds "$seconds"
  k wait --for=condition=Ready "pod/$name" --timeout=30s
  # Let all connections warm up before disrupting the deployment.
  sleep 2
  "$@"
  ready
  # A slow rollout must not pass if load stopped before the last old pod exited.
  draining=$(pods | jq -r '.items[] | select(.metadata.deletionTimestamp) | .metadata.name')
  for pod in $draining; do
    app wait --for=delete "pod/$pod" --timeout=30s
  done
  [[ $(k get pod "$name" -o jsonpath='{.status.phase}') == Running ]]
  k wait --for=jsonpath='{.status.containerStatuses[0].state.terminated.exitCode}' "pod/$name" --timeout=90s
  report=$(k logs "$name")
  # The container exit code is final before kubelet updates the pod phase.
  code=$(k get pod "$name" -o jsonpath='{.status.containerStatuses[0].state.terminated.exitCode}')
  printf '%s (32 keep-alive clients, exit %s): %s\n' "$name" "$code" "$report"
  if [[ $code != 0 ]] ||
     ! jq -e '.failed == 0 and .refused == 0 and .requests > 0' <<<"$report" >/dev/null; then
    load_failed=1
    k -n istio-system exec deployment/istio-ingressgateway -c istio-proxy -- pilot-agent request GET stats/prometheus |
      awk '/^istio_requests_total/ && /destination_service_name="hemlock"/ && !/response_code="200"/'
  fi
}
under_load rollout 55 app rollout restart deployment/hemlock
victim=$(pods | jq -r '[.items[] | select(.metadata.deletionTimestamp == null)][0].metadata.name')
under_load kill 30 app delete pod "$victim" --force --grace-period=0

database_up() {
  local ip ips
  ips=$(pods | jq -er '[.items[] | select(.metadata.deletionTimestamp == null) | .status.podIP] | select(length == 3)[]')
  for ip in $ips; do
    scrape -f "https://$ip:9000/metrics" | grep -E "^hemlock_database_up $1(\\.0+)?$"
  done
}

# Freeze the entire database cgroup, including established connections. Leave it frozen
# for longer than the liveness failure window after readiness has failed.
identity() {
  pods | jq -r '.items[] | select(.metadata.deletionTimestamp == null) |
    [.metadata.uid, .status.containerStatuses[].restartCount, .status.initContainerStatuses[].restartCount] | @tsv' | sort
}
before=$(identity)
pg=$(app get pod -l app.kubernetes.io/name=postgresql -o json)
node=$(jq -r '.items[0].spec.nodeName' <<<"$pg")
container=$(jq -r '.items[0].status.containerStatuses[0].containerID | split("://")[1]' <<<"$pg")
docker exec "$node" ctr -n k8s.io tasks pause "$container"
app wait --for=condition=Ready=false pod -l "$hemlock" --timeout=40s
sleep 16
pods | jq -e '[.items[] | select(.metadata.deletionTimestamp == null) | .status.containerStatuses[] |
  select(.name == "hemlock" and .ready == false and .state.running)] | length == 3' >/dev/null
database_up 0
[[ $(identity) == "$before" ]]
echo 'PostgreSQL paused: 3 unready, no restarts'
docker exec "$node" ctr -n k8s.io tasks resume "$container"
ready
[[ $(identity) == "$before" ]]
database_up 1
expect realms/master 200
echo 'PostgreSQL resumed: 3 ready, no restarts'

docker exec "$node" crictl stop "$container"
app wait --for=jsonpath='{.status.containerStatuses[0].restartCount}'=1 pod -l app.kubernetes.io/name=postgresql --timeout=90s
app wait --for=condition=Ready pod -l app.kubernetes.io/name=postgresql --timeout=90s
# A success from before the restart counts as fresh for 15 seconds.
sleep 16
ready
[[ $(identity) == "$before" ]]
database_up 1
expect realms/master 200
echo 'PostgreSQL restarted: 3 ready, no Hemlock restarts'

# A change to the gateway must not reclaim the HPA's scale field, even transiently.
upgrade --set autoscaling.minReplicas=4,autoscaling.maxReplicas=4
app wait --for=jsonpath='{.status.availableReplicas}'=4 deployment/hemlock --timeout=90s
generation=$(app get deployment/hemlock -o jsonpath='{.metadata.generation}')
host=hemlock.localhost
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -days 1 \
  -subj "/CN=$host" -addext "subjectAltName=DNS:$host" -keyout "$scratch/private" -out "$scratch/public"
k -n istio-system create secret tls hemlock-test --cert="$scratch/public" --key="$scratch/private"
upgrade --set gateway.host="$host",gateway.tls.enabled=true,gateway.tls.credentialName=hemlock-test
app get deployment/hemlock -o json | jq -e --argjson generation "$generation" \
  '.metadata.generation == $generation and .spec.replicas == 4 and .status.readyReplicas == 4' >/dev/null
echo 'HPA scaled to 4; gateway upgrade left deployment generation and replica count unchanged'

# Wait for the new gateway configuration and certificate to propagate.
deadline=$((SECONDS + 30))
until [[ $(curl --noproxy '*' --max-time 4 -sS -o /dev/null -w '%{http_code} %{redirect_url}' \
    -H "Host: $host" "http://$address/robots.txt") == "301 https://$host/robots.txt" ]]; do
  if (( SECONDS >= deadline )); then echo 'HTTPS redirect not active' >&2; exit 1; fi
  sleep 1
done
https() {
  curl --noproxy '*' --connect-to "$host:443:$secure" --cacert "$scratch/public" --max-time 4 \
    --tlsv1.2 --tls-max 1.2 -sS -o /dev/null -w '%{http_code}' "https://$host/$1"
}
until [[ $(https robots.txt) == 200 ]]; do
  if (( SECONDS >= deadline )); then echo 'HTTPS listener not active' >&2; exit 1; fi
  sleep 1
done
[[ $(https metrics) == 404 ]]
echo 'HTTP 301 to HTTPS; verified TLS 1.2: /robots.txt 200, /metrics 404'

# The client offers one key exchange only, so a handshake that succeeds has used it.
agree() { openssl s_client -connect "$secure" -servername "$host" -tls1_3 -groups "$1" </dev/null >/dev/null 2>&1; }
agree X25519MLKEM768
agree X25519
upgrade --set 'gateway.tls.ecdhCurves={X25519MLKEM768,P-384}'
deadline=$((SECONDS + 30))
while agree X25519; do
  if (( SECONDS >= deadline )); then echo 'The gateway still accepts X25519' >&2; exit 1; fi
  sleep 1
done
agree X25519MLKEM768
echo 'Gateway agreed on X25519MLKEM768, and refused X25519 once the chart said so'

# Only Hemlock may reach the database. PostgreSQL would answer HTTP by closing the connection, not with a timeout.
if k exec outsider -- curl -s --connect-timeout 2 --max-time 4 http://hemlock-postgresql.hemlock.svc.cluster.local:5432; then
  echo 'Outsider reached the database' >&2
  exit 1
else
  rc=$?
  [[ $rc == 28 || $rc == 7 ]]
fi
echo 'PostgreSQL denied outsider'

# The generated password must still fit the volume after a new installation.
sql() { app exec statefulset/hemlock-postgresql -- psql -qtA -U postgres -d hemlock -c "$1"; }
sql 'CREATE TABLE keepsake AS SELECT 1 AS one'
helm --kube-context kind-hemlock uninstall hemlock -n hemlock --wait
helm --kube-context kind-hemlock install hemlock deploy/helm/hemlock -n hemlock --values deploy/kind/values.yaml \
  --set image.tag="${image#*:}",autoscaling.maxReplicas=3 --set-string gateway.host="$gateway"
ready
[[ $(sql 'SELECT one FROM keepsake') == 1 ]]
echo 'Reinstalled: 3 ready with the old password and data'
[[ $load_failed == 0 ]]
