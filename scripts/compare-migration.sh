#!/usr/bin/env bash
# Compares what `hemlock migrate` reads from the tables of a Keycloak 26.8.4 with what `kc.sh export` writes from the same
# database, field for field and for every realm. Also compares the list of tables in packages/donor/src/atlas.blood with
# the tables that are there.
#
# The scenarios of assay fill the Keycloak, and scripts/fill-keycloak.sh adds what they leave empty.
#
# Usage: scripts/compare-migration.sh [--only TEXTS]
#
#   --only TEXTS  Only the scenarios with one of these texts in their name, for example "account,directory".
#
# KEEP=1 leaves the containers and the files, and prints where they are.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

keycloak_image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
postgres_image=docker.io/postgres:19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8
ldap_image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
only=
if [ "${1:-}" = --only ]; then only=$2; fi
name=migration-$$
work=$(mktemp -d)
directory=ldap://127.0.0.1:24389

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    if [ -n "${KEEP:-}" ]; then
        echo "kept: $work, and the containers and the network $name"
        return
    fi
    for own in ldap keycloak export postgres; do docker stop "$name-$own" > /dev/null 2>&1 || true; done
    docker network rm "$name" > /dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

mkdir -p target
scripts/heavy.sh blood build assay.main -o target/assay >&2

# The certificates for people, as in scripts/conformance.sh.
people=packages/clot/testdata/people.json
mkdir -p "$work/people/lists" "$work/theirs" "$work/ours"
{
    echo '-----BEGIN CERTIFICATE-----'
    jq -r .people.root "$people" | fold -w 64
    echo '-----END CERTIFICATE-----'
} > "$work/people/root.crt"
for list in $(jq -r '.lists | keys[]' "$people"); do jq -r --arg name "$list" '.lists[$name]' "$people" | base64 -d > "$work/people/lists/$list.crl"; done
chmod -R a+rX "$work" && chmod a+rwx "$work/theirs"

docker network create "$name" > /dev/null
docker run -d --rm --name "$name-postgres" --network "$name" -p 127.0.0.1::5432 -e POSTGRES_PASSWORD=compare "$postgres_image" > /dev/null
# The image starts a temporary server first, which only listens on its Unix socket.
for _ in $(seq 120); do if docker exec "$name-postgres" pg_isready -q -h 127.0.0.1 -U postgres; then break; fi; sleep 0.5; done
database=(-e KC_DB=postgres -e "KC_DB_URL=jdbc:postgresql://$name-postgres/postgres" -e KC_DB_USERNAME=postgres -e KC_DB_PASSWORD=compare)

# start [FEATURES]: a Keycloak on the database, with a directory of its own.
start() {
    docker run -d --rm --name "$name-keycloak" --network "$name" --memory 1500m -p 127.0.0.1::8080 "${database[@]}" -v "$work/people/root.crt:/opt/people.crt:ro" -v "$work/people/lists:/opt/keycloak/conf/lists:ro" \
        -e KC_TRUSTSTORE_PATHS=/opt/people.crt -e KC_SPI_X509CERT_LOOKUP__PROVIDER=rfc9440 -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin \
        "$keycloak_image" start --http-enabled=true --hostname-strict=false --hostname-debug=true ${1:+--features="$1"} > /dev/null
    docker run -d --rm --name "$name-ldap" --memory 512m --network "container:$name-keycloak" --entrypoint sleep "$ldap_image" 7200 > /dev/null
    docker cp --quiet scripts/openldap-people.sh "$name-ldap:/people.sh"
    docker exec -d "$name-ldap" sh -c 'sh /people.sh 30 24389 > /people.log 2>&1'
    url=http://$(docker port "$name-keycloak" 8080)
    for _ in $(seq 180); do if curl -fs -m 2 -o /dev/null "$url/realms/master"; then return; fi; sleep 1; done
    echo 'Keycloak did not start' >&2
    return 1
}

stop() { docker stop "$name-ldap" "$name-keycloak" > /dev/null; }

# fill TEXTS: runs scenarios and keeps their realms. What they find out does not matter here.
fill() { ASSAY_REFERENCE_INTERNAL_BASE=http://127.0.0.1:8080 target/assay --reference "$url" --reference-only --keep --directory "$directory" --only "$1" > "$work/assay.log" 2>> "$work/scenarios.log" || true; }

start
fill "$only"
DIRECTORY=$directory scripts/fill-keycloak.sh "$url" clinic
stop
# Some tables only fill with features that are off by default. Keycloak adds the settings of client types to an export, and
# they are not in the database, so the export has all features but that one.
features=oid4vc-vci,oid4vc-vci-rest-credential-offer,oid4vc-vci-preauth-code,oid4vc-mdoc,parameterized-scopes,ssf,token-exchange-delegation,docker
if [ -z "$only" ]; then
    start "$features,client-types,client-admin-api:v2"
    fill 'credential issuer,parameterized scopes,shared signals,client types,delegation,client admin v2'
    stop
fi
# What a store leaves that only keeps some things in Keycloak. No directory does all of it.
docker exec -i "$name-postgres" psql -q -v ON_ERROR_STOP=1 -U postgres > /dev/null << 'SQL'
WITH u AS (SELECT r.id AS realm_id, c.id AS store, 'f:' || c.id || ':user2' AS id FROM realm r JOIN component c ON c.realm_id = r.id AND c.provider_id = 'ldap' WHERE r.name = 'clinic'),
 a AS (INSERT INTO federated_user (id, storage_provider_id, realm_id) SELECT id, store, realm_id FROM u),
 b AS (INSERT INTO fed_user_attribute (id, name, user_id, realm_id, storage_provider_id, value, long_value) SELECT gen_random_uuid()::text, n.name, u.id, u.realm_id, u.store, n.value, n.long
   FROM u, (VALUES ('badge', '7', NULL), ('badge', '8', NULL), ('fedNotBefore', '1700000000', NULL), ('story', NULL, repeat('long ', 500))) n (name, value, long)),
 c AS (INSERT INTO fed_user_required_action (required_action, user_id, realm_id, storage_provider_id) SELECT 'VERIFY_EMAIL', id, realm_id, store FROM u),
 d AS (INSERT INTO fed_user_role_mapping (role_id, user_id, realm_id, storage_provider_id) SELECT k.id, u.id, u.realm_id, u.store FROM u JOIN keycloak_role k ON k.realm_id = u.realm_id AND k.name IN ('doctor', 'nurse')),
 e AS (INSERT INTO fed_user_group_membership (group_id, user_id, realm_id, storage_provider_id) SELECT g.id, u.id, u.realm_id, u.store FROM u JOIN keycloak_group g ON g.realm_id = u.realm_id AND g.name = 'night'),
 f AS (INSERT INTO fed_user_credential (id, salt, type, created_date, user_id, realm_id, storage_provider_id, user_label, secret_data, credential_data, priority)
   SELECT gen_random_uuid()::text, 'saltsalt'::bytea, 'password', 1700000000000, id, realm_id, store, 'old', '{"value":"b2xk","salt":"__SALT__","additionalParameters":{}}', '{"hashIterations":1,"algorithm":"pbkdf2-sha256","additionalParameters":{}}', 10 FROM u),
 g AS (INSERT INTO fed_user_consent (id, client_id, user_id, realm_id, storage_provider_id, created_date, last_updated_date) SELECT gen_random_uuid()::text, k.id, u.id, u.realm_id, u.store, 1700000000000, 1700000001000
   FROM u JOIN client k ON k.realm_id = u.realm_id AND k.client_id = 'portal' RETURNING id, realm_id),
 h AS (INSERT INTO fed_user_consent_cl_scope (user_consent_id, scope_id) SELECT g.id, s.id FROM g JOIN client_scope s ON s.realm_id = g.realm_id AND s.name IN ('profile', 'email'))
INSERT INTO broker_link (identity_provider, storage_provider_id, realm_id, broker_user_id, broker_username, token, user_id) SELECT 'partner', store, realm_id, 'p-98', 'user.two', 'a token', id FROM u;
SQL

docker run --rm --name "$name-export" --network "$name" --memory 1500m "${database[@]}" -v "$work/theirs:/out" "$keycloak_image" export --dir /out --users same_file --features="$features" > "$work/export.log" 2>&1 || {
    grep ERROR "$work/export.log" >&2
    exit 1
}
ASSAY_DONOR_URL="postgres://postgres:compare@$(docker port "$name-postgres" 5432 | sed -n 1p)/postgres?sslmode=disable" target/assay --draw "$work/ours"

# One text for a realm that does not depend on the order in lists, except where the order counts: the first credential is
# the one that a user is asked for, and the steps of a login run one after the other.
#
# Three things in an export are not in the database. Keycloak computes the types of identity providers and the schema of
# admin permissions, and no import reads them. And while an organization is switched off, its own members and identity
# providers look as if they were switched off too.
flat() {
    jq -S 'def loose: walk(if type == "array" then sort_by(tojson) else . end);
        def texts: walk(if type == "string" and (startswith("[") or startswith("{")) then (. as $t | try (fromjson | loose) catch $t) else . end);
        def numbered: [range(length) as $i | .[$i] + {place: $i}];
        ([.organizations[]? | select(.enabled | not) | .members[]? | select(.membershipType == "MANAGED") | .username]) as $away
        | ([.organizations[]? | select(.enabled | not) | .identityProviders[]?.alias]) as $shut
        | del(.identityProviders[]?.types, .clients[]?.authorizationSettings.authorizationSchema)
        | (.users[]? | select(.username as $n | $away | index($n)) | .enabled) = "away"
        | (.identityProviders[]? | select(.alias as $n | $shut | index($n)) | .enabled) = "away"
        | (.users[]?, .federatedUsers[]? | .credentials | select(.)) |= numbered
        | (.authenticationFlows[]?.authenticationExecutions | select(.)) |= numbered
        | texts | loose'
}
total=0 realms=0 users=0
for file in "$work"/theirs/*-realm.json; do
    id=$(jq -r .id "$file") parts=()
    for part in "${file%-realm.json}-users-0.json" "${file%-realm.json}-federated-users-0.json"; do if [ -f "$part" ]; then parts+=("$part"); fi; done
    jq -s '(map(select(has("id")))[0]) + {users: (map(select(has("id") | not) | .users // []) | add // []), federatedUsers: (map(select(has("id") | not) | .federatedUsers // []) | add // [])}' "$file" "${parts[@]}" | flat > "$work/theirs.json"
    jq '.users //= [] | .federatedUsers //= []' "$work/ours/$id.json" | flat > "$work/ours.json"
    count=$(diff "$work/theirs.json" "$work/ours.json" | tee "$work/ours/$id.diff" | grep -c '^[<>]' || true)
    if [ "$count" != 0 ]; then
        printf '%6s different lines in the realm %s\n' "$count" "$(jq -r .realm "$file")"
        grep '^[<>]' "$work/ours/$id.diff" | cut -c1-200 | sed -n 1,20p
    fi
    total=$((total + count)) realms=$((realms + 1)) users=$((users + $(jq '.users | length' "$work/ours.json")))
done
drawn=("$work"/ours/*.json)
echo "compared $realms realms with $users users: $total different lines"
[ "$total" = 0 ] && [ "$realms" = "${#drawn[@]}" ]
