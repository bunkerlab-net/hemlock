#!/usr/bin/env bash
# Reconcile an existing user without replacing later wallet activity.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
umask 077
work=$(mktemp -d "$PWD/.tmp/apply-wallet.XXXXXXXX")
cleanup() {
    if [[ -n ${server:-} ]]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    rm -r "$work"
}
trap cleanup EXIT
mkdir "$work/import"
port=${PORT:-28745}
base=http://127.0.0.1:$port
password=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
jq -n '{realm:"archive",enabled:true,sslRequired:"none",verifiableCredentialsEnabled:true,adminEventsEnabled:true,
    clients:[{clientId:"wallet",id:"phone"}],
    clientScopes:["permit","badge","extra"|{name:.,protocol:"oid4vc",attributes:{"vc.format":"jwt_vc_json"}}],
    users:[{username:"ada",id:"ada",enabled:true,
        verifiableCredentials:["permit","extra"|{credentialScopeName:.,revision:"current",createdDate:1000,updatedDate:3000}],
        issuedVerifiableCredentials:[{userId:"ada",credentialType:"permit",clientId:"phone",revision:"current",issuedAt:4000}]}]}' >"$work/import/archive-realm.json"
jq -n '{realm:"archive",users:[{username:"ada",verifiableCredentials:["permit","badge"|{credentialScopeName:.,revision:"old",createdDate:500}],
    issuedVerifiableCredentials:[{userId:"ada",credentialType:"permit",clientId:"phone",revision:"old",issuedAt:700}]}]}' >"$work/desired.json"
HEMLOCK_FEATURES=oid4vc-vci HEMLOCK_IMPORT_DIR="$work/import" HEMLOCK_IMPORT_REALM=true HEMLOCK_HOSTNAME_STRICT=false \
    HEMLOCK_DB_URL="sqlite:$work/db" HEMLOCK_HTTP_HOST=127.0.0.1 HEMLOCK_HTTP_PORT="$port" HEMLOCK_HTTP_MANAGEMENT_PORT=$((port+1)) \
    HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=owner HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD="$password" HEMLOCK_SHUTDOWN_DELAY_MS=0 \
    target/hemlock start >"$work/server.log" 2>&1 &
server=$!
curl -fs --retry-connrefused --retry 60 --retry-delay 1 -o /dev/null "$base/realms/archive/.well-known/openid-configuration"
token=$(curl -fsS "$base/realms/master/protocol/openid-connect/token" -d client_id=admin-cli -d grant_type=password -d username=owner --data-urlencode "password=$password" | jq -er .access_token)
admin() { curl -fsS -H "Authorization: Bearer $token" "$base/admin/realms/archive/$1"; }
records() {
    admin users/ada/vc/credentials | jq -S 'sort_by(.credentialScopeName)' >"$work/$1-grants"
    admin users/ada/vc/issued-credentials | jq -S 'sort_by(.id)' >"$work/$1-issued"
    admin admin-events | jq -S . >"$work/$1-events"
}
records before
jq -e 'map(.credentialScopeName)==["extra","permit"]' "$work/before-grants" >/dev/null
jq -e 'length==1 and .[0].issuedAt==4000' "$work/before-issued" >/dev/null
for run in first second uncached; do
    options=()
    if [[ $run == uncached ]]; then options+=(--import.cache.enabled=false); fi
    (cd "$work" && KEYCLOAK_AUTHORIZATION="$token" "$OLDPWD/target/hemlock" apply --keycloak.url="$base" --import.files.locations=desired.json "${options[@]}")
    records "$run"
    jq -e 'map(.credentialScopeName)==["badge","extra","permit"]' "$work/$run-grants" >/dev/null
    jq -S 'map(select(.credentialScopeName!="badge"))' "$work/$run-grants" | cmp - "$work/before-grants"
    cmp "$work/before-issued" "$work/$run-issued"
done
jq -e 'any(.[]; .resourcePath=="users/ada/vc/credentials" and .operationType=="CREATE")' "$work/first-events" >/dev/null
cmp "$work/first-grants" "$work/second-grants"
cmp "$work/first-events" "$work/second-events"
# A forced import writes realm settings but must not touch the user.
for run in second uncached; do
    jq -S 'map(select(.resourceType=="USER"))' "$work/$run-events" >"$work/$run-user-events"
done
cmp "$work/second-user-events" "$work/uncached-user-events"
printf 'Existing user: added one grant, retained two grants and one issuance, no second write.\n'
