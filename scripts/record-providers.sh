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
        --entrypoint timeout "$image" 600 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false --features=instagram-broker,spiffe > /dev/null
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

# The types of identity providers, each with the mappers that fit it. `instagram` and `spiffe` need their features.
: > "$work/kinds"
: > "$work/mappers"
brokers=/$realm/identity-provider
for kind in oidc keycloak-oidc oauth2 saml jwt-authorization-grant kubernetes bitbucket facebook github gitlab google linkedin-openid-connect microsoft openshift-v4 paypal stackoverflow twitter instagram spiffe; do
    # Keycloak has no answer about SPIFFE, so this one is like that for Kubernetes.
    if [ "$kind" = spiffe ]; then
        jq --null-input '{name: "SPIFFE", id: "spiffe", configProperties: [], helpText: "", configMetadata: []}' > "$work/kind.json"
    else
        admin GET "$brokers/providers/$kind" > "$work/kind.json"
    fi
    server=https://kin.example
    # OpenShift asks its server when it starts, so its mappers come from the source: they are those of OAuth.
    if [ "$kind" = openshift-v4 ]; then
        jq --null-input '{"openshift-v4-user-attribute-mapper": null, "oidc-username-idp-mapper": null}' > "$work/types.json"
    else
        admin POST "$brokers/instances" "{\"alias\": \"$kind\", \"providerId\": \"$kind\", \"config\": {\"clientId\": \"c\", \"clientSecret\": \"s\", \"authorizationUrl\": \"$server/a\", \"tokenUrl\": \"$server/t\", \"userInfoUrl\": \"$server/u\", \"jwksUrl\": \"$server/j\", \"trustDomain\": \"spiffe://kin.example\", \"bundleEndpoint\": \"$server/b\"$([ "$kind" = google ] || echo ", \"issuer\": \"$server/$kind\"")}}"
        admin GET "$brokers/instances/$kind/mapper-types" > "$work/types.json"
    fi
    jq --raw-output --arg kind "$kind" --slurpfile own "$work/kind.json" '[$kind, ($own[0] | del(..| nulls) | tojson), (keys | join(" "))] | @json' "$work/types.json" >> "$work/kinds"
    jq --raw-output 'to_entries[] | select(.value) | [.key, (.value | del(..| nulls) | tojson)] | @json' "$work/types.json" >> "$work/mappers"
done
# rows NAME FIELDS FILE. A list of tuples in Blood.
rows() {
    echo
    echo "const $1: [($2); $(wc -l < "$3")] = ["
    jq --raw-output '"    (" + (map("r#\"" + gsub("\\bKeycloak\\b"; "Hemlock") + "\"#") | join(", ")) + "),"' "$3"
    echo ']'
}
sort --unique "$work/mappers" > "$work/genes"
{
    echo '/// The types of identity providers and of their mappers, as the admin API describes them.'
    echo '/// Written by scripts/record-providers.sh.'
    echo 'namespace serum'
    rows BROKER_KINDS 'str, str, str' "$work/kinds"
    rows BROKER_MAPPERS 'str, str' "$work/genes"
} > packages/serum/src/broker_rows.blood
echo "wrote packages/serum/src/broker_rows.blood"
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
