#!/usr/bin/env bash
# Records how Keycloak 26.8.4 describes the steps of a login, the ways to authenticate a client and the
# required actions, for the answers of `serum`. Run it again when the reference version changes, and read
# the difference. Needs Docker, curl and jq.
#
# It writes packages/serum/src/providers.blood. KEYCLOAK_URL names a running Keycloak to ask, whose
# administrator is ASSAY_ADMIN_USER with ASSAY_ADMIN_PASSWORD. Without it, the script starts one.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=packages/serum/src/providers.blood
user=${ASSAY_ADMIN_USER:-admin} password=${ASSAY_ADMIN_PASSWORD:-admin}
realm=record-providers
name=
work=$(mktemp -d)

cleanup() {
    if [ -n "$name" ]; then docker rm --force --volumes "$name" > /dev/null 2>&1 || true; fi
    rm -r "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

url=${KEYCLOAK_URL:-}
if [ -z "$url" ]; then
    name="hemlock-record-providers-$$"
    # The container's own time limit removes it if this script is killed.
    docker run --detach --rm --name "$name" --memory 1g --publish 127.0.0.1::8080 \
        --env KC_BOOTSTRAP_ADMIN_USERNAME="$user" --env KC_BOOTSTRAP_ADMIN_PASSWORD="$password" \
        --entrypoint timeout "$image" 600 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false > /dev/null
    url="http://$(docker port "$name" 8080)"
    tries=0
    until curl --fail --silent --max-time 2 --output /dev/null "$url/realms/master"; do
        tries=$((tries + 1))
        if [ "$tries" -gt 180 ]; then
            docker logs --tail 30 "$name" >&2
            exit 1
        fi
        sleep 1
    done
fi

token=$(curl --fail --silent --show-error "$url/realms/master/protocol/openid-connect/token" \
    --data grant_type=password --data client_id=admin-cli --data-urlencode "username=$user" --data-urlencode "password=$password" | jq --raw-output .access_token)

# admin METHOD PATH [JSON]. It has to succeed.
admin() {
    curl --fail --silent --show-error --request "$1" "$url/admin/realms$2" --header "Authorization: Bearer $token" \
        ${3:+--header "Content-Type: application/json" --data "$3"}
}

curl --silent --output /dev/null --request DELETE "$url/admin/realms/$realm" --header "Authorization: Bearer $token"
admin POST "" "{\"realm\": \"$realm\", \"enabled\": true}"
base=/$realm/authentication

# steps KIND LIST FLOW. A flow of its own tells which requirements each of them can have.
steps() {
    admin POST "$base/flows" "{\"alias\": \"$1\", \"providerId\": \"$3\", \"topLevel\": true}"
    admin GET "$base/$2" > "$work/list.json"
    for id in $(jq --raw-output '.[].id' "$work/list.json"); do
        admin POST "$base/flows/$1/executions/execution" "{\"provider\": \"$id\"}"
        admin GET "$base/config-description/$id" | jq '.properties'
    done | jq --slurp . > "$work/properties.json"
    admin GET "$base/flows/$1/executions" > "$work/executions.json"
    jq --compact-output --arg kind "$1" --slurpfile properties "$work/properties.json" --slurpfile executions "$work/executions.json" '
        to_entries[] | .value as $own | ($executions[0][] | select(.providerId == $own.id)) as $step |
        {kind: $kind, id: $own.id, displayName: $own.displayName, description: $own.description, configurable: $step.configurable,
         supportsSecret: $own.supportsSecret, choices: $step.requirementChoices, properties: $properties[0][.key]}' "$work/list.json"
}

{
    steps step authenticator-providers basic-flow
    steps action form-action-providers form-flow
    admin GET "$base/per-client-config-description" > "$work/clients.json"
    steps client client-authenticator-providers client-flow | jq --compact-output --slurpfile clients "$work/clients.json" '. + {perClient: $clients[0][.id]}'
    # A page can only be the step that runs a flow of actions.
    admin GET "$base/form-providers" | jq --compact-output '.[] | {kind: "form", id, displayName, description, configurable: false, choices: ["REQUIRED", "DISABLED"], properties: []}'
    admin GET "$base/required-actions" | jq --raw-output '.[].alias' > "$work/duties"
    while read -r alias; do admin DELETE "$base/required-actions/$alias"; done < "$work/duties"
    admin GET "$base/unregistered-required-actions" > "$work/duties.json"
    for id in $(jq --raw-output '.[].providerId' "$work/duties.json"); do
        # Only those with settings have a description of them.
        { curl --fail --silent "$url/admin/realms$base/required-actions/$id/config-description" --header "Authorization: Bearer $token" || echo '{}'; } |
            jq --compact-output --arg id "$id" --slurpfile all "$work/duties.json" '
                {kind: "duty", id: $id, displayName: ($all[0][] | select(.providerId == $id) | .name), configurable: has("properties"), properties: (.properties // [])}'
    done
} | jq --compact-output 'del(..| nulls) | walk(if type == "string" then gsub("\\bKeycloak\\b"; "Hemlock") else . end)' | sort > "$work/rows"
admin DELETE "/$realm"

{
    echo '/// The steps of a login, the ways to authenticate a client and the required actions, as the admin API describes them.'
    echo '/// Written by scripts/record-providers.sh.'
    echo 'namespace serum'
    echo
    echo "const PROVIDER_ROWS: [str; $(wc -l < "$work/rows")] = ["
    sed 's/^/    r#"/; s/$/"#,/' "$work/rows"
    echo ']'
} > "$out"
echo "wrote $out"
