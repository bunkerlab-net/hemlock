#!/usr/bin/env bash
# Exercise both client controllers in a disposable cluster, never the caller's context.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .tmp
export TMPDIR=/var/tmp
for setting in "${!HEMLOCK_@}"; do unset "$setting"; done
sample=${KEYCLOAK_SRC:-.tmp/ref/keycloak}/operator/src/test/resources/test-serialization-keycloak-oidc-client-cr.yml
[[ -f $sample ]] || { echo 'Set KEYCLOAK_SRC to the Keycloak 26.8.4 checkout' >&2; exit 1; }
# shellcheck source=/dev/null
. scripts/kind-context.sh "hemlock-clients-$$"
# shellcheck source=/dev/null
. scripts/operator-kind.sh
declare context cluster first
export space=default
image=ghcr.io/bunkerlab-net/hemlock:$cluster
next=$image-next
scratch=$(mktemp -d .tmp/operator-clients.XXXXXXXX)
created=no
forward=
cleanup() {
    if [[ -n $forward ]]; then kill "$forward" 2>/dev/null || true; fi
    if [[ $created == yes ]]; then delete_cluster; fi
    docker image rm "$image" "$next" >/dev/null 2>&1 || true
    rm -f "$scratch/hemlock" "$scratch/forward" "$scratch/private" "$scratch/public"
    rm -f "$scratch/old/"{Chart,values}.yaml "$scratch/old/templates/operator.yaml" "$scratch/old/crds/"{keycloaks,keycloakrealmimports}.yaml
    if [[ -d $scratch/old ]]; then rmdir "$scratch/old/templates" "$scratch/old/crds" "$scratch/old"; fi
    rmdir "$scratch"
}
trap cleanup EXIT
build_image
new_cluster
created=yes
load_image
# Install through Helm so it owns the two original CRDs, not the client CRDs.
mkdir -p "$scratch/old/"{templates,crds}
cp deploy/operator/{Chart,values}.yaml "$scratch/old/"
cp deploy/operator/templates/operator.yaml "$scratch/old/templates/"
cp deploy/operator/crds/{keycloaks,keycloakrealmimports}.yaml "$scratch/old/crds/"
release() {
    local_cluster
    helm --kubeconfig "$KUBECONFIG" --kube-context "$context" "$@" --namespace "$space"
}
release install hemlock-operator "$scratch/old" --set-string image="$image"
prepare_operator
admin=$(openssl rand -hex 24)
printf %s "$admin" | k create secret generic example-admin --from-literal=client-id=admin-service --from-file=client-secret=/dev/stdin
IMAGE=$image yq '.spec.image = strenv(IMAGE) | .spec.features.enabled = ["client-admin-api:v2"] | .spec.bootstrapAdmin.service.secret = "example-admin"' deploy/operator/examples/server.yaml | k create -f -
operator_ready
identity() { op get kc/example -o jsonpath='{.metadata.uid}:{.metadata.generation}'; }
check_optional() {
    local lines
    lines=$(op logs "$(leader)")
    [[ $(grep -Fc 'KeycloakOIDCClient, KeycloakSAMLClient not installed' <<<"$lines") == 1 ]]
    grep -Fq 'helm show crds deploy/operator | kubectl apply --server-side --force-conflicts -f -' <<<"$lines"
    op get kc/example -o json | jq -e '.status.conditions[] | select(.type=="HasErrors").status == "False"' >/dev/null
}
(
    # The two CRDs come from a different release. This installation owns none.
    space=external
    k create namespace "$space"
    release install hemlock-operator deploy/operator --skip-crds --set-string image="$image"
    prepare_operator
    op create -f deploy/operator/examples/server.yaml
    operator_ready
    check_optional
    release uninstall hemlock-operator
    k delete namespace "$space" --wait=false
)
original=$(identity)
release upgrade hemlock-operator deploy/operator --reuse-values --set-string image="$next"
op rollout status deploy/hemlock-operator --timeout=120s
for _ in {1..40}; do
    current=$(leader)
    [[ -n $current && $current != "$first" ]] && break
    sleep 2
done
[[ -n $current && $current != "$first" ]]
op delete service/example-service
op wait --for=create service/example-service --timeout=90s
import_shop
check_optional
local_cluster
helm show crds deploy/operator | kubectl apply --server-side --force-conflicts -f -
k wait --for=condition=Established -f deploy/operator/crds --timeout=60s
[[ $(identity) == "$original" ]]
k apply --server-side -f "$sample"
k get keycloakoidcclient/test-serialization-oidc-client -o json | jq -e '.spec.client.auth.secretRef == {name:"my-secret",key:"secret-key"}' >/dev/null
k wait --for=condition=HasErrors keycloakoidcclient/test-serialization-oidc-client --timeout=90s
[[ $(leader) == "$current" && $(identity) == "$original" ]]
k delete -f "$sample" --timeout=90s

token() {
    printf %s "$2" | curl "${options[@]}" --data "grant_type=client_credentials&client_id=$1" --data-urlencode client_secret@- \
        "$base/realms/master/protocol/openid-connect/token" | jq -er '.access_token | select(type == "string" and length > 0)'
}
get_client() {
    printf 'Authorization: Bearer %s\n' "$bearer" | curl "${options[@]}" -H @- "$base/admin/api/master/clients/v2/$1"
}
rotate() {
    secret=$(openssl rand -hex 24)
    printf %s "$secret" | k create secret generic app --from-file=value=/dev/stdin --dry-run=client -o json |
        jq '.metadata.labels={"operator.keycloak.org/kind":"KeycloakOIDCClient"}' | k apply --server-side -f -
}
clients() {
    local scheme=$1 port=$2 address base bearer secret previous fingerprint diagnostics
    local -a options=(--noproxy '*' -fsS --max-time 20)
    base=$scheme://localhost:$port
    if [[ $scheme == https ]]; then options+=(--cacert "$scratch/public"); fi
    local_cluster
    kubectl --kubeconfig "$KUBECONFIG" --context "$context" port-forward --address 127.0.0.1 service/example-service ":$port" >"$scratch/forward" &
    forward=$!
    for _ in {1..100}; do
        address=$(awk '/Forwarding from/{print $3; exit}' "$scratch/forward")
        [[ -n $address ]] && break
        sleep 0.1
    done
    [[ $address == 127.0.0.1:* ]]
    options+=(--connect-to "localhost:$port:$address")
    bearer=$(token admin-service "$admin")
    rotate
    k create -f - <<'YAML'
apiVersion: k8s.keycloak.org/v2alpha1
kind: KeycloakOIDCClient
metadata: {name: app}
spec:
  keycloakCRName: example
  realm: master
  client:
    enabled: true
    loginFlows: [SERVICE_ACCOUNT]
    auth: {method: client-secret, secretRef: {name: app, key: value}}
---
apiVersion: k8s.keycloak.org/v2alpha1
kind: KeycloakSAMLClient
metadata: {name: saml}
spec:
  keycloakCRName: example
  realm: master
  client: {enabled: true, signAssertions: true, nameIdFormat: email}
YAML
    local oidc=keycloakoidcclient/app saml=keycloaksamlclient/saml
    k wait --for=jsonpath='{.status.uuid}' "$oidc" "$saml" --timeout=150s
    for resource in "$oidc" "$saml"; do
        get_client "${resource#*/}" | jq -e --arg uuid "$(k get "$resource" -o jsonpath='{.status.uuid}')" '.uuid == $uuid and .enabled' >/dev/null
        k patch "$resource" --type=merge -p '{"spec":{"client":{"description":"changed"}}}'
    done
    k wait --for=jsonpath='{.status.observedGeneration}'=2 "$oidc" "$saml" --timeout=120s
    for id in app saml; do get_client "$id" | jq -e '.description == "changed"' >/dev/null; done
    token app "$secret" >/dev/null
    previous=$secret
    fingerprint=$(k get "$oidc" -o jsonpath='{.status.hash}')
    rotate
    for _ in {1..40}; do
        if [[ $(k get "$oidc" -o jsonpath='{.status.hash}') != "$fingerprint" ]]; then break; fi
        sleep 2
    done
    token app "$secret" >/dev/null
    if token app "$previous" >/dev/null 2>&1; then echo 'Previous client secret still works' >&2; exit 1; fi
    diagnostics=$(k logs -l app=hemlock-operator --tail=-1; k get events -o json; k get "$oidc" "$saml" -o json | jq '.items[].status')
    for value in "$previous" "$secret" "$bearer" "$admin"; do [[ $diagnostics != *"$value"* ]]; done
    k delete "$oidc" "$saml" --timeout=120s
    for id in app saml; do
        code=$(printf 'Authorization: Bearer %s\n' "$bearer" | curl "${options[@]}" --no-fail -H @- -o /dev/null -w '%{http_code}' "$base/admin/api/master/clients/v2/$id")
        [[ $code == 404 ]]
    done
    kill "$forward"
    wait "$forward" || true
    forward=
    echo "Client creation, changes, secret rotation, sign-in and deletion passed over $scheme"
}
clients http 8080
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -days 1 -subj /CN=localhost \
    -addext subjectAltName=DNS:localhost -addext basicConstraints=critical,CA:FALSE -keyout "$scratch/private" -out "$scratch/public" 2>/dev/null
k create secret tls endpoint --cert="$scratch/public" --key="$scratch/private"
k patch kc/example --type=merge -p '{"spec":{"http":{"httpEnabled":false,"tlsSecret":"endpoint"},"hostname":{"hostname":"https://localhost:8443"}}}'
k wait --for=jsonpath='{.spec.template.spec.containers[0].ports[0].containerPort}'=8443 sts/example --timeout=180s
k rollout status sts/example --timeout=240s
operator_ready
clients https 8443
