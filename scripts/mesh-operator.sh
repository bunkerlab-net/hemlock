#!/usr/bin/env bash
declare scratch password base body
prometheus() {
  curl -fsSL --max-time 60 https://raw.githubusercontent.com/prometheus-operator/prometheus-operator/v0.83.0/bundle.yaml -o "$scratch/bundle.yaml"
  echo "da07af933fda2dbb48e5bc44d4beafff93937e16fc777e19e0d43f332aac500c  $scratch/bundle.yaml" | sha256sum -c -
  sed -e '/image: quay.io\/prometheus-operator\/prometheus-operator:/s/$/@sha256:b6a89b8ec08f4cca759b2d579e8545f97ffb897973fcd68148c153f2e936c8b3/' \
    -e '/--prometheus-config-reloader=quay.io/s/$/@sha256:78aec597d87aa2b4ba947ab9190538dae93a58a67b8e930aefea1086534b02ef/' \
    "$scratch/bundle.yaml" | k apply --server-side -f -
  k wait --for=condition=Established crd/prometheuses.monitoring.coreos.com crd/servicemonitors.monitoring.coreos.com --timeout=60s
  k apply -f deploy/kind/prometheus.yaml
}
scraped() {
  local api targets ips
  api=/api/v1/namespaces/monitoring/pods/prometheus-mesh-0:9090/proxy/api/v1
  ips=$(op get pods -l app.kubernetes.io/component=server -o json | jq -ce '[.items[].status.podIP + ":9000"] | select(length==3) | sort')
  for _ in {1..30}; do
    targets=$(k get --raw "$api/targets?state=active")
    if jq -e --argjson ips "$ips" '[.data.activeTargets[] | select(.scrapePool=="serviceMonitor/hemlock/example/0" and
      .health=="up" and (.scrapeUrl | startswith("https://"))) | .labels.instance] | sort==$ips' <<<"$targets" >/dev/null; then
      k get --raw "$api/query?query=hemlock_database_up" | jq -e --argjson ips "$ips" \
        '[.data.result[] | select(.value[1]=="1").metric.instance] | sort==$ips' >/dev/null && return
    fi
    sleep 2
  done
  jq '.data.activeTargets[] | {scrapePool,scrapeUrl,health,lastError}' <<<"$targets" >&2
  return 1
}
shop_login() {
  request 200 shop -d 'grant_type=password&client_id=till&username=ann' -d "password=$password" \
    "$base/realms/shop/protocol/openid-connect/token"
  jq -e '.access_token | type == "string"' "$body" >/dev/null
}
operator_mesh() {
  op create -f deploy/kind/operator.yaml
  install_operator
  yq 'select(documentIndex == 1) | .spec.rules[0].backendRefs[0].name = "example-service"' deploy/kind/gateway.yaml | op apply -f -
  yq '. * load("deploy/kind/server.yaml")' deploy/operator/examples/server.yaml | op create -f -
  operator_ready
  op get pods -l app.kubernetes.io/component=server -o json | jq -e '.items | length==3 and
    all(.[]; .metadata.labels["security.istio.io/tlsMode"]=="istio")' >/dev/null
  import_shop
  op get pods -l job-name=shop -o json | jq -e 'any(.items[].spec.initContainers[]; .name=="istio-proxy" and .restartPolicy=="Always")' >/dev/null
  shop_login
  k -n monitoring wait --for=create sts/prometheus-mesh --timeout=120s
  k -n monitoring rollout status sts/prometheus-mesh --timeout=120s
  scraped
  update_shop
  shop_login
  scraped
  echo 'Operator: 3 replicas, import and Auto update; 2 sign-ins and 3 HTTPS ServiceMonitor targets before and after update'
}
