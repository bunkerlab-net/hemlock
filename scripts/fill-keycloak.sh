#!/usr/bin/env bash
# Fills a running Keycloak 26.8.4 with a realm that has something of every kind, also what the scenarios of assay leave
# empty. `scripts/compare-migration.sh` uses it.
#
# Usage: scripts/fill-keycloak.sh URL [NAME OF THE REALM]
#
# DIRECTORY, if it is set, is the URL at which Keycloak finds the directory of `scripts/openldap-people.sh`. Its users are not
# imported then, so Keycloak keeps what it knows about them in tables of their own.
# KEYCLOAK_ADMIN and KEYCLOAK_ADMIN_PASSWORD name the administrator, by default admin and admin.
set -euo pipefail
url=${1%/}
realm=${2:-clinic}
admin=${KEYCLOAK_ADMIN:-admin} password=${KEYCLOAK_ADMIN_PASSWORD:-admin}

grant() { curl -fsS "$url/realms/$1/protocol/openid-connect/token" "${@:2}"; }
token() { grant master -d client_id=admin-cli -d grant_type=password --data-urlencode "username=$admin" --data-urlencode "password=$password" | jq -er .access_token; }
# call METHOD PATH [JSON]: one request to the admin API of the realm.
call() {
    curl --fail-with-body -sS -X "$1" -H "Authorization: Bearer $key" -H 'Content-Type: application/json' ${3:+--data-binary "$3"} "$url/admin/realms/$realm$2" || {
        echo "fill-keycloak: $1 $2 failed" >&2
        return 1
    }
}
id_of() { call GET "$1" | jq -er --arg name "$3" --arg field "$2" '.[] | select(.[$field] == $name) | .id'; }

key=$(token)
curl --fail-with-body -sS -H "Authorization: Bearer $key" -H 'Content-Type: application/json' --data-binary @- "$url/admin/realms" << JSON
{
  "realm": "$realm", "displayName": "Clinic é ü 病院", "displayNameHtml": "<b>Clinic</b>", "enabled": true, "sslRequired": "none", "notBefore": 0,
  "registrationAllowed": true, "rememberMe": true, "verifyEmail": false, "resetPasswordAllowed": true, "editUsernameAllowed": true, "userManagedAccessAllowed": true,
  "bruteForceProtected": true, "failureFactor": 3, "bruteForceStrategy": "LINEAR", "maxFailureWaitSeconds": 86400, "waitIncrementSeconds": 86400, "maxDeltaTimeSeconds": 86400,
  "passwordPolicy": "length(8) and notUsername and hashIterations(1000) and passwordHistory(2)",
  "otpPolicyType": "hotp", "otpPolicyAlgorithm": "HmacSHA256", "otpPolicyDigits": 8, "otpPolicyInitialCounter": 7, "otpPolicyLookAheadWindow": 3, "otpPolicyPeriod": 30,
  "webAuthnPolicyRpEntityName": "Clinic", "webAuthnPolicySignatureAlgorithms": ["ES256", "ES512"], "webAuthnPolicyAcceptableAaguids": ["08987058-cadc-4b81-b6e1-30de50dcbe96"],
  "webAuthnPolicyExtraOrigins": ["https://app.clinic.test"], "webAuthnPolicyPasswordlessPasskeysEnabled": true,
  "accessTokenLifespan": 240, "ssoSessionIdleTimeout": 7200, "ssoSessionMaxLifespan": 86400, "ssoSessionIdleTimeoutRememberMe": 90000, "ssoSessionMaxLifespanRememberMe": 2000000,
  "offlineSessionMaxLifespanEnabled": true, "offlineSessionMaxLifespan": 4000000, "clientSessionIdleTimeout": 7000, "actionTokenGeneratedByUserLifespan": 600,
  "eventsEnabled": true, "eventsExpiration": 864000, "eventsListeners": ["jboss-logging"], "enabledEventTypes": ["LOGIN", "LOGIN_ERROR", "LOGOUT"], "adminEventsEnabled": true, "adminEventsDetailsEnabled": true,
  "internationalizationEnabled": true, "supportedLocales": ["en", "de"], "defaultLocale": "de", "organizationsEnabled": true, "adminPermissionsEnabled": true,
  "smtpServer": {"host": "mail.clinic.test", "from": "no-reply@clinic.test", "auth": "true", "user": "mailer", "password": "mail-secret"},
  "browserSecurityHeaders": {"contentSecurityPolicy": "frame-src 'self'; object-src 'none';", "xRobotsTag": "noindex"},
  "attributes": {"colour": "red", "empty": "", "cibaInterval": "9", "frontendUrl": ""},
  "roles": {
    "realm": [
      {"name": "doctor", "description": "Treats", "attributes": {"floor": ["1", "2"], "wing": ["west"]}},
      {"name": "chief", "composite": true, "composites": {"realm": ["doctor"], "client": {"ward": ["nurse"]}}}
    ],
    "client": {"ward": [{"name": "nurse", "attributes": {"shift": ["night"]}}]}
  },
  "groups": [
    {"name": "staff", "description": "Everybody", "attributes": {"site": ["north", "south"]}, "realmRoles": ["doctor"], "subGroups": [
      {"name": "night", "clientRoles": {"ward": ["nurse"]}, "subGroups": [{"name": "on call"}]}, {"name": "day/short"}]},
    {"name": "guests"}
  ],
  "defaultGroups": ["/guests"],
  "clients": [
    {"clientId": "ward", "name": "Ward", "secret": "ward-secret", "redirectUris": ["http://app.clinic.test/*", "http://localhost/*"], "webOrigins": ["+"], "rootUrl": "http://app.clinic.test", "baseUrl": "/start",
     "adminUrl": "http://app.clinic.test/admin", "directAccessGrantsEnabled": true, "serviceAccountsEnabled": true, "frontchannelLogout": true, "nodeReRegistrationTimeout": 50, "registeredNodes": {"node1": 1700000000},
     "attributes": {"post.logout.redirect.uris": "http://app.clinic.test/bye"},
     "protocolMappers": [{"name": "fixed", "protocol": "openid-connect", "protocolMapper": "oidc-hardcoded-claim-mapper", "config": {"claim.name": "site", "claim.value": "north", "access.token.claim": "true"}}]},
    {"clientId": "portal", "publicClient": true, "consentRequired": true, "redirectUris": ["http://portal.clinic.test/*"], "directAccessGrantsEnabled": false, "fullScopeAllowed": false},
    {"clientId": "https://sp.clinic.test/saml", "protocol": "saml", "redirectUris": ["https://sp.clinic.test/*"], "attributes": {"saml.signing.certificate": "", "saml.client.signature": "false"}},
    {"clientId": "robot", "secret": "robot-secret", "standardFlowEnabled": false, "serviceAccountsEnabled": true}
  ],
  "scopeMappings": [{"client": "portal", "roles": ["doctor"]}],
  "clientScopeMappings": {"ward": [{"client": "portal", "roles": ["nurse"]}]},
  "identityProviders": [
    {"alias": "partner", "providerId": "oidc", "displayName": "Partner", "enabled": true, "storeToken": true, "trustEmail": true, "linkOnly": false, "firstBrokerLoginFlowAlias": "first broker login",
     "config": {"clientId": "clinic", "clientSecret": "partner-secret", "authorizationUrl": "https://partner.test/auth", "tokenUrl": "https://partner.test/token", "issuer": "https://partner.test", "hideOnLoginPage": "false"}},
    {"alias": "archive", "providerId": "saml", "enabled": false, "config": {"singleSignOnServiceUrl": "https://archive.test/sso", "nameIDPolicyFormat": "urn:oasis:names:tc:SAML:2.0:nameid-format:persistent"}}
  ],
  "identityProviderMappers": [{"name": "doctors", "identityProviderAlias": "partner", "identityProviderMapper": "oidc-hardcoded-role-idp-mapper", "config": {"role": "doctor", "syncMode": "INHERIT"}}],
  "users": [
    {"username": "ada", "enabled": true, "email": "ada@clinic.test", "emailVerified": true, "firstName": "Ada", "lastName": "Lovelace", "createdTimestamp": 1700000000123, "notBefore": 0,
     "attributes": {"floor": ["3", "1", "2"], "note": ["$(printf 'long %.0s' $(seq 600))"]}, "credentials": [{"type": "password", "value": "Ada-password-1"}],
     "realmRoles": ["chief", "default-roles-$realm"], "clientRoles": {"ward": ["nurse"], "realm-management": ["view-users"]}, "groups": ["/staff/night", "/guests"],
     "federatedIdentities": [{"identityProvider": "partner", "userId": "p-17", "userName": "ada.l"}],
     "clientConsents": [{"clientId": "portal", "grantedClientScopes": ["profile", "email"], "createdDate": 1700000000000, "lastUpdatedDate": 1700000001000}]},
    {"username": "bob", "enabled": true, "email": "bob@clinic.test", "firstName": "Bob", "lastName": "Ross", "requiredActions": ["UPDATE_PROFILE", "VERIFY_EMAIL"], "credentials": [{"type": "password", "value": "Bob-password-1"}]},
    {"username": "cid", "enabled": true, "email": "cid@clinic.test", "emailVerified": true, "firstName": "Cid", "lastName": "Short", "credentials": [{"type": "password", "value": "Cid-password-1"}]},
    {"username": "dee", "enabled": false, "credentials": [
      {"type": "password", "userLabel": "old", "secretData": "{\"value\":\"b2xk\",\"salt\":\"c2FsdHNhbHRzYWx0c2FsdA==\",\"additionalParameters\":{}}", "credentialData": "{\"hashIterations\":1,\"algorithm\":\"pbkdf2-sha256\",\"additionalParameters\":{}}"},
      {"type": "otp", "userLabel": "phone", "secretData": "{\"value\":\"12345678901234567890\"}", "credentialData": "{\"subType\":\"hotp\",\"digits\":8,\"counter\":7,\"period\":0,\"algorithm\":\"HmacSHA256\"}"}]}
  ]
}
JSON
key=$(token)

# What only requests can make.
call POST /client-scopes '{"name": "records", "description": "Files", "protocol": "openid-connect", "attributes": {"consent.screen.text": "Your files", "display.on.consent.screen": "true"},
    "protocolMappers": [{"name": "floor", "protocol": "openid-connect", "protocolMapper": "oidc-usermodel-attribute-mapper", "config": {"user.attribute": "floor", "claim.name": "floor", "access.token.claim": "true"}}]}'
call POST /client-scopes '{"name": "papers", "protocol": "saml"}'
call POST /localization/de '{"welcome": "Willkommen, {0}", "bye": "Tschüs"}'
call POST /clients-initial-access '{"count": 5, "expiration": 864000}' > /dev/null
call PUT /authentication/required-actions/CONFIGURE_TOTP/config '{"config": {"max_auth_age": "77"}}'
ward=$(id_of "/clients?clientId=ward" clientId ward)
call PUT "/clients/$ward" "$(call GET "/clients/$ward" | jq -c '.authorizationServicesEnabled = true')"
call POST "/clients/$ward/authz/resource-server/scope" '{"name": "read", "displayName": "Read", "iconUri": "https://app.clinic.test/read.png"}' > /dev/null
records=$(id_of /client-scopes name records)
call PUT "/clients/$ward/optional-client-scopes/$records"
call POST "/client-scopes/$records/scope-mappings/realm" "[$(call GET /roles/chief)]"
ada=$(id_of '/users?username=ada' username ada) bob=$(id_of '/users?username=bob' username bob) cid=$(id_of '/users?username=cid' username cid)
call POST "/clients/$ward/authz/resource-server/resource" '{"name": "chart", "type": "urn:chart", "uris": ["/charts/*", "/charts"], "scopes": [{"name": "read"}], "attributes": {"kind": ["paper", "film"]}, "displayName": "Charts"}' > /dev/null
call POST "/clients/$ward/authz/resource-server/resource" "{\"name\": \"ada's chart\", \"owner\": {\"id\": \"$ada\"}, \"ownerManagedAccess\": true, \"scopes\": [{\"name\": \"read\"}]}" > /dev/null
policies="/clients/$ward/authz/resource-server/policy"
doctor=$(call GET /roles/doctor | jq -r .id) staff=$(id_of '/groups?search=staff&exact=true' name staff) portal=$(id_of '/clients?clientId=portal' clientId portal)
call POST "$policies/role" "{\"name\": \"doctors\", \"roles\": [{\"id\": \"$doctor\", \"required\": true}], \"fetchRoles\": true}" > /dev/null
call POST "$policies/user" "{\"name\": \"ada only\", \"users\": [\"$ada\"], \"logic\": \"NEGATIVE\"}" > /dev/null
call POST "$policies/group" "{\"name\": \"staff\", \"groupsClaim\": \"groups\", \"groups\": [{\"id\": \"$staff\", \"extendChildren\": true}]}" > /dev/null
call POST "$policies/client" "{\"name\": \"portal\", \"clients\": [\"$portal\"]}" > /dev/null
call POST "$policies/client-scope" "{\"name\": \"records\", \"clientScopes\": [{\"id\": \"$records\", \"required\": true}]}" > /dev/null
call POST "$policies/time" '{"name": "office hours", "hour": "8", "hourEnd": "17"}' > /dev/null
call POST "$policies/regex" '{"name": "title", "targetClaim": "title", "pattern": "^Dr"}' > /dev/null
call POST "$policies/aggregate" '{"name": "all of them", "decisionStrategy": "CONSENSUS", "policies": ["doctors", "ada only"]}' > /dev/null
call POST "$policies/scope" '{"name": "reading", "resources": ["chart"], "scopes": ["read"], "policies": ["all of them"]}' > /dev/null
call POST "$policies/resource" '{"name": "charts", "resourceType": "urn:chart", "policies": ["doctors"], "decisionStrategy": "AFFIRMATIVE"}' > /dev/null
call POST "/clients/$ward/authz/resource-server/permission/ticket" '{}' > /dev/null 2>&1 || true

call POST /organizations '{"name": "North", "alias": "north", "description": "The north", "redirectUrl": "https://north.test", "domains": [{"name": "north.test", "verified": true}, {"name": "n.test"}], "attributes": {"tier": ["gold", "blue"]}}'
north=$(id_of '/organizations?search=North' name North)
call POST "/organizations/$north/members" "$bob"
call POST "/organizations/$north/identity-providers" partner
branch=$(curl -fsS -o /dev/null -D - -H "Authorization: Bearer $key" -H 'Content-Type: application/json' --data-binary '{"name": "branch"}' "$url/admin/realms/$realm/organizations/$north/groups" | tr -d '\r' | sed -n 's|^[Ll]ocation: .*/||p')
call PUT "/organizations/$north/groups/$branch/members/$bob" || true
call POST /workflows '{"name": "welcome", "on": "user_created", "steps": [{"uses": "notify-user", "after": "2d", "with": {"subject": "Hello", "message": "Welcome"}}]}' > /dev/null
call POST /users '{"username": "eve", "enabled": true, "email": "eve@clinic.test"}'

if [ -n "${DIRECTORY:-}" ]; then
    call POST /components "$(jq -nc --arg url "$DIRECTORY" '{name: "people", providerId: "ldap", providerType: "org.keycloak.storage.UserStorageProvider", config: {
        enabled: ["true"], importEnabled: ["false"], editMode: ["WRITABLE"], vendor: ["other"], connectionUrl: [$url], usersDn: ["ou=people,dc=example,dc=org"], authType: ["simple"],
        bindDn: ["cn=service,dc=example,dc=org"], bindCredential: ["service-password"], usernameLDAPAttribute: ["uid"], rdnLDAPAttribute: ["uid"], uuidLDAPAttribute: ["entryUUID"],
        userObjectClasses: ["inetOrgPerson"], searchScope: ["1"], pagination: ["true"], priority: ["0"], cachePolicy: ["DEFAULT"]}}')"
    guest=$(id_of '/users?username=user1&exact=true' username user1)
    call POST "/users/$guest/federated-identity/partner" '{"userId": "p-99", "userName": "user.one"}'
fi

# A lock after failed logins, a user who was signed out, and events.
for _ in 1 2 3 4; do grant "$realm" -d client_id=ward -d client_secret=ward-secret -d grant_type=password -d username=cid -d password=wrong > /dev/null 2>&1 || true; done
# A session, one that is offline, and a token that was taken back.
grant "$realm" -d client_id=ward -d client_secret=ward-secret -d grant_type=password -d username=ada --data-urlencode password=Ada-password-1 -d scope=openid > /dev/null
offline=$(grant "$realm" -d client_id=ward -d client_secret=ward-secret -d grant_type=password -d username=ada --data-urlencode password=Ada-password-1 -d 'scope=openid offline_access')
back=$(grant "$realm" -d client_id=ward -d client_secret=ward-secret -d grant_type=password -d username=ada --data-urlencode password=Ada-password-1 | jq -r .access_token)
curl -fsS -d client_id=ward -d client_secret=ward-secret --data-urlencode "token=$back" "$url/realms/$realm/protocol/openid-connect/revoke"
test "$(jq -r .refresh_token <<< "$offline")" != null
echo "fill-keycloak: the realm $realm has locked $cid and one offline session of $ada"
