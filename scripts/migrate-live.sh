#!/usr/bin/env bash
# Two Hemlock servers run while `hemlock migrate` puts new realms in the place of old ones. No answer may be made of both,
# and afterwards both servers show the new realm at once. PostgreSQL has the tables of Keycloak 26.8.4 from
# packages/donor/testdata, so no Keycloak runs.
#
# Usage: scripts/migrate-live.sh [ROUNDS]
#
# In each round, a claim of a client and a claim of a user get the same new number. A token with two numbers is a mix.
# target/hemlock has to be there: scripts/heavy.sh blood build hemlock.main --release -o target/hemlock
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

image=docker.io/postgres:19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8
name=migrate-live-$$
work=$(mktemp -d)
rounds=${1:-6}
crowd=${CROWD:-20000}
hemlock=${HEMLOCK:-target/hemlock}
servers=()

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    touch "$work/end"
    for own in "${servers[@]}"; do kill "$own" 2> /dev/null || true; done
    docker stop "$name" > /dev/null 2>&1 || true
    wait
    rm -rf "$work"
}
trap cleanup EXIT

passed=0 failed=0
check() {
    if "${@:2}"; then passed=$((passed + 1)); else
        failed=$((failed + 1))
        echo "FAILED: $1"
    fi
}
same() { [ "$1" = "$2" ] || { echo "  '${1:0:300}' is not '$2'"; return 1; }; }

docker run -d --rm --name "$name" -p 127.0.0.1::5432 -e POSTGRES_PASSWORD=word "$image" > /dev/null
port=$(docker port "$name" 5432 | sed -n '1s/.*://p')
# The image starts a temporary server first, and the port of the host opens on its own time.
for _ in $(seq 240); do if [[ "$(docker logs "$name" 2>&1)" == *'init process complete'* ]] && docker run --rm --network host -e PGPASSWORD=word "$image" psql -qtA -h 127.0.0.1 -p "$port" -U postgres -c 'SELECT 1' > /dev/null 2>&1; then break; fi; sleep 0.5; done
psql() { docker exec -i "$name" psql -qtA -v ON_ERROR_STOP=1 -U postgres "$@"; }

salt=c2FsdHNhbHRzYWx0c2FsdA==
hash=$(openssl kdf -binary -keylen 64 -kdfopt digest:SHA256 -kdfopt pass:ivy-password -kdfopt "hexsalt:$(base64 -d <<< "$salt" | od -An -tx1 | tr -d ' \n')" -kdfopt iter:1 PBKDF2 | base64 -w0)
psql -c "CREATE DATABASE hemlock"
psql -1 < packages/donor/testdata/keycloak.sql
psql -v crowd="$crowd" -v secret="{\"value\":\"$hash\",\"salt\":\"$salt\",\"additionalParameters\":{}}" << 'SQL'
INSERT INTO realm (id, name, enabled, events_enabled, registration_allowed, remember_me, reset_password_allowed, social, update_profile_on_soc_login, verify_email, internationalization_enabled, reg_email_as_username,
    admin_events_enabled, admin_events_details_enabled, edit_username_allowed, revoke_refresh_token, login_with_email_allowed, duplicate_emails_allowed, allow_user_managed_access, sso_max_lifespan_remember_me,
    sso_idle_timeout_remember_me, sso_idle_timeout, sso_max_lifespan, access_token_lifespan, password_policy)
    VALUES ('k1', 'orchard', TRUE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, 0, 0, 1800, 36000, 300, 'hashAlgorithm(pbkdf2-sha256) and hashIterations(1)');
INSERT INTO client (id, realm_id, client_id, enabled, full_scope_allowed, public_client, bearer_only, surrogate_auth_required, frontchannel_logout, consent_required, service_accounts_enabled, standard_flow_enabled,
    implicit_flow_enabled, direct_access_grants_enabled, always_display_in_console, protocol, secret, client_authenticator_type)
    VALUES ('c1', 'k1', 'press', TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, TRUE, FALSE, 'openid-connect', 'press-secret', 'client-secret');
INSERT INTO protocol_mapper (id, name, protocol, protocol_mapper_name, client_id) VALUES ('m1', 'paint', 'openid-connect', 'oidc-hardcoded-claim-mapper', 'c1'), ('m2', 'wear', 'openid-connect', 'oidc-usermodel-attribute-mapper', 'c1');
INSERT INTO protocol_mapper_config (protocol_mapper_id, name, value) VALUES ('m1', 'claim.name', 'paint'), ('m1', 'claim.value', '0'), ('m1', 'access.token.claim', 'true'), ('m1', 'jsonType.label', 'String'),
    ('m2', 'claim.name', 'wear'), ('m2', 'user.attribute', 'wear'), ('m2', 'access.token.claim', 'true'), ('m2', 'jsonType.label', 'String');
INSERT INTO user_entity (id, realm_id, username, email_verified, enabled, not_before, service_account_client_link, first_name, last_name, email) VALUES ('u1', 'k1', 'ivy', TRUE, TRUE, 0, NULL, 'Ivy', 'Green', 'ivy@orchard.test'),
    ('u2', 'k1', 'service-account-press', TRUE, TRUE, 0, 'c1', NULL, NULL, NULL);
INSERT INTO user_attribute (id, user_id, name, value) VALUES ('a1', 'u1', 'wear', '0'), ('a2', 'u2', 'wear', '0');
INSERT INTO credential (id, user_id, type, priority, created_date, secret_data, credential_data) VALUES ('w1', 'u1', 'password', 10, 1, :'secret', '{"hashIterations":1,"algorithm":"pbkdf2-sha256","additionalParameters":{}}');
INSERT INTO user_entity (id, realm_id, username, email_verified, enabled, not_before) SELECT md5(n::text), 'k1', 'person' || lpad(n::text, 6, '0'), TRUE, TRUE, 0 FROM generate_series(1, :crowd) n;
SQL

export HEMLOCK_DB_URL="postgres://postgres:word@127.0.0.1:$port/hemlock?sslmode=disable"
migrate() { HEMLOCK_MIGRATE_FROM_URL="postgres://postgres:word@127.0.0.1:$port/postgres?sslmode=disable" "$hemlock" migrate > "$work/log" 2>&1 || { cat "$work/log"; return 1; }; }
check 'the first copy' migrate

bases=()
for _ in 1 2; do
    own=$(shuf -i 20000-32000 -n 1)
    while (: < "/dev/tcp/127.0.0.1/$own") 2> /dev/null; do own=$((own + 1)); done
    HEMLOCK_HTTP_ENABLED=true HEMLOCK_HTTP_PORT=$own HEMLOCK_HTTP_MANAGEMENT_PORT=0 HEMLOCK_HOSTNAME=http://orchard.test "$hemlock" start 2>> "$work/server-$own" &
    servers+=($!)
    bases+=("http://127.0.0.1:$own")
done
for base in "${bases[@]}"; do for _ in $(seq 200); do if curl -fs -m 2 -o /dev/null "$base/realms/orchard"; then break; fi; sleep 0.1; done; done

token=(-d client_id=press -d client_secret=press-secret)
# numbers < ANSWERS: the two numbers of each token, or the status of a refusal.
numbers() { jq -rR 'fromjson? | if .access_token then (.access_token | split(".")[1] | gsub("-"; "+") | gsub("_"; "/") | . + ("=" * ((4 - length % 4) % 4)) | @base64d | fromjson | "\(.paint) \(.wear)") else .error end'; }
ask() { curl -sS "$1/realms/orchard/protocol/openid-connect/token" "${token[@]}" -d grant_type=client_credentials | numbers; }
login() { curl -sS -m 120 -w '\n%{http_code} %{time_total}\n' "$1/realms/orchard/protocol/openid-connect/token" "${token[@]}" -d grant_type=password -d username=ivy -d password=ivy-password; }

check 'somebody can sign in' same "$(login "${bases[0]}" | numbers)" '0 0'
# Many at once without a pause, and somebody who signs in again and again.
for base in "${bases[@]}"; do
    while [ ! -e "$work/end" ]; do
        curl -sS --no-progress-meter --parallel --parallel-max 24 -w '\n' "${token[@]}" -d grant_type=client_credentials "$base/realms/orchard/protocol/openid-connect/token?n=[1-400]" >> "$work/answers-${base##*:}" 2>> "$work/trouble" || true
    done &
    while [ ! -e "$work/end" ]; do login "$base" >> "$work/logins-${base##*:}"; sleep 0.05; done &
done

for round in $(seq "$rounds"); do
    psql -c "UPDATE protocol_mapper_config SET value = '$round' WHERE name = 'claim.value'" -c "UPDATE user_attribute SET value = '$round' WHERE name = 'wear'"
    sleep 1
    check "copy $round" migrate
    for base in "${bases[@]}"; do check "both servers show copy $round at once" same "$(ask "$base")" "$round $round"; done
done
touch "$work/end"
sleep 2
for base in "${bases[@]}"; do check 'somebody can sign in afterwards' same "$(login "$base" | numbers)" "$rounds $rounds"; done

cat "$work"/answers-* | numbers | sort | uniq -c > "$work/counts"
echo 'Tokens for a client, by both numbers:'
cat "$work/counts"
check 'no token is a mix' same "$(awk 'NF == 3 && $2 != $3' "$work/counts")" ''
check 'every refusal says to try again' same "$(awk 'NF == 2 && $2 != "temporarily_unavailable"' "$work/counts")" ''
echo 'Sign-ins of a person, by status:'
cat "$work"/logins-* | grep -E '^[0-9]{3} [0-9.]+$' | awk '{count[$1]++; if ($2 > longest[$1]) longest[$1] = $2} END {for (own in count) print "  " own ": " count[own] ", longest " longest[own] " s"}'
check 'a sign-in works or has to be tried again' same "$(cat "$work"/logins-* | grep -E '^[0-9]{3} [0-9.]+$' | awk '$1 != 200 && $1 != 503 {print $1}' | sort | uniq -c)" ''
check 'no sign-in is a mix' same "$(cat "$work"/logins-* | grep '^{' | numbers | awk 'NF == 2 && $1 != $2')" ''
if [ "$failed" != 0 ]; then grep -hE 'ERROR|WARN' "$work"/server-* | cut -c1-260 | sed 's/^[^ ]* //; s/http.request.id=[^ ]*//' | sort | uniq -c | sort -rn | sed -n 1,12p; fi
echo "$passed checks passed, $failed failed"
[ "$failed" = 0 ]
