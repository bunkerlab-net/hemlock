#!/usr/bin/env bash
# Each browser request takes a new connection. Never replay a form, code or refresh.
declare host card scratch admin password
base=https://$host
callback=https://app.example.org/callback
jar=$scratch/cookies
body=$scratch/body
requests=0
failures=0
sessions=0
request() {
  local want=$1 step=$2 reply status
  shift 2
  ((++requests))
  if ! reply=$(web -b "$jar" -c "$jar" -o "$body" -w '%{http_code} %{redirect_url}' "$@"); then
    ((++failures))
    echo "$step: transport failure" >&2
    return 1
  fi
  status=${reply%% *}
  location=${reply#* }
  if [[ $status != "$want" ]]; then
    ((++failures))
    echo "$step: HTTP $status, wanted $want" >&2
    return 1
  fi
}
create_realm() {
  local token
  request 200 admin -d 'grant_type=password&client_id=admin-cli&username=admin' -d "password=$admin" \
    "$base/realms/master/protocol/openid-connect/token"
  token=$(jq -er .access_token "$body")
  if [[ $1 == mesh ]]; then
    password=$(openssl rand -hex 20)
    yq -o=json 'select(documentIndex == 0)' deploy/kind/login.yaml |
      jq --arg pass "$password" '.users[0].credentials[0].value=$pass' >"$scratch/realm"
  else
    yq -o=json 'select(documentIndex == 1)' deploy/kind/login.yaml >"$scratch/realm"
  fi
  request 201 "create $1" --json "@$scratch/realm" -H "Authorization: Bearer $token" "$base/admin/realms"
}
start_browser() {
  local realm=$1 origin=$2 challenge
  rm -f "$jar"
  verifier=$(openssl rand -hex 32)
  challenge=$(printf %s "$verifier" | openssl dgst -sha256 -binary | openssl base64 -A | tr '+/' '-_' | tr -d '=')
  oidc=$base/realms/$realm/protocol/openid-connect
  authorize=$origin/realms/$realm/protocol/openid-connect/auth\?client_id=browser\&response_type=code\&scope=openid%20profile\&state=mesh\&redirect_uri=https%3A%2F%2Fapp.example.org%2Fcallback\&code_challenge_method=S256\&code_challenge=$challenge
}
exchange() {
  local code
  [[ $location == "$callback?"* && $location == *state=mesh* && $location == *code=* ]]
  code=${location#*code=}
  request 200 exchange -d grant_type=authorization_code -d client_id=browser -d "code=${code%%&*}" \
    -d "code_verifier=$verifier" --data-urlencode "redirect_uri=$callback" "$oidc/token"
  refresh=$(jq -er .refresh_token "$body")
  subject=$(jq -er '.id_token | split(".")[1] | gsub("-";"+") | gsub("_";"/") | @base64d | fromjson | .sub' "$body")
}
finish() {
  local access
  request 200 refresh -d grant_type=refresh_token -d client_id=browser -d "refresh_token=$refresh" "$oidc/token"
  access=$(jq -er .access_token "$body")
  refresh=$(jq -er .refresh_token "$body")
  request 200 userinfo -H "Authorization: Bearer $access" "$oidc/userinfo"
  jq -e --arg sub "$subject" --arg user "$1" '.sub==$sub and .preferred_username==$user' "$body" >/dev/null
  request 204 logout -d client_id=browser -d "refresh_token=$refresh" "$oidc/logout"
  request 400 'refresh after logout' -d grant_type=refresh_token -d client_id=browser -d "refresh_token=$refresh" "$oidc/token"
  jq -e '.error=="invalid_grant"' "$body" >/dev/null
  ((++sessions))
}
password_login() {
  local action
  start_browser mesh "$base"
  request 200 login -H 'Accept: text/html' "$authorize"
  action=$(grep -o 'action="[^"]*login-actions/authenticate[^"]*' "$body" | sed -e 's/^action="//' -e 's/&amp;/\&/g')
  [[ $action == "$base/realms/mesh/login-actions/authenticate?"* ]]
  if [[ -n ${1:-} ]]; then
    request 200 'bad password' -H 'Accept: text/html' -d username=ann -d "password=$1" "$action"
    grep -q 'id="kc-form-login"' "$body"
    return
  fi
  request 302 password -H 'Accept: text/html' -d username=ann -d "password=$password" "$action"
  exchange
}
cert_login() {
  local forged status
  start_browser mesh "https://$card"
  forged="X-Forwarded-Client-Cert: Cert=\"$(jq -sRr @uri "$scratch/client.pem")\""
  request 200 'forged card' -H "$forged" "$authorize"
  grep -q 'id="kc-form-login"' "$body"
  start_browser mesh "https://$card"
  request 302 card --cert "$scratch/client.pem" --key "$scratch/client.secret" "$authorize"
  exchange
  finish ann
  # Give the impostor the gateway's pod label, but not its service account.
  k -n istio-system run impostor --labels=istio=ingressgateway,app=impostor,sidecar.istio.io/inject=true \
    --image="$(yq 'select(.metadata.name=="outsider").spec.containers[0].image' deploy/kind/probes.yaml)" \
    --restart=Never --command -- sleep 120
  k -n istio-system wait --for=condition=Ready pod/impostor --timeout=90s
  status=$(k -n istio-system exec impostor -c impostor -- curl --max-time 10 -sS -o /dev/null -w '%{http_code}' \
    -H "$forged" "http://hemlock.hemlock.svc:8080/${authorize#*org/}")
  [[ $status == 403 ]]
  k -n istio-system delete pod impostor --wait=false
  echo 'XFCC: card signed in; outside forgery got the password form, mesh impostor got 403'
}
ticket_login() {
  create_realm tickets
  local action
  start_browser tickets "$base"
  request 302 Negotiate --negotiate --user : -D "$scratch/headers" "$authorize"
  grep -qi '^www-authenticate: Negotiate ' "$scratch/headers"
  [[ $location == "$base/realms/tickets/login-actions/required-action?"* ]]
  request 200 'first ticket profile' "$location"
  action=$(grep -o 'action="[^"]*login-actions/required-action[^"]*' "$body" | sed -e 's/^action="//' -e 's/&amp;/\&/g')
  [[ $action == "$base/realms/tickets/login-actions/required-action?"* ]]
  request 302 'complete ticket profile' -d 'firstName=John&lastName=Smith&email=john@example.org' "$action"
  exchange
  finish john
  echo 'Kerberos: MIT KDC, service ticket, code and userinfo for john'
}
