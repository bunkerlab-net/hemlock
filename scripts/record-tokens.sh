#!/usr/bin/env bash
# Records which tokens Keycloak 26.8.4 makes, for the tests of `vein`. Run it again when the
# reference version changes, and read the difference. Needs Docker, curl, jq 1.7 and OpenSSL.
#
# It writes these files to packages/vein/testdata:
#
#   garden.json      The realm: clients, scopes, mappers, roles, groups, users and organizations
#   tokens.json      Requests to that realm, one step on each line, and what came back
#   logins.json      The same for logins in a browser and what follows them
#   redirects.json   Which redirect URIs a client with given `redirectUris` may use
#
# Tokens are stored as their header and claims. The tests load the two realm keys from garden.json.
# They were made for this and protect nothing.
#
#   scripts/record-tokens.sh              Records everything
#   scripts/record-tokens.sh accept FILE  Asks Keycloak about the token in FILE, which `vein` signed
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=packages/vein/testdata
name="hemlock-record-tokens-$$"
work=$(mktemp -d)
host=http://vein.example

cleanup() {
    docker rm --force --volumes "$name" > /dev/null 2>&1 || true
    rm "${work:?}"/*
    rmdir "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The container's own time limit removes it if this script is killed.
docker run --detach --rm --name "$name" --memory 1g --publish 127.0.0.1::8080 \
    --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
    --entrypoint timeout "$image" 1500 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname="$host" --hostname-backchannel-dynamic=false > /dev/null
address=$(docker port "$name" 8080)
port=${address##*:}
browse() { curl --silent --show-error --globoff --connect-to "::127.0.0.1:$port" "$@"; }
tries=0
until browse --fail --max-time 2 --output /dev/null "$host/realms/master" 2> /dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -gt 180 ]; then
        docker logs --tail 30 "$name" >&2
        exit 1
    fi
    sleep 1
done

admin_expires=0
# admin METHOD PATH [JSON]. It has to succeed.
admin() {
    if [ "$(date +%s)" -gt "$admin_expires" ]; then
        token=$(browse --fail "$host/realms/master/protocol/openid-connect/token" \
            --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
        admin_expires=$(($(date +%s) + 40))
    fi
    printf '%s' "${3:-}" > "$work/request.json"
    status=$(browse --request "$1" "$host/admin/realms$2" --output "$work/admin" --write-out '%{http_code}' \
        --header "Authorization: Bearer $token" ${3:+--header "Content-Type: application/json" --data-binary "@$work/request.json"})
    case $status in 2*) ;; *) echo "$1 $2 gave $status: $(< "$work/admin")" >&2; docker logs --tail 30 "$name" >&2; exit 1 ;; esac
}

realm=$host/realms/garden
shed=/garden

plant() {
    admin POST "" "$(jq ".realm + {clients, groups, users, roles: {realm: .roles, client: .clientRoles}}" "$1")"
    # Its page would interrupt every login.
    admin PUT "$shed/authentication/required-actions/VERIFY_PROFILE" '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
    local body
    while read -r body; do admin POST "$shed/components" "$body"; done < <(jq --compact-output '.keys[]' "$1")
    while read -r body; do admin POST "$shed/client-scopes" "$body"; done < <(jq --compact-output '.scopes[] | del(.roles)' "$1")
    while read -r body; do admin PUT "$shed/clients/$body"; done < <(jq --raw-output ".givenScopes[] | \"\\(.client)/\\(if .default then \"default\" else \"optional\" end)-client-scopes/\\(.scope)\"" "$1")
    # What a client or a scope may give.
    while read -r body; do
        admin GET "$(jq --raw-output --arg shed "$shed" '$shed + (if .client then "/clients/\(.client)/roles" else "/roles" end)' <<< "$body")"
        admin POST "$(jq --raw-output --arg shed "$shed" '"\($shed)/\(.kind)/\(.id)/scope-mappings/" + (if .client then "clients/\(.client)" else "realm" end)' <<< "$body")" \
            "$(jq --argjson want "$body" '[.[] | select(.name as $name | $want.names | index($name))]' "$work/admin")"
    done < <(jq --compact-output '((.scopes[] | {kind: "client-scopes", id, roles}), (.scopeMappings[] | {kind: "clients", id, roles})) | select(.roles) | . as $own
        | (select(.roles.realm) | {kind, id, names: .roles.realm}), (.roles.client // {} | to_entries[] | {kind: $own.kind, id: $own.id, client: .key, names: .value})' "$1")
    while read -r body; do
        admin POST "$shed/organizations" "$(jq 'del(.members, .groups)' <<< "$body")"
        local id member group
        admin GET "$shed/organizations?search=$(jq --raw-output .alias <<< "$body")"
        id=$(jq --raw-output '.[0].id' "$work/admin")
        for member in $(jq --raw-output '.members[]' <<< "$body"); do admin POST "$shed/organizations/$id/members" "$member"; done
        while read -r group; do
            admin POST "$shed/organizations/$id/groups" "$(jq '{name}' <<< "$group")"
            admin GET "$shed/organizations/$id/groups?search=$(jq --raw-output .name <<< "$group")"
            local own
            own=$(jq --raw-output '.[0].id' "$work/admin")
            for member in $(jq --raw-output '.members[]' <<< "$group"); do admin PUT "$shed/organizations/$id/groups/$own/members/$member"; done
        done < <(jq --compact-output '.groups[]?' <<< "$body")
    done < <(jq --compact-output '.organizations[]' "$1")
}

if [ "${1:-}" = accept ]; then
    plant "$out/garden.json"
    browse "$realm/protocol/openid-connect/token/introspect" --data client_id=inspector --data client_secret=s --data-urlencode "token@$2" | jq --exit-status .active > /dev/null
    browse --fail "$realm/protocol/openid-connect/userinfo" --header "Authorization: Bearer $(< "$2")" | jq --exit-status .sub
    echo "Keycloak accepts the token"
    exit
fi

# A key without its PEM lines, and the same key as the public half in a JWK.
bare() { grep -v -- ----- | tr -d '\n'; }
openssl genrsa -out "$work/realm" 2048 2> /dev/null
openssl req -x509 -new -key "$work/realm" -subj /CN=garden -days 36500 -out "$work/certificate" 2> /dev/null
openssl genrsa -out "$work/client" 2048 2> /dev/null
modulus=$(openssl rsa -in "$work/client" -noout -modulus 2> /dev/null | sed 's/^Modulus=//' | basenc --base16 --decode | base64 --wrap 0 | tr '+/' '-_' | tr -d '=')

jq --null-input --raw-output \
    --arg private "$(openssl pkcs8 -topk8 -nocrypt -in "$work/realm" | bare)" --arg certificate "$(bare < "$work/certificate")" \
    --arg secret "$(openssl rand -base64 64 | tr -d '\n=' | tr '+/' '-_')" \
    --arg own "$(openssl pkcs8 -topk8 -nocrypt -in "$work/client" | bare)" --arg modulus "$modulus" '
def targets($on): {
    "access.token.claim": ($on | contains("a")), "id.token.claim": ($on | contains("i")),
    "userinfo.token.claim": ($on | contains("u")), "introspection.token.claim": ($on | contains("n"))
} | map_values(tostring);
def mapper($name; $kind; $config): {name: $name, protocol: "openid-connect", protocolMapper: $kind, config: $config};
def mapped($name; $kind; $config): mapper($name; $kind; targets("aiun") + $config);
def claim($name; $type): {"claim.name": $name, "jsonType.label": $type};
def attribute($claim; $attribute; $type; $more): mapped("attribute " + $claim; "oidc-usermodel-attribute-mapper"; claim($claim; $type) + {"user.attribute": $attribute} + $more);
def property($name; $type): mapped("property " + $name; "oidc-usermodel-property-mapper"; claim("property." + $name; $type) + {"user.attribute": $name});
def fixed($claim; $type; $value): mapped("fixed " + $claim; "oidc-hardcoded-claim-mapper"; claim($claim; $type) + {"claim.value": $value});
def many: {multivalued: "true"};
def usual: ["web-origins", "acr", "roles", "profile", "basic", "email"];
def rare: ["address", "phone", "offline_access", "organization", "microprofile-jwt"];
def client($id; $more): {
    id: $id, clientId: $id, secret: "s", protocol: "openid-connect", enabled: true, publicClient: false, fullScopeAllowed: true,
    standardFlowEnabled: true, implicitFlowEnabled: true, directAccessGrantsEnabled: true,
    redirectUris: ["http://app.example/*"], webOrigins: ["+"], defaultClientScopes: usual, optionalClientScopes: rare
} * $more;
def picks: [
    (("aiun", "a", "i", "u", "n", "") as $on | mapper("picks " + $on; "oidc-hardcoded-claim-mapper"; targets($on) + claim("on_" + $on; "String") + {"claim.value": "yes"})),
    mapper("picks light"; "oidc-hardcoded-claim-mapper"; targets("") + claim("on_light"; "String") + {"claim.value": "yes", "lightweight.claim": "true"}),
    mapper("picks answer"; "oidc-hardcoded-claim-mapper"; targets("") + claim("on_answer"; "String") + {"claim.value": "yes", "access.tokenResponse.claim": "true"}),
    mapper("picks a taken name"; "oidc-hardcoded-claim-mapper"; targets("") + claim("token_type"; "String") + {"claim.value": "yes", "access.tokenResponse.claim": "true"}),
    mapper("says nothing"; "oidc-hardcoded-claim-mapper"; claim("unsaid"; "String") + {"claim.value": "yes"}),
    mapper("says nothing about userinfo"; "oidc-hardcoded-claim-mapper"; claim("half_said"; "String") + {"claim.value": "yes", "id.token.claim": "true", "access.token.claim": "true"})
];
{
    realm: {realm: "garden", enabled: true, organizationsEnabled: true, attributes: {}},
    keys: [
        {name: "realm key", providerId: "rsa", providerType: "org.keycloak.keys.KeyProvider", config: {priority: ["500"], algorithm: ["RS256"], privateKey: [$private], certificate: [$certificate]}},
        {name: "refresh key", providerId: "hmac-generated", providerType: "org.keycloak.keys.KeyProvider", config: {priority: ["500"], algorithm: ["HS512"], kid: ["refresh"], secret: [$secret], secretSize: ["64"]}}
    ],
    clientKey: $own,
    roles: [
        {name: "waterer"}, {name: "boss"}, {name: "secret"}, {name: "plumber"},
        {name: "gardener", composite: true, composites: {realm: ["waterer"], client: {shed: ["open"]}}}
    ],
    clientRoles: {
        shed: [{name: "open"}, {name: "close", composite: true, composites: {client: {shed: ["open"]}}}],
        "cellar.x": [{name: "wine"}], ruin: [{name: "ghost"}], proxy: [{name: "act"}]
    },
    groups: [
        {id: "g-staff", name: "staff", path: "/staff", realmRoles: ["waterer"], attributes: {color: ["green", "moss"], floor: ["1"]}, subGroups: [
            {id: "g-night", name: "night", path: "/staff/night", clientRoles: {shed: ["close"]}, attributes: {color: ["black"]}}
        ]},
        {id: "g-guests", name: "guests", path: "/guests"},
        {id: "g-slash", name: "a/b", path: "/a/b"}
    ],
    scopes: [
        {id: "tools", name: "tools", protocol: "openid-connect", attributes: {"include.in.token.scope": "true"}, roles: {client: {shed: ["open"]}},
            protocolMappers: [fixed("tools"; "boolean"; "true")]},
        {id: "forbidden", name: "forbidden", protocol: "openid-connect", roles: {realm: ["secret"]}, protocolMappers: [fixed("forbidden"; "boolean"; "true")]},
        {id: "quiet", name: "quiet", protocol: "openid-connect", attributes: {"include.in.token.scope": "false"}, protocolMappers: [fixed("quiet"; "boolean"; "true")]},
        {id: "company", name: "company", protocol: "openid-connect", protocolMappers: [
            mapped("company"; "oidc-organization-membership-mapper"; claim("company"; "JSON") + many + {addOrganizationAttributes: "true", addOrganizationId: "true", addOrganizationDomain: "true"}),
            mapped("company groups"; "oidc-organization-group-membership-mapper"; {addGroupRoleMappings: "true"})
        ]}
    ],
    clients: [
        client("shed"; {}), client("cellar"; {clientId: "cellar.x"}), client("ruin"; {enabled: false}), client("proxy"; {surrogateAuthRequired: true}),
        client("plain"; {serviceAccountsEnabled: false}),
        client("open"; {publicClient: true, secret: null}),
        client("inspector"; {attributes: {"allow.token.introspection.without.audience.check": "true", "client.introspection.response.allow.jwt.claim.enabled": "true"}}),
        client("mapped"; {protocolMappers: [
            attribute("color"; "color"; "String"; many), attribute("color_one"; "nickname"; "String"; {}), attribute("n.age"; "age"; "long"; {}), attribute("n.int"; "age"; "int"; {}),
            attribute("n.big"; "big"; "long"; {}), attribute("n.too_big"; "big"; "int"; {}), attribute("n.weird"; "weird"; "long"; {}), attribute("n.mixed"; "mixed"; "long"; many),
            attribute("tall"; "tall"; "boolean"; {}), attribute("not_tall"; "weird"; "boolean"; {}), attribute("doc"; "doc"; "JSON"; {}), attribute("bad_doc"; "weird_doc"; "JSON"; {}),
            attribute("a\\.b.c"; "nickname"; "String"; {}), attribute("back\\\\slash"; "nickname"; "String"; {}), attribute("https://claims\\.example/name"; "firstName"; "String"; {}),
            attribute("missing"; "missing"; "String"; {}), attribute("floor"; "floor"; "String"; {}), attribute("floors"; "floor"; "String"; many),
            attribute("all_colors"; "color"; "String"; many + {"aggregate.attrs": "true"}), attribute("untyped"; "age"; ""; {}),
            property("username"; "String"), property("id"; "String"), property("emailVerified"; "boolean"), property("enabled"; "boolean"), property("firstName"; "String"),
            property("lastName"; "String"), property("email"; "String"), property("nothing"; "String"), property("groupsCount"; "int"),
            mapped("address"; "oidc-address-mapper"; {"user.attribute.street": "road", "user.attribute.locality": "town", "user.attribute.country": "country"}),
            mapped("realm roles"; "oidc-usermodel-realm-role-mapper"; claim("roles.realm"; "String") + many + {"usermodel.realmRoleMapping.rolePrefix": "r:"}),
            mapped("client roles"; "oidc-usermodel-client-role-mapper"; claim("roles.clients.${client_id}.names"; "String") + many + {"usermodel.clientRoleMapping.rolePrefix": "c:"}),
            mapped("cellar roles"; "oidc-usermodel-client-role-mapper"; claim("roles.cellar"; "String") + {"usermodel.clientRoleMapping.clientId": "cellar.x"}),
            mapped("group paths"; "oidc-group-membership-mapper"; {"claim.name": "paths", "full.path": "true"}), mapped("group names"; "oidc-group-membership-mapper"; {"claim.name": "names", "full.path": "false"}),
            fixed("fixed.int"; "int"; "5"), fixed("fixed.json"; "JSON"; "{\"a\":[1,2.50,null],\"b\":{\"c\":true}}"), fixed("fixed.text"; "String"; "say \"hé\""), fixed("fixed.no"; "boolean"; "nope"),
            mapped("session"; "oidc-session-state-mapper"; {}), mapped("note"; "oidc-usersessionmodel-note-mapper"; claim("note"; "long") + {"user.session.note": "AUTH_TIME"}),
            mapped("no note"; "oidc-usersessionmodel-note-mapper"; claim("no_note"; "String") + {"user.session.note": "missing"})
        ]}),
        client("typed"; {defaultClientScopes: ["web-origins", "basic", "roles"], protocolMappers: [
            fixed("azp"; "String"; "someone"), fixed("acr"; "String"; "seven"), fixed("aud"; "String"; "books"), fixed("sub.deep"; "String"; "x"), fixed("jti"; "String"; "x"),
            fixed("typ"; "String"; "x"), fixed("iat"; "long"; "1"), fixed("exp"; "long"; "1"), fixed("iss"; "String"; "x"), fixed("scope"; "String"; "x"), fixed("nonce"; "String"; "x"),
            fixed("session_state"; "String"; "x"), fixed("name"; "String"; "Someone"), fixed("nbf"; "long"; "1"), fixed("realm_access"; "JSON"; "{\"roles\":[\"invented\"]}"),
            fixed("resource_access.shed"; "JSON"; "{\"roles\":[\"invented\"]}")
        ]}),
        client("moved"; {defaultClientScopes: ["basic"], protocolMappers: [fixed("sub"; "String"; "someone"), fixed("auth_time"; "long"; "77")]}),
        client("picky"; {protocolMappers: picks}),
        client("light"; {protocolMappers: picks, attributes: {"client.use.lightweight.access.token.enabled": "true"}}),
        client("narrow"; {fullScopeAllowed: false}),
        client("pair"; {rootUrl: "http://app.example", protocolMappers: [mapper("pairwise"; "oidc-sha256-pairwise-sub-mapper"; {pairwiseSubAlgorithmSalt: "pepper"})], attributes: {"user.info.response.signature.alg": "ES256"}}),
        client("sealed"; {attributes: {
            "id.token.signed.response.alg": "PS256", "id.token.encrypted.response.alg": "RSA-OAEP", "id.token.encrypted.response.enc": "A256GCM",
            "user.info.response.signature.alg": "RS512", "user.info.encrypted.response.alg": "RSA-OAEP-256", "authorization.encrypted.response.alg": "RSA-OAEP", "authorization.encrypted.response.enc": "A128CBC-HS256",
            "use.jwks.string": "true", "jwks.string": ({keys: [("RSA-OAEP", "RSA-OAEP-256") | {kty: "RSA", kid: ., alg: ., use: "enc", n: $modulus, e: "AQAB"}]} | tojson)
        }}),
        client("audience"; {webOrigins: ["+", "http://other.example"], redirectUris: ["http://app.example/*", "https://tls.example:8443/cb", "custom:cb"], protocolMappers: [
            mapped("known client"; "oidc-audience-mapper"; {"included.client.audience": "shed"}), mapped("text"; "oidc-audience-mapper"; {"included.custom.audience": "https://api.example"}),
            mapped("disabled client"; "oidc-audience-mapper"; {"included.client.audience": "ruin"}), mapped("unknown client"; "oidc-audience-mapper"; {"included.client.audience": "nobody", "included.custom.audience": "instead"}),
            mapped("admin"; "oidc-admin-api-audience-mapper"; {}),
            mapper("one role"; "oidc-hardcoded-role-mapper"; {role: "boss"}), mapper("client role"; "oidc-hardcoded-role-mapper"; {role: "cellar.x.wine"}), mapper("dead role"; "oidc-hardcoded-role-mapper"; {role: "ruin.ghost"}),
            mapper("rename"; "oidc-role-name-mapper"; {role: "waterer", "new.role.name": "sprinkler"}), mapper("move"; "oidc-role-name-mapper"; {role: "shed.open", "new.role.name": "cellar.x.unlock"}),
            mapper("nothing to rename"; "oidc-role-name-mapper"; {role: "plumber", "new.role.name": "nobody"})
        ]}),
        client("old"; {attributes: {
            "token.response.type.bearer.lower-case": "true", "access.token.header.type.rfc9068": "true", "access.token.lifespan": "77", "access.token.signed.response.alg": "ES256",
            "client.session.idle.timeout": "600", "client.session.max.lifespan": "900", "client.offline.session.idle.timeout": "1200", "exclude.session.state.from.auth.response": "true", "exclude.issuer.from.auth.response": "true"
        }}),
        client("frugal"; {attributes: {"use.refresh.tokens": "false", "access.token.lifespan": "-1"}}),
        client("asker"; {consentRequired: true}),
        client("claimant"; {protocolMappers: [
            mapped("claims"; "oidc-claims-param-token-mapper"; {}), mapped("claim values"; "oidc-claims-param-value-idtoken-mapper"; {}), mapped("nonce"; "oidc-nonce-backwards-compatible-mapper"; {}), mapped("amr"; "oidc-amr-mapper"; {})
        ], attributes: {"acr.loa.map": "{\"copper\":\"0\",\"silver\":\"1\",\"gold\":\"2\"}", "default.acr.values": "silver"}}),
        client("detached"; {attributes: {"id.token.as.detached.signature": "true"}}),
        client("prover"; {publicClient: true, secret: null, attributes: {"pkce.code.challenge.method": "S256"}}),
        client("org"; {}),
        client("robot"; {serviceAccountsEnabled: true}),
        client("robot-refresh"; {serviceAccountsEnabled: true, attributes: {"client_credentials.use_refresh_token": "true"}})
    ],
    givenScopes: [{client: "narrow", scope: "quiet", default: true}, {client: "narrow", scope: "forbidden", default: true}, {client: "narrow", scope: "tools", default: false}, {client: "org", scope: "company", default: false}],
    scopeMappings: [{id: "narrow", roles: {realm: ["waterer"], client: {shed: ["open"]}}}],
    users: [
        {id: "u-ann", username: "ann", enabled: true, email: "ann@example.org", emailVerified: true, firstName: "Ann", lastName: "Müller", credentials: [{type: "password", value: "pw"}],
            realmRoles: ["default-roles-garden", "gardener"], clientRoles: {"cellar.x": ["wine"], ruin: ["ghost"], proxy: ["act"]}, groups: ["/staff/night"],
            attributes: {nickname: ["annie"], middleName: ["B."], updatedAt: ["1700000000"], birthdate: ["2000-01-01"], locale: ["de"], phoneNumber: ["+49 1"], phoneNumberVerified: ["true"],
                street: ["Road 1"], locality: ["Town"], country: ["DE"], road: ["Other road 2"], town: ["Other town"], color: ["red", "blue"], age: ["42"], big: ["9999999999"], weird: ["12x"],
                mixed: ["1", "2"], tall: ["TRUE"], doc: ["{\"a\":[1,2.5,null],\"b\":{\"c\":true}}"], weird_doc: ["{"]}},
        {id: "u-bob", username: "bob", enabled: true, email: "bob@example.org", firstName: "Bob", credentials: [{type: "password", value: "pw"}],
            realmRoles: ["default-roles-garden"], groups: ["/staff", "/guests", "/a/b"], attributes: {}},
        {id: "u-cat", username: "cat", enabled: true, email: "cat@acme.example", firstName: "Cat", lastName: "Lee", credentials: [{type: "password", value: "pw"}], realmRoles: ["default-roles-garden"], attributes: {}},
        {id: "u-dan", username: "dan", enabled: true, credentials: [{type: "password", value: "pw"}], realmRoles: [], attributes: {}},
        {id: "u-eve", username: "eve", enabled: true, email: "eve@example.org", firstName: "Eve", lastName: "Adams", credentials: [{type: "password", value: "pw"}],
            realmRoles: ["default-roles-garden", "secret"], clientRoles: {shed: ["open", "close"]}, attributes: {}}
    ],
    organizations: [
        {name: "Acme", alias: "acme", enabled: true, domains: [{name: "acme.example"}, {name: "other.example"}], attributes: {city: ["Bonn", "Mainz"]}, members: ["u-cat"], groups: [{name: "sales", members: ["u-cat"]}]},
        {name: "Birch", alias: "birch", enabled: true, domains: [{name: "birch.example"}], members: ["u-cat", "u-bob"]},
        {name: "Closed", alias: "closed", enabled: false, domains: [{name: "closed.example"}], members: ["u-cat"]}
    ]
} | del(..|nulls) | "{", ([to_entries[] | (.key | tojson) + ": " + (if .value | type == "array" then "[\n" + (.value | map(tojson) | join(",\n")) + "\n]" else .value | tojson end)] | join(",\n")), "}"' > "$out/garden.json"
plant "$out/garden.json"

: > "$work/steps"
declare -A held
now() { date +%s; }

# Shows the tokens in an answer as their parts. An encrypted token stays as it is.
decode='def part: gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson;
    walk(if type == "string" and test("^eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+$") then split(".") | {header: (.[0] | part), claims: (.[1] | part)} else . end)'

# write_step DO JSON. Writes a step with `status` and the answer in $work/answer. KEEP=1 also keeps
# the text of the tokens.
write_step() {
    { jq . "$work/answer" 2> /dev/null || jq --raw-input --slurp . "$work/answer"; } > "$work/shown"
    jq --null-input --compact-output --arg action "$1" --argjson request "$2" --argjson status "$status" --argjson at "$at" --arg keep "${KEEP:-}" --slurpfile answer "$work/shown" "$decode"'
        | {do: $action} + $request + {at: $at, status: $status, answer: $answer[0]} + (if $keep == "" then {} else {raw: $answer[0]} end) | .answer |= ('"$decode"')' >> "$work/steps"
}

# A reference such as `@access:LABEL` stands for a token of an earlier step.
value() { case $1 in @*) printf '%s' "${held[${1#@}]:-gone}" ;; *) printf '%s' "$1" ;; esac; }
pairs() { local pair; for pair in "$@"; do jq --null-input --compact-output --arg pair "$pair" '$pair | [.[:index("=")], .[index("=") + 1:]]'; done | jq --slurp --compact-output .; }

# keep LABEL. Remembers the tokens of the last answer.
keep() {
    local kind
    for kind in access id refresh; do
        held[$kind:$1]=$(jq --raw-output --arg kind "${kind}_token" 'if type == "object" then .[$kind] // empty else empty end' "$work/answer" 2> /dev/null || true)
    done
}

# call DO LABEL CLIENT NAME=VALUE... for the token, introspection and revocation endpoints.
call() {
    local do=$1 label=$2 client=$3 path arguments=() pair
    shift 3
    case $do in introspect) path=token/introspect ;; *) path=$do ;; esac
    for pair in "$@"; do arguments+=(--data-urlencode "${pair%%=*}=$(value "${pair#*=}")"); done
    case $client in open | prover | -) ;; *) arguments+=(--data client_secret=s) ;; esac
    case $client in -) ;; cellar) arguments+=(--data client_id=cellar.x) ;; *) arguments+=(--data "client_id=$client") ;; esac
    at=$(now)
    status=$(browse "$realm/protocol/openid-connect/$path" --output "$work/answer" --write-out '%{http_code}' --header "Accept: ${ACCEPT:-application/json}" "${arguments[@]}")
    [ "$do" != token ] || keep "$label"
    write_step "$do" "$(jq --null-input --compact-output --arg label "$label" --arg client "$client" --arg accept "${ACCEPT:-}" --argjson form "$(pairs "$@")" '{label: $label, client: $client, form: $form} + if $accept == "" then {} else {accept: $accept} end')"
}
password() { local label=$1 client=$2 user=$3; shift 3; call token "$label" "$client" grant_type=password "username=$user" password=pw "$@"; }
refresh() { local label=$1 client=$2 from=$3; shift 3; call token "$label" "$client" grant_type=refresh_token "refresh_token=@refresh:$from" "$@"; }
exchange() { local label=$1 client=$2 from=$3; shift 3; call token "$label" "$client" grant_type=authorization_code "code=@code:$from" "$@"; }
introspect() { local by=$1 token=$2; shift 2; call introspect "" "$by" "token=@$token" "$@"; }
userinfo() {
    at=$(now)
    status=$(browse "$realm/protocol/openid-connect/userinfo" --output "$work/answer" --dump-header "$work/headers" --write-out '%{http_code}' --header "Authorization: Bearer $(value "@$1")")
    write_step userinfo "$(jq --null-input --compact-output --arg token "@$1" --arg type "$(tr -d '\r' < "$work/headers" | sed -n 's/^content-type: //Ip')" \
        --arg challenge "$(tr -d '\r' < "$work/headers" | sed -n 's/^www-authenticate: //Ip')" '{token: $token, type: $type} + if $challenge == "" then {} else {challenge: $challenge} end')"
}
# Everything about one login: UserInfo, introspection and a refresh.
look() { userinfo "access:$1"; introspect inspector "access:$1"; introspect "$2" "refresh:$1"; refresh "$1+" "$2" "$1"; }

# change KIND ID JSON, for a setting of the realm, a client or a user.
change() {
    case $1 in
        realm) admin PUT "$shed" "$3" ;;
        client) admin GET "$shed/clients/$2"; admin PUT "$shed/clients/$2" "$(jq --argjson more "$3" '. * $more' "$work/admin")" ;;
        user) admin GET "$shed/users/$2"; admin PUT "$shed/users/$2" "$(jq --argjson more "$3" '. * $more' "$work/admin")" ;;
        revoke-consent) admin DELETE "$shed/users/$2/consents/$3" ;;
        logout) admin POST "$shed/users/$2/logout" ;;
    esac
    at=$(now)
    status=204
    echo null > "$work/answer"
    write_step change "$(jq --null-input --compact-output --arg kind "$1" --arg id "$2" --arg set "$3" '{kind: $kind, id: $id, set: ($set | fromjson? // $set)}')"
}

form_action() { { grep -o 'action="[^"]*"' "$work/page" || true; } | head -n 1 | sed -e 's/^action="//' -e 's/"$//' -e 's/&amp;/\&/g'; }
location() { tr -d '\r' < "$work/headers" | sed -n 's/^location: //Ip'; }
urlencode() { jq --null-input --raw-output --arg text "$1" '$text | @uri'; }

# login LABEL BROWSER CLIENT USER NAME=VALUE... A browser that knows a user does not ask for the
# password again. The answer is where the browser went and with what.
login() {
    local label=$1 jar=$work/jar-$2 client=$3 user=$4 query="" pair asked=false consented=false target
    shift 4
    touch "$jar"
    for pair in "$@"; do query+="&${pair%%=*}=$(urlencode "${pair#*=}")"; done
    at=$(now)
    status=$(browse "$realm/protocol/openid-connect/auth?client_id=$client$query" --cookie "$jar" --cookie-jar "$jar" --output "$work/page" --dump-header "$work/headers" --write-out '%{http_code}')
    # With organizations, the page asks for the username first.
    for pair in "username=$user" password=pw; do
        if [ "$status" = 200 ] && grep -q " name=\"${pair%%=*}\"" "$work/page"; then
            asked=true
            status=$(browse "$(form_action)" --cookie "$jar" --cookie-jar "$jar" --output "$work/page" --dump-header "$work/headers" --write-out '%{http_code}' --data "$pair")
        fi
    done
    target=$(location)
    case $target in
        "$realm"/*)
            status=$(browse "$target" --cookie "$jar" --cookie-jar "$jar" --output "$work/page" --dump-header "$work/headers" --write-out '%{http_code}')
            target=$(location)
            ;;
    esac
    if [ "$status" = 200 ] && grep -q 'name="accept"' "$work/page"; then
        consented=true
        status=$(browse "$(form_action | sed "s|^/|$host/|")" --cookie "$jar" --cookie-jar "$jar" --output "$work/page" --dump-header "$work/headers" --write-out '%{http_code}' --data accept=Yes \
            --data "session_code=$(sed -n "s/.*name=\"session_code\" value=\"\([^\"]*\)\".*/\1/p" "$work/page")")
        target=$(location)
    fi
    if [ -n "$target" ]; then
        jq --null-input --arg target "$target" 'def pairs: [splits("&") | select(. != "") | [.[:index("=")], (.[index("=") + 1:] | gsub("\\+"; " ") | @urid)]] ;
            ($target | index("#")) as $hash | ($target | index("?")) as $ask
            | if $hash then {by: "fragment", to: $target[:$hash], with: ($target[$hash + 1:] | pairs)}
              elif $ask then {by: "query", to: $target[:$ask], with: ($target[$ask + 1:] | pairs)} else {by: "none", to: $target, with: []} end' > "$work/answer"
    elif [ "$status" = 200 ] && grep -q -i 'type="hidden"' "$work/page"; then
        tr '\n' ' ' < "$work/page" | { grep -o -i '<input type="hidden"[^>]*>' || true; } | sed -E 's/.*[Nn][Aa][Mm][Ee]="([^"]*)".*[Vv][Aa][Ll][Uu][Ee]="([^"]*)".*/\1\t\2/' |
            jq --raw-input --slurp --arg to "$(form_action)" '{by: "form", to: $to, with: [splits("\n") | select(. != "") | split("\t")]}' > "$work/answer"
    else
        # The error page. Only its text matters.
        { grep -o 'class="instruction">[^<]*' "$work/page" || true; } | head -n 1 | sed 's/.*>//' | jq --raw-input --slurp '{by: "page", text: (. | rtrimstr("\n"))}' > "$work/answer"
    fi
    local kind
    for kind in code access_token id_token; do
        held[${kind%_token}:$label]=$(jq --raw-output --arg kind "$kind" '[.with[]? | select(.[0] == $kind) | .[1]][0] // empty' "$work/answer")
    done
    write_step login "$(jq --null-input --compact-output --arg label "$label" --arg browser "$browser_name" --arg client "$client" --arg user "$user" --argjson asked "$asked" --argjson consented "$consented" --argjson form "$(pairs "$@")" \
        '{label: $label, browser: $browser, client: $client, user: $user, asked: $asked, consented: $consented, form: $form}')"
}
# A login with the usual parameters.
app=redirect_uri=http://app.example/cb
visit() { browser_name=$2; login "$@"; }

echo "A login, with keys that the tests know"
KEEP=1 password first plain ann scope=openid
look first plain
for user in bob cat dan eve; do password "plain-$user" plain "$user" scope=openid; userinfo "access:plain-$user"; done

echo "Scopes"
password no-openid plain ann
userinfo access:no-openid
introspect inspector access:no-openid
password empty-scope plain ann scope=
password twice plain ann "scope=openid openid email email"
password gaps plain ann "scope=openid  email"
password unknown plain ann "scope=openid bogus"
password itself plain ann "scope=openid plain"
password more plain ann "scope=openid address phone microprofile-jwt"
look more plain
password default-asked plain ann "scope=profile"
password fewer plain ann "scope=openid address phone"
refresh fewer-1 plain fewer "scope=openid address"
refresh fewer-2 plain fewer-1 "scope=address"
refresh fewer-3 plain fewer-2
refresh fewer-4 plain fewer-3 "scope=openid microprofile-jwt"
for user in ann bob eve dan; do password "narrow-$user" narrow "$user" "scope=openid tools"; introspect inspector "access:narrow-$user"; done

echo "Mappers"
for client in mapped typed moved picky light pair sealed audience old frugal claimant; do
    for user in ann bob; do password "$client-$user" "$client" "$user" scope=openid; look "$client-$user" "$client"; done
done
introspect light access:light-ann
introspect audience access:audience-ann
introspect shed access:audience-ann

echo "Organizations"
for scope in organization organization:acme "organization:*" "organization:acme organization:birch" "organization organization:*" "organization:*  organization:acme" organization:closed organization:nobody organization: company company:acme "company:*" "company organization"; do
    for user in cat bob ann; do
        password "org-$user" org "$user" "scope=openid $scope"
        userinfo "access:org-$user"
        introspect inspector "access:org-$user"
        refresh "org-$user" org "org-$user"
    done
done

echo "Service accounts"
for client in robot robot-refresh; do
    call token "$client" "$client" grant_type=client_credentials
    introspect inspector "access:$client"
    call token "$client" "$client" grant_type=client_credentials scope=openid
    look "$client" "$client"
done
call token nobody plain grant_type=client_credentials

echo "Codes"
visit code a plain ann response_type=code scope=openid state=s1 nonce=n1 "$app"
exchange code plain code "$app"
look code plain
exchange again plain code "$app"
refresh after-again plain code
visit sso a plain ann response_type=code "scope=openid email" "$app"
exchange sso plain sso
visit sso a plain ann response_type=code "scope=openid email" "$app"
exchange sso plain sso redirect_uri=http://app.example/other
visit sso a plain ann response_type=code "scope=openid email" "$app"
exchange stolen mapped sso "$app"
exchange stolen-again plain sso "$app"
call token missing plain grant_type=authorization_code
call token nonsense plain grant_type=authorization_code code=nonsense
visit offline b plain ann response_type=code "scope=openid offline_access" "$app"
exchange offline plain offline "$app"
look offline plain
visit asker a asker ann response_type=code "scope=openid address offline_access" "$app"
exchange asker asker asker "$app"
refresh asker asker asker
change revoke-consent u-ann asker
refresh asker asker asker
visit asker a asker ann response_type=code "scope=openid address" "$app"
exchange asker asker asker "$app"
change revoke-consent u-ann asker
refresh asker asker asker

echo "Proof keys"
verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
visit pk a prover ann response_type=code scope=openid "$app"
visit pk a prover ann response_type=code scope=openid "$app" "code_challenge=$challenge"
visit pk a prover ann response_type=code scope=openid "$app" "code_challenge=$challenge" code_challenge_method=plain
visit pk a prover ann response_type=code scope=openid "$app" code_challenge=short code_challenge_method=S256
visit pk a prover ann response_type=code scope=openid "$app" "code_challenge=$challenge" code_challenge_method=S256
exchange pk prover pk "$app" "code_verifier=$verifier"
for given in "" "code_verifier=short" "code_verifier=${verifier}x"; do
    visit pk a prover ann response_type=code scope=openid "$app" "code_challenge=$challenge" code_challenge_method=S256
    exchange pk prover pk "$app" ${given:+"$given"}
done
visit pk a plain ann response_type=code scope=openid "$app" "code_challenge=$verifier"
exchange pk plain pk "$app" "code_verifier=$verifier"
visit pk a plain ann response_type=code scope=openid "$app" "code_challenge=$verifier" code_challenge_method=S999
visit pk a plain ann response_type=code scope=openid "$app"
exchange pk plain pk "$app" "code_verifier=$verifier"

echo "Response types and modes"
for client in plain old detached sealed; do
    for type in code token id_token "id_token token" "code id_token" "code token" "code id_token token" none; do
        visit shape a "$client" ann "response_type=$type" "scope=openid" state=s/1 nonce=n2 "$app"
    done
    for mode in query fragment form_post jwt query.jwt fragment.jwt form_post.jwt web_message; do
        for type in code "id_token token"; do visit shape a "$client" ann "response_type=$type" "response_mode=$mode" "scope=openid" state=s nonce=n3 "$app"; done
    done
done
visit bare a plain ann "response_type=code" "$app"
visit bare a plain ann "response_type=id_token" scope=openid "$app"
visit bare a plain ann scope=openid "$app"
visit bare a plain ann "response_type=code none" scope=openid "$app"
visit bare a plain ann "response_type=nonsense" scope=openid "$app"
visit bare a plain ann "response_type=code" "scope=openid bogus" state=x "$app"
visit bare a plain ann "response_type=code" "scope=openid" "redirect_uri=http://app.example/cb?own=a%20b&state=mine&x=[1]"
visit bare a plain ann "response_type=code" "scope=openid" "redirect_uri=http://app.example/cb?own=a%20b&x=[1]" "state=ä &+/?"
visit bare a plain ann "response_type=code" "scope=openid" "redirect_uri=http://app.example:80/cb"
visit hybrid c mapped bob "response_type=code id_token token" "scope=openid email" state=s nonce=n4 "$app"
userinfo access:hybrid
introspect inspector access:hybrid
exchange hybrid mapped hybrid "$app"
look hybrid mapped

echo "Levels and the claims parameter"
visit claims d claimant ann response_type=code "scope=openid" nonce=n5 "$app"
exchange claims claimant claims "$app"
look claims claimant
for more in "acr_values=silver" "acr_values=gold" "acr_values=copper silver" "acr_values=1" \
    'claims={"id_token":{"acr":{"essential":true,"values":["silver"]}}}' 'claims={"id_token":{"email":null,"nickname":{"essential":true},"tenant":{"value":"t1"},"many":{"values":["a","b"]}},"userinfo":{"given_name":null,"zoneinfo":null}}'; do
    visit claims d claimant ann response_type=code "scope=openid" nonce=n5 "$app" "$more"
    exchange claims claimant claims "$app"
    look claims claimant
done

echo "Rotation"
for reuse in 0 1 2; do
    change realm "" "{\"revokeRefreshToken\":true,\"refreshTokenMaxReuse\":$reuse}"
    password r0 plain ann scope=openid
    refresh r1 plain r0
    refresh r2 plain r1
    refresh r2b plain r1
    refresh r2c plain r1
    refresh r3 plain r2
    introspect plain refresh:r2
    password q0 plain ann scope=openid
    refresh q1 plain q0
    sleep 1
    refresh q2 plain q1
    sleep 1
    refresh q3 plain q0
    refresh q4 plain q2
    introspect plain refresh:q0
    password o0 plain ann "scope=openid offline_access"
    refresh o1 plain o0
    refresh o2 plain o0
    refresh o3 plain o1
done
change realm "" '{"revokeRefreshToken":false,"refreshTokenMaxReuse":0}'

echo "Refused refresh tokens"
password no plain ann scope=openid
call token no-1 plain grant_type=refresh_token
call token no-1 plain grant_type=refresh_token refresh_token=nonsense
call token no-1 plain grant_type=refresh_token refresh_token=@access:no
call token no-1 plain grant_type=refresh_token refresh_token=@id:no
refresh no-1 mapped no
refresh no-1 plain no "scope=openid bogus"
password no-offline plain dan "scope=openid offline_access"
change logout u-ann ""
refresh no-1 plain no
userinfo access:no
introspect inspector access:no
password no plain bob scope=openid
change user u-bob '{"enabled":false}'
refresh no-1 plain no
userinfo access:no
introspect inspector access:no
change user u-bob '{"enabled":true}'
password no plain bob scope=openid
sleep 2
change client plain "{\"notBefore\":$(now)}"
refresh no-1 plain no
userinfo access:no
introspect inspector access:no
change client plain '{"notBefore":0}'
change realm "" "{\"notBefore\":$(now)}"
refresh no-1 plain no
userinfo access:no
introspect inspector access:no
password after plain bob scope=openid
change realm "" '{"notBefore":0}'

echo "Lifetimes"
change realm "" '{"accessTokenLifespan":120,"accessTokenLifespanForImplicitFlow":240,"ssoSessionIdleTimeout":700,"ssoSessionMaxLifespan":1000,"clientSessionIdleTimeout":500,"clientSessionMaxLifespan":800,"offlineSessionIdleTimeout":3000}'
for client in plain old frugal; do
    password life "$client" ann scope=openid
    password life "$client" ann "scope=openid offline_access"
    refresh life "$client" life
    visit life e "$client" ann response_type=token "scope=openid" nonce=n "$app"
done
change realm "" '{"offlineSessionMaxLifespanEnabled":true,"offlineSessionMaxLifespan":2500,"clientOfflineSessionMaxLifespan":2000,"clientOfflineSessionIdleTimeout":1500}'
for client in plain old frugal; do
    password life "$client" ann "scope=openid offline_access"
    refresh life "$client" life
done
change realm "" '{"offlineSessionMaxLifespanEnabled":false,"offlineSessionIdleTimeout":2592000,"clientOfflineSessionMaxLifespan":0,"clientOfflineSessionIdleTimeout":0,"accessTokenLifespan":300,"accessTokenLifespanForImplicitFlow":900,"ssoSessionIdleTimeout":1800,"ssoSessionMaxLifespan":36000,"clientSessionIdleTimeout":0,"clientSessionMaxLifespan":0}'

echo "Introspection and revocation"
password look plain ann scope=openid
introspect open access:look
introspect plain access:look
introspect plain id:look
introspect mapped id:look
introspect plain refresh:look token_type_hint=refresh_token
introspect plain access:look token_type_hint=refresh_token
introspect plain refresh:look token_type_hint=access_token
introspect mapped refresh:look
introspect plain access:look token_type_hint=nonsense
call introspect "" plain
call introspect "" inspector token=nonsense
call introspect "" inspector token=
ACCEPT=application/jwt introspect inspector access:look
ACCEPT=application/jwt introspect plain access:look
userinfo id:look
userinfo refresh:look
userinfo access:nothing
call revoke "" plain
call revoke "" plain token=nonsense
call revoke "" mapped token=@access:look
call revoke "" mapped token=@refresh:look
call revoke "" plain token=@id:look
call revoke "" plain token=@access:look token_type_hint=nonsense
call revoke "" plain token=@access:look
introspect inspector access:look
userinfo access:look
refresh look-2 plain look
call revoke "" plain token=@refresh:look-2
introspect inspector access:look-2
refresh look-3 plain look-2
call revoke "" plain token=@refresh:look-2
password look plain ann "scope=openid offline_access"
call revoke "" plain token=@refresh:look
refresh look-3 plain look

# list writes the lines of a file as a JSON list with one item on each line.
list() { jq --slurp --raw-output '"[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' "$@"; }
# The first login in a browser starts a file of its own, because no file here may be larger than 500 KB.
first=$(grep --max-count=1 --line-number '^{"do":"login"' "$work/steps" | cut -d: -f1)
list <(sed -n "1,$((first - 1))p" "$work/steps") > "$out/tokens.json"
list <(sed -n "$first,\$p" "$work/steps") > "$out/logins.json"
echo "tokens.json and logins.json: $(wc -l < "$work/steps") steps"

echo "Redirect URIs"
# try VALID REQUESTED. VALID is a JSON list. The login page or an answer to it means yes.
: > "$work/redirects"
admin GET "$shed/clients/open"
base=$(jq . "$work/admin")
last=
attempt() {
    local answer
    if [ "$1" != "$last" ]; then
        admin PUT "$shed/clients/open" "$(jq --argjson uris "${1%%|*}" --arg root "${1#*|}" '.redirectUris = $uris | .rootUrl = $root' <<< "$base")"
        last=$1
    fi
    browse "$realm/protocol/openid-connect/auth?client_id=open&response_type=code&scope=openid&prompt=none${2:+&redirect_uri=$(urlencode "$2")}" --output /dev/null --dump-header "$work/headers"
    answer=$(location)
    answer=${answer%%[?&]error=*}
    jq --null-input --compact-output --argjson valid "${1%%|*}" --arg root "${1#*|}" --arg asked "$2" --arg answer "$answer" '{valid: $valid, root: $root, asked: $asked, answer: (if $answer == "" then null else $answer end)}' >> "$work/redirects"
}
wide='["http://app.example/a/*"]|'
for asked in http://app.example/a/ http://app.example/a http://app.example/a/b http://app.example/ab http://app.example/a/b?x=1 "http://app.example/a/b#f" "http://app.example/a?x=/b" \
    http://app.example/a/../b http://app.example/a/%2e%2e/b http://app.example/a/%2E%2E/b http://app.example/a/.%2e/b http://app.example/a/%252e%252e/b http://app.example/a/..%2fb http://app.example/a/b/.. http://app.example/a/..b http://app.example/a/./b \
    http://user@app.example/a/b http://user:pw@app.example/a/b http://app.example:80/a/b http://app.example:81/a/b http://APP.example/a/b HTTP://app.example/a/b https://app.example/a/b http://app.example.evil.example/a/b \
    http://app.example@evil.example/a/b 'http://app.example\@evil.example/a/b' "http://app.example/a/b c" http://app.example/a/%zz "http://app.example/a/ä" //app.example/a/b /a/b a/b "" "javascript:alert(1)" "http:/app.example/a/b" http:///a/b \
    "http://app.example/a/b?code=1" "http://app.example/a/b?CODE=1" "http://app.example/a/b?c%6Fde=1" "http://app.example/a/b#state=1" "http://app.example/a/b?x=code" "http://app.example/a/b?response" "http://app.example/a/b?session_state" urn:ietf:wg:oauth:2.0:oob; do attempt "$wide" "$asked"; done
for asked in http://evil.example/x https://evil.example custom:cb "javascript:alert(1)" "data:text/html,x" http://user@evil.example/ http://evil.example/../x; do attempt '["*"]|' "$asked"; done
for asked in http://app.example/ http://app.example http://app.example/x http://app.example.evil.example/ http://app.example:8080/ http://app.example@evil.example/; do attempt '["http://app.example*"]|' "$asked"; attempt '["http://app.example/*"]|' "$asked"; attempt '["http://app.example:*"]|' "$asked"; attempt '["http://*"]|' "$asked"; done
for asked in http://app.example/cb http://app.example/cb/ http://app.example/cb?x=1 "http://app.example/cb#x" http://app.example/CB http://app.example/cb/../cb http://user@app.example/cb; do attempt '["http://app.example/cb"]|' "$asked"; done
for asked in http://app.example/cb?x=1 http://app.example/cb?x=12 http://app.example/cb http://app.example/cb?y=1; do attempt '["http://app.example/cb?x=1"]|' "$asked"; attempt '["http://app.example/cb?x=1*"]|' "$asked"; attempt '["http://app.example/cb?*"]|' "$asked"; done
for asked in http://127.0.0.1/cb http://127.0.0.1:5000/cb http://127.0.0.1:5000/other https://127.0.0.1:5000/cb http://localhost:5000/cb "http://[::1]:5000/cb" "http://[::1]/cb" "http://[0:0:0:0:0:0:0:1]:5000/cb" http://127.0.0.2:5000/cb http://127.0.0.1.evil.example:5000/cb http://user@127.0.0.1:5000/cb http://LOCALHOST:5000/cb http://localhost:80/cb; do
    attempt '["http://127.0.0.1/cb"]|' "$asked"
    attempt '["http://localhost/*"]|' "$asked"
    attempt '["http://[::1]/cb"]|' "$asked"
    attempt '["http://localhost:8080/cb"]|' "$asked"
    attempt '["http://127.0.0.1:80/cb"]|' "$asked"
done
for asked in custom:cb custom:/cb custom://host/cb custom:other custom:cb/../x customer:cb; do attempt '["custom:*"]|' "$asked"; attempt '["custom:cb"]|' "$asked"; attempt '["custom://*"]|' "$asked"; attempt '["custom:/*"]|' "$asked"; done
for asked in http://root.example/app/x http://root.example/app /app/x http://vein.example/app/x http://root.example/other http://root.example/app/../x; do attempt '["/app/*"]|http://root.example' "$asked"; attempt '["/app/*"]|' "$asked"; attempt '["/app/*"]|http://root.example/base' "$asked"; done
# shellcheck disable=SC2016 # Keycloak expands these.
for asked in http://vein.example/realms/x http://vein.example/x; do attempt '["/realms/*"]|${authBaseUrl}' "$asked"; attempt '["/realms/*"]|${authAdminUrl}' "$asked"; done
attempt '["http://app.example/a/*"]|' ""
attempt '["http://app.example/a"]|' ""
attempt '["http://app.example/a","http://app.example/b"]|' ""
attempt '["http://app.example/a/*","http://app.example/*"]|' http://app.example/b
attempt '["http://app.example/a/b","http://app.example/a/**"]|' http://app.example/a/c
attempt '["urn:ietf:wg:oauth:2.0:oob"]|' urn:ietf:wg:oauth:2.0:oob
attempt '["urn:ietf:wg:oauth:2.0:oob"]|' urn:ietf:wg:oauth:2.0:oob:auto
jq --slurp --raw-output '"[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' "$work/redirects" > "$out/redirects.json"
echo "redirects.json: $(wc -l < "$work/redirects") attempts"
