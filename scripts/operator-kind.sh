#!/usr/bin/env bash
# Sourced by both Kind tests. Use one binary for the controller, servers and Jobs.
declare scratch cluster space
image=ghcr.io/bunkerlab-net/hemlock:e2e
next=ghcr.io/bunkerlab-net/hemlock:next
build_image() {
    if [[ -n ${OPERATOR_BINARY:-} ]]; then cp "$OPERATOR_BINARY" "$scratch/hemlock"
    else scripts/heavy.sh mise exec -- blood build hemlock.main --dev -o "$scratch/hemlock"; fi
    docker build -q -t "$image" -t "$next" -f deploy/operator/Dockerfile.kind "$scratch"
    docker run --rm "$image" operator --help >/dev/null
}
load_image() {
    local_cluster
    kind load docker-image --name "$cluster" "$image" "$next"
}
op() { k -n "$space" "$@"; }
leader() { op get lease/hemlock-operator -o jsonpath='{.spec.holderIdentity}'; }
install_operator() {
    k create -f deploy/operator/crds
    k wait --for=condition=Established crd/keycloaks.k8s.keycloak.org crd/keycloakrealmimports.k8s.keycloak.org --timeout=60s
    helm template operator deploy/operator -n "$space" --set-string "image=$image" | op create -f -
    op rollout status deploy/hemlock-operator --timeout=120s
    op wait --for=jsonpath='{.spec.holderIdentity}' lease/hemlock-operator --timeout=60s
    first=$(leader)
    [[ -n $first ]]
    password=$(openssl rand -hex 24)
    dbpass=$(openssl rand -hex 24)
    printf '%s' "$password" | op create secret generic login --from-file=password=/dev/stdin
    printf '%s' "$dbpass" | op create secret generic database --from-literal=username=hemlock --from-file=password=/dev/stdin
    op create -f deploy/operator/examples/database.yaml
    op rollout status deployment/database --timeout=120s
}
operator_ready() {
    op wait --for=condition=Ready kc/example --timeout=240s
    op get kc/example -o json | jq -e '.status.observedGeneration == .metadata.generation and .status.instances == .spec.instances' >/dev/null
}
import_shop() {
    op create -f deploy/operator/examples/realm.yaml
    op wait --for=condition=Done keycloakrealmimport/shop --timeout=180s
    op wait --for=condition=Complete job/shop --timeout=30s
}
update_shop() {
    op patch kc/example --type=merge -p "{\"spec\":{\"image\":\"$next\"}}"
    op wait --for=jsonpath='{.spec.template.spec.containers[0].image}'="$next" sts/example --timeout=180s
    op rollout status sts/example --timeout=240s
    op wait --for=condition=Complete job/example-update-job --timeout=30s
    operator_ready
    op get kc/example -o json | jq -e '.status.conditions[] | select(.type=="RecreateUpdateUsed").status == "False"' >/dev/null
}
