#!/usr/bin/env bash
declare base host body location hemlock card address secure
welcome() {
  local assets
  request 200 welcome "$base/"
  grep -q 'Welcome to Hemlock' "$body"
  if grep -q 'name="password"' "$body"; then echo 'Public bootstrap form exposed' >&2; return 1; fi
  app exec deploy/hemlock -c hemlock -- hemlock bootstrap-admin user --username admin --password:env FIRST_PASS --no-prompt
  request 302 'welcome redirect' "$base/"
  [[ $location == "$base/admin/" ]]
  request 302 admin "$location"
  [[ $location == "$base/admin/master/console/" ]]
  request 200 console "$location"
  grep -q 'data-client="security-admin-console"' "$body"
  grep -Fq "data-api=\"$base/admin\"" "$body"
  assets=$(grep -o '<base href="[^"]*' "$body" | cut -d '"' -f 2)
  [[ $assets == "$base/resources/"*/admin/hemlock/ ]]
  request 200 bridge "${assets}bridge.js"
  request 200 wasm --compressed "${assets}surface.wasm"
  [[ $(od -An -tx1 -N4 "$body" | xargs) == '00 61 73 6d' ]]
  echo 'Welcome: remote bootstrap unavailable, then admin redirect, console, bridge and WebAssembly'
}
public_login() {
  local path gateway_ip peer replica logs
  for path in health health/started health/ready health/live metrics realms/nobody; do request 404 "$path" "$base/$path"; done
  request 200 discovery -H 'X-Forwarded-Host: forged.example' -H 'X-Forwarded-Proto: http' -H 'X-Forwarded-Port: 88' \
    "$base/realms/mesh/.well-known/openid-configuration"
  jq -e --arg issuer "$base/realms/mesh" '.issuer==$issuer and .authorization_endpoint==($issuer+"/protocol/openid-connect/auth")' "$body" >/dev/null
  gateway_ip=$(k -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.clusterIP}')
  peer=$(k get pod outsider -o jsonpath='{.status.podIP}')
  k exec outsider -- curl -kfsS --max-time 5 --resolve "$host:443:$gateway_ip" -H 'X-Forwarded-For: 192.0.2.13' \
    "$base/realms/mesh" >/dev/null
  password_login wrong
  for _ in {1..5}; do password_login; finish ann; done
  logs=$(app logs -l "$hemlock" -c hemlock --tail=-1 | jq -Rrc 'fromjson? | select(."url.path") | [."service.node.name",."client.ip",."url.path"]')
  jq -es --arg ip "$peer" 'any(.[]; .[1]==$ip and .[2]=="/realms/mesh") and all(.[]; .[1]!="192.0.2.13")' <<<"$logs" >/dev/null
  replica=$(jq -s '[.[] | select(.[2] | startswith("/realms/mesh/protocol/openid-connect/")) | .[0]] | unique | length' <<<"$logs")
  [[ $replica == 3 ]]
  echo "PKCE: 5 sign-ins on 3 replicas, wrong password rejected, public origin $base, client $peer (forged headers replaced)"
}
blocked() {
  local rc
  if k exec outsider -- curl -s --connect-timeout 2 --max-time 4 -o /dev/null "$1"; then
    echo "Outsider reached $1" >&2
    return 1
  else
    rc=$?
    [[ $rc == 28 || $rc == 7 ]]
  fi
}
network() {
  local ip ips
  database_up 1
  ips=$(pods | jq -r '.items[].status.podIP')
  for ip in $ips; do
    blocked "http://$ip:9000/metrics"
    [[ $(scrape -o /dev/null -w '%{http_code}' "https://$ip:9000/health/ready") == 403 ]]
  done
  blocked http://hemlock-postgresql.hemlock.svc.cluster.local:5432
  echo 'Network: 3 metrics ports restricted to the scraper, health denied, database blocked'
}
upgrade() { chart upgrade hemlock deploy/helm/hemlock --reuse-values "$@"; }
agree() {
  openssl s_client -connect "$secure" -servername "$card" -tls1_3 -groups "$1" </dev/null >/dev/null 2>&1
}
chart_lifecycle() {
  local generation deadline
  [[ $(curl --noproxy '*' --max-time 4 -sS -o /dev/null -w '%{http_code} %{redirect_url}' \
    -H "Host: $card" "http://$address/robots.txt") == "301 https://$card/robots.txt" ]]
  request 200 'TLS 1.2' --tlsv1.2 --tls-max 1.2 "https://$card/robots.txt"
  request 404 metrics "https://$card/metrics"
  agree X25519MLKEM768
  agree X25519
  upgrade --set autoscaling.minReplicas=4,autoscaling.maxReplicas=4
  app wait --for=jsonpath='{.status.availableReplicas}'=4 deployment/hemlock --timeout=90s
  generation=$(app get deployment/hemlock -o jsonpath='{.metadata.generation}')
  upgrade --set 'gateway.tls.ecdhCurves={X25519MLKEM768,P-384}'
  app get deployment/hemlock -o json | jq -e --argjson generation "$generation" \
    '.metadata.generation==$generation and .spec.replicas==4 and .status.readyReplicas==4' >/dev/null
  deadline=$((SECONDS + 30))
  while agree X25519; do
    if (( SECONDS >= deadline )); then echo 'Gateway still accepts X25519' >&2; return 1; fi
    sleep 1
  done
  agree X25519MLKEM768
  echo 'HTTP redirect, TLS 1.2 and X25519MLKEM768 passed; refused X25519 after upgrade, HPA kept 4 replicas'
  sql 'CREATE TABLE keepsake AS SELECT 1 AS one'
  chart uninstall hemlock --wait
  install_chart
  [[ $(sql 'SELECT one FROM keepsake') == 1 ]]
  echo 'Reinstalled: 3 ready with the old password and data'
}
