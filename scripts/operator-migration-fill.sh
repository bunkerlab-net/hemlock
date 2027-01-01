#!/usr/bin/env bash
# Fill a disposable Keycloak for migration tests. Set ADMIN and PASSWORD and pass the base URL.
# Never use these accounts, client secrets or the OTP seed outside a test.
set -euo pipefail
url=${1:?Pass the URL of an empty Keycloak server}
url=${url%/}
token=$(printf %s "${PASSWORD:?Set PASSWORD}" | curl -fsS "$url/realms/master/protocol/openid-connect/token" \
    -d client_id=admin-cli -d grant_type=password --data-urlencode "username=${ADMIN:?Set ADMIN}" \
    --data-urlencode password@- | jq -er .access_token)

api() {
    local path=$1
    shift
    curl -fsS --header @<(printf 'Authorization: Bearer %s\n' "$token") "$url/admin/realms$path" "$@"
}
post() { api "$1" -H 'Content-Type: application/json' --data-binary @-; }

post '' <<'JSON'
{
  "realm":"garden", "enabled":true, "sslRequired":"none", "organizationsEnabled":true, "eventsEnabled":true,
  "roles":{"realm":[{"name":"gardener"}]}, "groups":[{"name":"green","realmRoles":["gardener"]}],
  "clients":[
    {"clientId":"shed", "enabled":true, "secret":"garden-secret", "directAccessGrantsEnabled":true, "publicClient":false,
     "protocolMappers":[{"name":"groups", "protocol":"openid-connect", "protocolMapper":"oidc-group-membership-mapper",
                         "config":{"claim.name":"groups", "full.path":"true", "access.token.claim":"true"}}]},
    {"clientId":"park", "enabled":true, "publicClient":true, "directAccessGrantsEnabled":true}
  ],
  "users":[
    {"username":"ivy", "firstName":"Ivy", "lastName":"Green", "email":"ivy@example.org", "emailVerified":true,
     "enabled":true, "groups":["/green"], "credentials":[{"type":"password", "value":"Garden-123"}]},
    {"username":"fern", "firstName":"Fern", "lastName":"Green", "email":"fern@example.org", "emailVerified":true,
     "enabled":true, "groups":["/green"], "credentials":[
       {"type":"password", "value":"Garden-456"},
       {"type":"otp", "userLabel":"watch", "secretData":"{\"value\":\"12345678901234567890\"}",
        "credentialData":"{\"subType\":\"totp\",\"digits\":6,\"counter\":0,\"period\":30,\"algorithm\":\"HmacSHA1\"}"}
     ]}
  ]
}
JSON
post /garden/organizations <<<'{"name":"Nursery","alias":"nursery","domains":[{"name":"nursery.example.org"}]}'
post /garden/client-scopes <<<'{"name":"plants","protocol":"openid-connect"}'
post /garden/identity-provider/instances <<'JSON'
{"alias":"orchard", "providerId":"oidc", "enabled":false,
 "config":{"clientId":"garden", "clientSecret":"orchard-secret",
           "authorizationUrl":"https://orchard.example.org/auth", "tokenUrl":"https://orchard.example.org/token"}}
JSON
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 2>/dev/null |
    jq -Rs '{name:"garden-rsa",providerId:"rsa",providerType:"org.keycloak.keys.KeyProvider",
             config:{priority:["200"],enabled:["true"],active:["true"],algorithm:["RS256"],privateKey:[.]}}' |
    post /garden/components
ivy=$(api '/garden/users?username=ivy' | jq -er '.[0].id')
api /garden/roles/offline_access | jq '[.]' | post "/garden/users/$ivy/role-mappings/realm"

post '' <<'JSON'
{"realm":"pond", "enabled":true, "sslRequired":"none",
 "users":[{"username":"reed", "enabled":true, "firstName":"Reed", "lastName":"Lake", "email":"reed@example.org",
           "credentials":[{"type":"password", "value":"Pond-123"}]}]}
JSON
