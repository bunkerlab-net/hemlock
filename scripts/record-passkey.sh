#!/usr/bin/env bash
# Records security keys and passkeys that a browser registered in Keycloak 26.8.4, for the tests of `antigen`.
# Run it again when the reference version changes, and read the difference. Needs Docker, curl and jq, and
# Chromium with a virtual authenticator in its developer tools.
#
# It writes packages/antigen/testdata/passkeys.json, and reads passkeys_made.json there, which has keys that a
# browser registered with `mirror.passkey`. The keys and passwords in both files protect nothing.
#
# A browser has to do its part while the script waits. The script prints the address, and every password is the
# username:
#
#   ann   registers a security key, and logs in with password and key
#   bea   registers a passkey, and logs in with it
#   cid   logs in with the passkey and with the security key of passkeys_made.json. Give their private keys to the
#         virtual authenticator with WebAuthn.addCredential
#
# Then write .tmp/passkey-answers.json: an object with a list `steps`, each with `do` (`register` or `login`), `who`,
# `kind` (`webauthn` or `webauthn-passwordless`), the `challenge` of the page, the `form` that the browser posted, and
# `worked`, which says whether Keycloak took it. The script adds what Keycloak stored.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
data=$PWD/packages/antigen/testdata
answers=$PWD/.tmp/passkey-answers.json
name="hemlock-record-passkey-$$"
work=$(mktemp -d)
mkdir -p .tmp
rm -f "$answers"

cleanup() {
    docker rm --force "$name" "$name-export" > /dev/null 2>&1 || true
    docker volume rm "$name" > /dev/null 2>&1 || true
    rm -r "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The container's own time limit removes the server if this script is killed.
docker run --detach --name "$name" --memory 1g --publish 127.0.0.1::8080 --volume "$name:/opt/keycloak/data" \
    --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
    --entrypoint timeout "$image" 1500 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false > /dev/null
# Browsers allow keys without TLS on this name only.
url="http://localhost:$(docker port "$name" 8080 | cut -d: -f2)"
tries=0
until curl --fail --silent --max-time 2 --output /dev/null "$url/realms/master"; do
    tries=$((tries + 1))
    [ "$tries" -le 180 ] || { docker logs --tail 30 "$name" >&2; exit 1; }
    sleep 1
done

token=$(curl --fail --silent --show-error "$url/realms/master/protocol/openid-connect/token" \
    --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)

# admin METHOD PATH [JSON]
admin() {
    printf '%s' "${3:-}" > "$work/request"
    curl --fail-with-body --silent --show-error --request "$1" "$url/admin/realms$2" \
        --header "Authorization: Bearer $token" ${3:+--header "Content-Type: application/json" --data-binary "@$work/request"}
}

# The settings that are not the usual ones.
settings='{"webAuthnPolicyPasswordlessPasskeysEnabled": true}'
admin POST "" "$(jq --argjson settings "$settings" '
    def person($name): {username: $name, enabled: true, email: "\($name)@example.org", firstName: $name, lastName: $name,
        credentials: [{type: "password", value: $name}]};
    $settings + {
        realm: "garden", enabled: true,
        clients: [{clientId: "app", publicClient: true, redirectUris: ["*"], standardFlowEnabled: true}],
        users: [
            (person("ann") + {requiredActions: ["webauthn-register"]}),
            (person("bea") + {requiredActions: ["webauthn-register-passwordless"]}),
            (person("cid") | .id = $made.user | .credentials += $made.credentials)
        ]
    }' --null-input --argjson made "$(jq . "$data/passkeys_made.json")")"

# The usual browser flow has security keys, but switched off.
step=$(admin GET /garden/authentication/flows/browser/executions | jq '.[] | select(.providerId == "webauthn-authenticator") | .requirement = "ALTERNATIVE"')
admin PUT /garden/authentication/flows/browser/executions "$step"

echo "$url/realms/garden/protocol/openid-connect/auth?client_id=app&response_type=code&scope=openid&redirect_uri=$url/realms/garden/.well-known/openid-configuration"
echo "Waiting for $answers"
for ((i = 0; i < 1200; i++)); do
    if [ -s "$answers" ]; then break; fi
    sleep 1
done
[ -s "$answers" ] || { echo "No answers came" >&2; exit 1; }

# The server has to stop first, because it locks its database.
docker stop "$name" > /dev/null
docker run --name "$name-export" --memory 1g --volume "$name:/opt/keycloak/data" --entrypoint timeout "$image" \
    300 /opt/keycloak/bin/kc.sh export --db=dev-file --realm garden --dir /opt/keycloak/data/export --users realm_file > "$work/export.log" 2>&1 ||
    { tail -n 30 "$work/export.log" >&2; exit 1; }
docker cp "$name-export:/opt/keycloak/data/export/garden-realm.json" "$work/export.json" > /dev/null

jq --slurpfile answers "$answers" --arg url "$url" --argjson settings "$settings" '{
    url: $url,
    settings: $settings,
    users: [.users[] | {id, username, credentials: [.credentials[] | select(.type | startswith("webauthn"))]}],
    steps: $answers[0].steps
}' "$work/export.json" > "$data/passkeys.json"
rm "$answers"
echo "passkeys.json: $(jq '.steps | length' "$data/passkeys.json") steps"
