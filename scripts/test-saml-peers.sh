#!/usr/bin/env bash
# A real Keycloak and Hemlock as SAML identity providers of each other. Both take the same steps as the side that a user logs
# in at, and what they do has to be the same: pages, users, roles, events, logouts and refusals.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh
if [ "${1:-}" != --built ]; then
    mkdir -p target
    scripts/heavy.sh blood build hemlock.main -o target/hemlock
    exec timeout 420 bash scripts/test-saml-peers.sh --built
fi
image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
work=$(mktemp -d "${TMPDIR:-/tmp}/hemlock-saml-peers.XXXXXXXX")
container='' server=''
# shellcheck disable=SC2329 # Called from the EXIT trap.
cleanup() {
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    if [ -n "$container" ]; then docker rm -f "$container" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
theirs=http://localhost:$(free_port)
export HEMLOCK_DB_URL="sqlite:$work/hemlock.db" HEMLOCK_HOSTNAME_STRICT=false HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=0
export HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=admin
timeout 400 target/hemlock start 2>"$work/log" &
server=$!
container=$(docker run -d --rm --memory 1200m --network host -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin --entrypoint timeout "$image" \
    400 /opt/keycloak/bin/kc.sh start-dev "--http-port=${theirs##*:}" "--http-management-port=$(free_port)")
for _ in $(seq 100); do
    port=$(sed -n 's/.*"server.port":\([0-9]*\).*/\1/p' "$work/log")
    ours=http://localhost:$port
    if [ -n "$port" ] && curl -m 2 -fs -o /dev/null "$ours/realms/master"; then break; fi
    sleep 0.1
done
for _ in $(seq 120); do if curl -m 2 -fs -o /dev/null "$theirs/realms/master"; then break; fi; sleep 1; done
curl -m 2 -fsS -o /dev/null "$theirs/realms/master"

# api BASE PATH [CURL OPTIONS]. Tokens of administrators are short, so each call has its own.
api() {
    local base=$1 path=$2 access
    shift 2
    access=$(curl -m 10 -fsS "$base/realms/master/protocol/openid-connect/token" -d 'client_id=admin-cli&grant_type=password&username=admin&password=admin' | jq -er .access_token)
    curl -fsS -m 20 -H "Authorization: Bearer $access" -H 'Content-Type: application/json' "$base/admin/realms$path" "$@"
}

ways='line post art back sealed'
# provider ALIAS HOME ABBEY. The settings of one identity provider.
provider() {
    jq -n --arg alias "$1" --arg abbey "$3" --arg name "harbour-$1" '{alias:$alias,providerId:"saml",enabled:true,trustEmail:true,storeToken:false,config:({
        entityId:$name,idpEntityId:$abbey,singleSignOnServiceUrl:"\($abbey)/protocol/saml",singleLogoutServiceUrl:"\($abbey)/protocol/saml",artifactResolutionServiceUrl:"\($abbey)/protocol/saml/resolve",
        nameIDPolicyFormat:"urn:oasis:names:tc:SAML:2.0:nameid-format:persistent",validateSignature:"true",useMetadataDescriptorUrl:"true",metadataDescriptorUrl:"\($abbey)/protocol/saml/descriptor",
        wantAuthnRequestsSigned:"true",syncMode:"FORCE"} + {post:{postBindingAuthnRequest:"true",postBindingResponse:"true"},art:{artifactBindingResponse:"true"},back:{backchannelSupported:"true"},line:{},
        sealed:{postBindingResponse:"true",wantAssertionsEncrypted:"true"}}[$alias])}'
}
# client ALIAS HARBOUR CERTIFICATE SEAL. The same side as the provider knows it, with its certificates to sign and to encrypt.
client() {
    jq -n --arg name "harbour-$1" --arg here "$2/broker/$1/endpoint" --arg cert "$3" --arg seal "$4" '{clientId:$name,protocol:"saml",enabled:true,frontchannelLogout:true,redirectUris:[$here],attributes:({
        "saml.server.signature":"true","saml.client.signature":"true","saml.signing.certificate":$cert,"saml.authnstatement":"true","saml_name_id_format":"persistent",
        "saml_single_logout_service_url_post":$here,"saml_single_logout_service_url_redirect":$here} + (if $name == "harbour-sealed" then {"saml.encrypt":"true","saml.encryption.certificate":$seal} else {} end)),protocolMappers:[
        {name:"person",protocol:"saml",protocolMapper:"saml-hardcode-attribute-mapper",config:{"attribute.name":"person","attribute.value":"<a><b>red</b></a>"}},
        {name:"team",protocol:"saml",protocolMapper:"saml-hardcode-attribute-mapper",config:{"attribute.name":"team","attribute.value":"smiths"}}]}'
}
mappers() {
    jq -nc --arg alias "$1" '[
        ["address","hardcoded-attribute-idp-mapper",{attribute:"email","attribute.value":"\($alias)@example.org"}],["first","hardcoded-attribute-idp-mapper",{attribute:"firstName","attribute.value":"Ann"}],
        ["last","hardcoded-attribute-idp-mapper",{attribute:"lastName","attribute.value":"Abbot"}],["name","saml-username-idp-mapper",{template:"${ALIAS}-${ATTRIBUTE.team | uppercase}",target:"LOCAL"}],
        ["colour","saml-xpath-attribute-idp-mapper",{"attribute.name":"person","attribute.xpath":"//b","user.attribute":"colour"}],["team","saml-user-attribute-idp-mapper",{"attribute.name":"team","user.attribute":"team"}],
        ["smith","saml-role-idp-mapper",{"attribute.name":"team","attribute.value":"smiths",role:"smith"}],["baker","saml-role-idp-mapper",{"attribute.name":"team","attribute.value":"bakers",role:"baker"}],
        ["guild","saml-advanced-role-idp-mapper",{attributes:"[{\"key\":\"team\",\"value\":\"smi.*\"}]","are.attribute.values.regex":"true",role:"guild"}]
    ][] | {name:.[0],identityProviderAlias:$alias,identityProviderMapper:.[1],config:(.[2] + {syncMode:"INHERIT"})}'
}

# prepare HARBOUR ABBEY. The bases of the two servers.
prepare() {
    local harbour=$1/realms/harbour abbey=$2/realms/abbey alias cert seal
    jq -n '{realm:"harbour",enabled:true,sslRequired:"none",eventsEnabled:true,enabledEventTypes:["LOGIN","LOGIN_ERROR","REGISTER","LOGOUT","LOGOUT_ERROR","IDENTITY_PROVIDER_LOGIN","IDENTITY_PROVIDER_LOGIN_ERROR","IDENTITY_PROVIDER_RESPONSE_ERROR","IDENTITY_PROVIDER_FIRST_LOGIN","FEDERATED_IDENTITY_LINK"],
        roles:{realm:[{name:"smith"},{name:"baker"},{name:"guild"}]},clients:[{clientId:"app",publicClient:true,redirectUris:["http://app.example/*"],attributes:{"post.logout.redirect.uris":"http://app.example/*"}}]}' | api "$1" '' -d @-
    jq -n '{realm:"abbey",enabled:true,sslRequired:"none",clients:[{clientId:"app",publicClient:true,redirectUris:["http://app.example/*"],attributes:{"post.logout.redirect.uris":"http://app.example/*"}}],
        users:[{username:"ann",enabled:true,email:"ann@example.org",emailVerified:true,firstName:"A",lastName:"B",credentials:[{type:"password",value:"pw"}]}]}' | api "$2" '' -d @-
    api "$1" /harbour/users/profile | jq '.unmanagedAttributePolicy = "ENABLED"' | api "$1" /harbour/users/profile -X PUT -d @- >/dev/null
    cert=$(api "$1" /harbour/keys | jq -r '[.keys[] | select(.algorithm == "RS256" and .status == "ACTIVE")][0].certificate')
    seal=$(api "$1" /harbour/keys | jq -r '[.keys[] | select(.algorithm == "RSA-OAEP" and .status == "ACTIVE")][0].certificate')
    for alias in $ways; do
        provider "$alias" "$harbour" "$abbey" | api "$1" /harbour/identity-provider/instances -d @-
        while read -r mapper; do api "$1" "/harbour/identity-provider/instances/$alias/mappers" -d "$mapper"; done < <(mappers "$alias")
        client "$alias" "$harbour" "$cert" "$seal" | api "$2" /abbey/clients -d @-
    done
}

jar=''
ask() { curl -sS --max-time 20 -b "$jar" -c "$jar" -o "$work/page" -D "$work/headers" -w '%{http_code}' "$@" >"$work/status"; }
# value NAME. The value of a field in the page.
value() { tr '\n' ' ' <"$work/page" | sed 's/<input/\n<input/gI' | sed -n "s/.*name=\"$1\".*/&/Ip" | sed -n 's/.*value="\([^"]*\)".*/\1/Ip' | sed 's/&amp;/\&/g; s/&#x2B;\|&#43;/+/g; s/&#x3D;\|&#61;/=/g; s/&#x2F;\|&#47;/\//g' | sed -n 1p; }
action() { tr '\n' ' ' <"$work/page" | sed 's/<form/\n<form/gI' | sed -n 's/.*<form[^>]* action="\([^"]*\)".*/\1/Ip' | sed 's/&amp;/\&/g' | sed -n 1p; }
# travel URL [CURL OPTIONS]. Follows redirects and forms with messages, until somebody has to type or the application comes.
# Without `halt`, a message for the harbour goes on too.
to='' halt=''
travel() {
    local url=$1 fields field
    shift
    ask "$url" "$@"
    for _ in $(seq 20); do
        to=$(sed -n 's/^location: \(.*\)\r$/\1/Ip' "$work/headers" | tail -1)
        case $to in
            http://app.example/*) return ;;
            http*) if [ -n "$halt" ] && [[ $to == *SAMLResponse=* ]]; then return; fi; ask "$to"; continue ;;
        esac
        if [ -n "$(value SAMLRequest)$(value SAMLResponse)$(value SAMLart)" ]; then
            if [ -n "$halt" ] && [ -n "$(value SAMLResponse)" ]; then return; fi
            fields=()
            for field in SAMLRequest SAMLResponse SAMLart RelayState; do if [ -n "$(value "$field")" ]; then fields+=(--data-urlencode "$field=$(value "$field")"); fi; done
            ask "$(action)" "${fields[@]}"
            continue
        fi
        return
    done
}
begin() { printf '%s' "$1/realms/$2/protocol/openid-connect/auth?client_id=app&response_type=code&scope=openid&redirect_uri=http://app.example/in&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=S256"; }
is_known() { ask "$(begin "$1" "$2")&prompt=none"; if grep -qi '^location: .*[?&]code=' "$work/headers"; then printf yes; else printf no; fi; }
# ends_soon BASE REALM. Whether the session is left within five seconds. Hemlock tells providers in the background.
ends_soon() {
    for _ in $(seq 10); do if [ "$(is_known "$1" "$2")" = no ]; then printf no; return; fi; sleep 0.5; done
    printf yes
}
# enter HARBOUR ALIAS. A login at the harbour, with the password at the abbey.
enter() {
    travel "$(begin "$1" harbour)&kc_idp_hint=$2"
    if [ -n "$(value password)" ] || grep -q 'name="password"' "$work/page"; then travel "$(action)" --data-urlencode 'username=ann' --data-urlencode 'password=pw'; fi
}
leave() {
    travel "$1/realms/$2/protocol/openid-connect/logout?client_id=app&post_logout_redirect_uri=http://app.example/bye"
    if [ -n "$(value session_code)" ]; then travel "$(action | sed "s|^/|$1/|")" --data-urlencode "session_code=$(value session_code)" -d confirmLogout=Logout; fi
}
place() { case $to in http://app.example/in*code=*) printf 'in' ;; http://app.example/*) printf '%s' "${to%%\?*}" ;; *) printf 'status %s' "$(cat "$work/status")" ;; esac; }
# events BASE. What the harbour wrote down since the last time. Hemlock writes an event for every logout, also for one that a
# SAML provider begins, and Keycloak none for those.
events() {
    api "$1" '/harbour/events?max=200&direction=asc' | jq -r '.[] | select(.type != "LOGOUT") | [.type, (.error // "-"), (.details.identity_provider // "-"), (.details.reason // "-")] | @tsv' | sort | uniq -c | sed 's/^ */  /'
    api "$1" /harbour/events -X DELETE
}

# play HARBOUR ABBEY. All steps, with one line for each result.
play() {
    local alias answer relay
    prepare "$1" "$2"
    for alias in $ways; do
        jar=$work/jar-$alias-${1##*:}
        enter "$1" "$alias"
        printf '%s: the first login ends at %s\n' "$alias" "$(place)"
        printf '%s: known here %s, there %s\n' "$alias" "$(is_known "$1" harbour)" "$(is_known "$2" abbey)"
        leave "$1" harbour
        printf '%s: the logout ends at %s, known here %s, there %s\n' "$alias" "$(place)" "$(is_known "$1" harbour)" "$(ends_soon "$2" abbey)"
        enter "$1" "$alias"
        printf '%s: the second login ends at %s\n' "$alias" "$(place)"
        leave "$2" abbey
        printf '%s: after the logout there, known here %s, there %s\n' "$alias" "$(is_known "$1" harbour)" "$(is_known "$2" abbey)"
        events "$1"
    done
    api "$1" '/harbour/users?briefRepresentation=false' | jq -c 'sort_by(.username)[] | {username,email,emailVerified,firstName,lastName,attributes}'
    for id in $(api "$1" /harbour/users | jq -r 'sort_by(.username)[].id'); do
        api "$1" "/harbour/users/$id/role-mappings/realm" | jq -c '[.[].name | select(startswith("default-roles") | not)] | sort'
        api "$1" "/harbour/users/$id/federated-identity" | jq -c '[.[] | {identityProvider, sameName: (.userId == .userName)}]'
    done
    # Answers of the abbey that somebody has changed, or that belong elsewhere. A relay state of nobody is left out: Hemlock
    # answers with status 400, and Keycloak with 500.
    for what in 'nothing changed' 'another name' 'no signature' 'no relay state' 'an old answer'; do
        jar=$work/jar-bad-${1##*:}-${what// /-}
        halt=yes
        enter "$1" post
        halt=''
        answer=$(value SAMLResponse) relay=$(value RelayState)
        case $what in
            'another name') answer=$(base64 -d <<<"$answer" | sed 's/smiths/bakers/g' | base64 -w0) ;;
            'no signature') answer=$(base64 -d <<<"$answer" | sed 's|<dsig:Signature.*</dsig:Signature>||' | base64 -w0) ;;
            'no relay state') relay='' ;;
            'an old answer') answer=$(cat "$work/old") ;;
        esac
        if [ "$what" = 'nothing changed' ]; then printf '%s' "$answer" >"$work/old"; fi
        travel "$1/realms/harbour/broker/post/endpoint" --data-urlencode "SAMLResponse=$answer" ${relay:+--data-urlencode "RelayState=$relay"}
        printf '%s: %s, known %s\n' "$what" "$(place)" "$(is_known "$1" harbour)"
        events "$1"
    done
}

play "$ours" "$theirs" >"$work/hemlock"
play "$theirs" "$ours" >"$work/keycloak"
if ! diff -U 2 --label Keycloak --label Hemlock "$work/keycloak" "$work/hemlock"; then
    printf 'As a service provider, Hemlock does something else than Keycloak.\n' >&2
    exit 1
fi
if [ "$(grep -c 'login ends at in' "$work/hemlock")" != 10 ]; then
    cat "$work/hemlock" >&2
    exit 1
fi
printf 'Keycloak and Hemlock do the same with each other as SAML identity providers, in %s lines.\n' "$(wc -l <"$work/hemlock")"
