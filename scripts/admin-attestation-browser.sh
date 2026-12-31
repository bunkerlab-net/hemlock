#!/usr/bin/env bash
# Exercise the feature switches and save a per-client trust selection through the console.
set -euo pipefail
cd "$(dirname "$0")/.."
declare run url password page reply
# shellcheck source=/dev/null
. scripts/console-browser.sh
# shellcheck source=/dev/null
. scripts/admin-browser-controls.sh
PASSWORD="$password" jq -n '
    {realm:"campus",enabled:true,sslRequired:"none",
     clients:[{clientId:"phone",protocol:"openid-connect",enabled:true,publicClient:false}],
     identityProviders:[{alias:"college",providerId:"default-trust",enabled:true}],
     users:[{username:"wilson",enabled:true,email:"wilson@example.org",emailVerified:true,firstName:"Wilson",lastName:"Gardner",
       clientRoles:{"realm-management":["realm-admin"]},credentials:[{type:"password",value:env.PASSWORD,temporary:false}]}]}' >"$run/import/campus-realm.json"
if [[ ${1:-} == --off ]]; then launch campus; else HEMLOCK_FEATURES=client-auth-abca,oid4vc-vp launch campus; fi
page=${url%/realms}/admin/campus/console/
attach
tall
sign_in "${page}#/campus/clients" wilson
await_text '^button.*phone'
press phone
await_text '^heading.*phone'
press Credentials
await_text '^button.*Client Authenticator'
press 'Client Authenticator *: Client Id and Secret'
await_text '^button.*Signed JWT'
if [[ ${1:-} == --off ]]; then
    if grep -q 'Attestation-Based' "$run/tree"; then exit 1; fi
    open identity-providers '^button.*Add provider'
    press 'Add provider'
    await_text 'OpenID Connect'
    if grep -q 'OpenID4VP' "$run/tree"; then exit 1; fi
    open identity-providers/oid4vp/add 'Access denied'
    for path in request-object/other status complete-auth; do
        [[ $(curl -sS -o /dev/null -w '%{http_code}' "$url/campus/broker/college/endpoint/$path") == 404 ]]
    done
    [[ $(curl -sS -o /dev/null -w '%{http_code}' "$url/campus/broker/college/endpoint" -d state=other -d vp_token=x) == 404 ]]
    printf 'No wallet endpoints, wallet provider or attestation choice.\n'
    exit 0
fi
press 'Attestation-Based'
await_text '^switch.*college'
press college
scroll_by 8000
press Save
await_text '^StaticText.*(Changes saved|updated|created|successfully)'
open clients '^button.*phone'
press phone
await_text '^heading.*phone'
press Credentials
await_text '^switch.*college'
jq -e 'any(.result.nodes[]; .role.value == "switch" and .name.value == "college" and any(.properties[]; .name == "checked" and .value.value == "true"))' <<<"$reply" >/dev/null
grep -q '^button.*Client Authenticator.*Attestation-Based' "$run/tree"
shot attested-client
printf 'Attestation-Based and college survived a fresh console load.\n'
