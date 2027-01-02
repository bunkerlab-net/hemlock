#!/usr/bin/env bash
# Exchange a realm's grant snapshots and wallet history with Keycloak. Build target/hemlock first.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
umask 077
mkdir -p .tmp
work=$(mktemp -d "$PWD/.tmp/credential-files.XXXXXX")
image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
pgimage=docker.io/postgres:19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8
pg=''
kc=''
cleanup() {
    if [[ -n $pg ]]; then docker stop "$pg" >/dev/null; fi
    if [[ -n $kc ]]; then docker stop -t 1 "$kc" >/dev/null; fi
}
trap cleanup EXIT
printf 'Working files: %s\n' "$work"
pg=$(docker run --rm -d -e POSTGRES_PASSWORD=transfer -p 127.0.0.1::5432 "$pgimage")
kc=$(docker run --rm -d --memory 1500m --entrypoint sleep "$image" 1800)
address=$(docker port "$pg" 5432/tcp)
for _ in {1..60}; do
    if docker exec "$pg" pg_isready -q -h 127.0.0.1 -U postgres; then break; fi
    sleep 1
done
jq -n '{realm:"archive",id:"archive",enabled:true,verifiableCredentialsEnabled:true,
    clients:[{clientId:"wallet",id:"phone"}],
    clientScopes:[{name:"permit",protocol:"oid4vc",attributes:{"vc.credential_configuration_id":"permit_jwt","vc.format":"jwt_vc_json"}},
                  {name:"badge",protocol:"oid4vc",attributes:{"vc.credential_configuration_id":"badge_sd","vc.format":"dc+sd-jwt"}}],
    users:[range(2) | "person\(.)" as $who | {id:$who,username:$who,enabled:true,
        verifiableCredentials:[
            {credentialScopeName:"permit",credentialConfigurationId:"permit_jwt",revision:"b",createdDate:1000,updatedDate:3000,userAttributes:{city:["Paris"],name:[$who]}},
            {credentialScopeName:"badge",credentialConfigurationId:"badge_sd",revision:"c",createdDate:4000,updatedDate:4000,userAttributes:{city:["Bern"]}}],
        issuedVerifiableCredentials:[
            {userId:$who,credentialType:"permit",clientId:"phone",revision:"a",issuedAt:2000,expiresAt:3500},
            {userId:$who,credentialType:"permit",clientId:"phone",revision:"b",issuedAt:3500,expiresAt:4000000000000},
            {userId:$who,credentialType:"badge",clientId:"phone",revision:"c",issuedAt:5000}]}]}' >"$work/seed.json"

# Issuance IDs are assigned afresh on import. Every other field, including expiry and revision, must survive.
records() {
    jq -Se '[if type=="array" then .[] else . end | select(.realm=="archive") | .users[] | select(.username | startswith("person")) |
      {id, username,verifiableCredentials:(.verifiableCredentials|sort_by(.credentialScopeName)),
       issuedVerifiableCredentials:(.issuedVerifiableCredentials|map(del(.id))|sort_by(.issuedAt))}] | sort_by(.id)' "$work/$1.json"
}
records seed >"$work/expected"
exchange() {
    local label=$1
    target/hemlock import --file "$work/seed.json" >>"$work/hemlock.log" 2>&1
    target/hemlock export --realm archive --file "$work/$label-out.json" >>"$work/hemlock.log" 2>&1
    diff -u "$work/expected" <(records "$label-out")
    docker cp --quiet "$work/$label-out.json" "$kc:/tmp/in.json"
    docker exec -u 0 "$kc" chmod a+r /tmp/in.json
    docker exec "$kc" /opt/keycloak/bin/kc.sh import --file /tmp/in.json "${flags[@]}" >>"$work/keycloak.log" 2>&1
    docker exec "$kc" /opt/keycloak/bin/kc.sh export --realm archive --file "/tmp/$label.json" "${flags[@]}" >>"$work/keycloak.log" 2>&1
    docker cp --quiet "$kc:/tmp/$label.json" "$work/$label.json"
    diff -u "$work/expected" <(records "$label")
    target/hemlock import --file "$work/$label.json" >>"$work/hemlock.log" 2>&1
    target/hemlock export --realm archive --file "$work/$label-back.json" >>"$work/hemlock.log" 2>&1
    diff -u "$work/expected" <(records "$label-back")
    printf '%s: 4 grants and 6 issuances equal both ways\n' "$label"
}
for mode in on off; do
    flags=()
    if [[ $mode == on ]]; then export HEMLOCK_FEATURES=oid4vc-vci; flags=(--features=oid4vc-vci); else unset HEMLOCK_FEATURES; fi
    HEMLOCK_DB_URL="sqlite:$work/$mode.db" exchange "sqlite-$mode"
    HEMLOCK_DB_URL="postgresql://postgres:transfer@$address/postgres?sslmode=disable" exchange "pg-$mode"
done
