#!/usr/bin/env bash
# Shared setup for the chart and operator paths of cluster-e2e.sh.
declare context scratch
host=www.example.org
card=card.example.org
space=hemlock
app() { k -n "$space" "$@"; }
chart() {
  local_cluster
  helm --kubeconfig "$KUBECONFIG" --kube-context "$context" -n "$space" "$@"
}
issue() {
  local name=$1 ca=$2 subject=$3 extension=$4
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -days 1 -subj "/CN=$ca" \
    -addext basicConstraints=critical,CA:TRUE -keyout "$scratch/$ca.secret" -out "$scratch/$ca.pem"
  openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -subj "/CN=$subject" \
    -addext basicConstraints=critical,CA:FALSE -addext "$extension" -keyout "$scratch/$name.secret" |
    openssl x509 -req -days 1 -CA "$scratch/$ca.pem" -CAkey "$scratch/$ca.secret" -copy_extensions copy -out "$scratch/$name.pem"
}
gateway() {
  issue site Web "$host" "subjectAltName=DNS:$host,DNS:$card"
  issue client Cards ann extendedKeyUsage=clientAuth
  k -n istio-system create secret tls web --cert="$scratch/site.pem" --key="$scratch/site.secret"
  k -n istio-system create secret generic web-cacert --from-file=cacert="$scratch/Cards.pem"
  k apply -f deploy/kind/gateway.yaml
  k -n istio-system wait --for=condition=Programmed gateways.gateway.networking.k8s.io/public --timeout=60s
  local_cluster
  coproc GATEWAY { exec kubectl --kubeconfig "$KUBECONFIG" --context "$context" -n istio-system port-forward \
    --address 127.0.0.1 service/istio-ingressgateway :80 :443; }
  forward=$GATEWAY_PID
  exec {output}<&"${GATEWAY[0]}"
  read -r _ _ address _ <&"$output"
  read -r _ _ secure _ <&"$output"
  [[ $address == 127.0.0.1:* && $secure == 127.0.0.1:* ]]
  cat <&"$output" >/dev/null &
}
web() {
  curl --max-time 15 --noproxy '*' --cacert "$scratch/Web.pem" --connect-to "$host:443:$secure" \
    --connect-to "$card:443:$secure" -sS "$@"
}
start_kdc() {
  local port=$((20000 + RANDOM))
  export KRB5_CONFIG="$scratch/krb5.conf" KRB5CCNAME="FILE:$scratch/cache"
  timeout 900 scripts/krb5.sh "$scratch" "$port" 127.0.0.1 >"$scratch/setup.log" 2>&1 &
  kdc=$!
  for _ in {1..60}; do
    if [[ -s $scratch/keytab ]] && kinit john@EXAMPLE.ORG <<<secret >/dev/null 2>&1; then return; fi
    sleep 0.2
  done
  cat "$scratch/setup.log" >&2
  return 1
}
fixtures() {
  local db=hemlock-postgresql.hemlock.svc.cluster.local
  issue pg Database "$db" "subjectAltName=DNS:$db"
  app create secret tls database-tls --cert="$scratch/pg.pem" --key="$scratch/pg.secret"
  app create configmap roots --from-file="$scratch/Database.pem" --from-file="$scratch/Cards.pem"
  if [[ -n ${kdc:-} ]]; then app create secret generic kerberos --from-file="$scratch/keytab"
  else app create secret generic kerberos; fi
  admin=$(openssl rand -hex 20)
  printf %s "$admin" | app create secret generic first-admin --from-file=FIRST_PASS=/dev/stdin
}
hemlock=app.kubernetes.io/instance=hemlock,app.kubernetes.io/name=hemlock
pods() { app get pods -l "$hemlock" -o json; }
ready() {
  app wait --for=jsonpath='{.spec.replicas}'=3 deployment/hemlock --timeout=90s
  app rollout status deployment/hemlock --timeout=180s
  pods | jq -e '[.items[] | select(.metadata.deletionTimestamp == null)
    | .status.conditions[] | select(.type == "Ready" and .status == "True")] | length == 3' >/dev/null
}
install_chart() {
  chart install hemlock deploy/helm/hemlock -f deploy/kind/e2e.yaml
  ready
  pods | jq -e 'all(.items[]; any(.spec.initContainers[]; .name == "istio-proxy" and .restartPolicy == "Always") and
    any(.spec.containers[]; .name == "hemlock" and
      ([.startupProbe, .readinessProbe, .livenessProbe] | all(.httpGet.port == 15020))))' >/dev/null
}
stop_clients() {
  if [[ -n ${forward:-} ]]; then kill "$forward" 2>/dev/null || true; fi
  if [[ -n ${kdc:-} ]]; then kill "$kdc" 2>/dev/null || true; fi
}
