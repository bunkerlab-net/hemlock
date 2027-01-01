#!/usr/bin/env bash
# What `hemlock migrate` does about its two databases: it refuses to write where Keycloak has its tables, it gives no
# password to a server that it cannot verify, and a copy that somebody kills leaves the realm as it was. PostgreSQL has the
# tables of Keycloak 26.8.4 from packages/donor/testdata, so no Keycloak runs.
#
# Usage: scripts/migrate-source.sh
#
# target/hemlock has to be there: scripts/heavy.sh blood build hemlock.main --release -o target/hemlock
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=/dev/null
. scripts/clean-settings.sh

image=docker.io/postgres:19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8
name=migrate-source-$$
work=$(mktemp -d)
crowd=60000

# shellcheck disable=SC2329 # The trap below calls it.
cleanup() {
    docker stop "$name" > /dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

passed=0 failed=0
# check TEXT COMMAND...: whether the command succeeds.
check() {
    if "${@:2}"; then passed=$((passed + 1)); else
        failed=$((failed + 1))
        echo "FAILED: $1"
    fi
}
same() { [ "$1" = "$2" ] || { echo "  '$1' is not '$2'"; return 1; }; }
has() { [[ "$1" == *"$2"* ]] || { echo "  '${1:0:400}' has no '$2'"; return 1; }; }
lacks() { [[ "$1" != *"$2"* ]] || { echo "  '${1:0:400}' has '$2'"; return 1; }; }

docker run -d --rm --name "$name" -p 127.0.0.1::5432 -e POSTGRES_PASSWORD=word "$image" -c log_connections=on > /dev/null
port=$(docker port "$name" 5432 | sed -n '1s/.*://p')
# The image starts a temporary server first, and the port of the host opens on its own time.
for _ in $(seq 240); do if [[ "$(docker logs "$name" 2>&1)" == *'init process complete'* ]] && docker run --rm --network host -e PGPASSWORD=word "$image" psql -qtA -h 127.0.0.1 -p "$port" -U postgres -c 'SELECT 1' > /dev/null 2>&1; then break; fi; sleep 0.5; done
psql() { docker exec -i "$name" psql -qtA -v ON_ERROR_STOP=1 -U postgres "$@"; }

psql -c "CREATE SCHEMA hemlock" -c "CREATE DATABASE other"
psql -1 < packages/donor/testdata/keycloak.sql
psql -v crowd="$crowd" << 'SQL'
INSERT INTO realm (id, name, enabled, events_enabled, registration_allowed, remember_me, reset_password_allowed, social, update_profile_on_soc_login, verify_email, internationalization_enabled, reg_email_as_username,
    admin_events_enabled, admin_events_details_enabled, edit_username_allowed, revoke_refresh_token, login_with_email_allowed, duplicate_emails_allowed, allow_user_managed_access, sso_max_lifespan_remember_me,
    sso_idle_timeout_remember_me, sso_idle_timeout, sso_max_lifespan)
    VALUES ('k1', 'orchard', TRUE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, 0, 0, 1800, 36000);
INSERT INTO user_entity (id, realm_id, username, email_verified, enabled, not_before) SELECT md5(n::text), 'k1', 'person' || lpad(n::text, 6, '0'), TRUE, TRUE, 0 FROM generate_series(1, :crowd) n;
SQL

# migrate TARGET SOURCE [OPTION...]: one copy, whose messages go to $work/log.
migrate() { HEMLOCK_DB_URL=$1 HEMLOCK_MIGRATE_FROM_URL=$2 target/hemlock migrate "${@:3}" > "$work/log" 2>&1; }
# works TEXT TARGET SOURCE: a copy that has to work.
works() { if migrate "$2" "$3"; then passed=$((passed + 1)); else check "$1 ($(sed -n '$p' "$work/log"))" false; fi; }
at() { echo "postgres://postgres:${3:-word}@$1:$port/$2"; }
tables() { psql -c "SELECT count(*), coalesce(sum(n_tup_ins + n_tup_upd + n_tup_del), 0) FROM pg_stat_user_tables WHERE schemaname = 'public'"; }

echo 'One database for both'
before=$(tables)
for pair in '127.0.0.1 127.0.0.1' 'localhost 127.0.0.1' '127.0.0.1 localhost'; do
    for option in --dry-run --override; do
        if migrate "$(at "${pair% *}" postgres)" "$(at "${pair#* }" postgres)" "$option"; then check "the tables of Keycloak are refused ($pair $option)" false; fi
        check "the message says why ($pair $option)" has "$(< "$work/log")" 'Nothing was written'
    done
done
sleep 1
check 'the tables of Keycloak are as they were' same "$(tables)" "$before"
export HEMLOCK_DB_SCHEMA=hemlock
works 'another schema of the same database works' "$(at 127.0.0.1 postgres)" "$(at 127.0.0.1 postgres)"
check 'it has the users' same "$(psql -c "SELECT count(*) FROM hemlock.user_account u JOIN hemlock.realm r ON r.id = u.realm_id WHERE r.name = 'orchard'")" "$crowd"
works 'and again' "$(at 127.0.0.1 postgres)" "$(at localhost postgres)"
unset HEMLOCK_DB_SCHEMA
check 'the tables of Keycloak are still as they were' same "$(tables)" "$before"

echo 'A server that has to prove its name'
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj '/CN=Orchard authority' -keyout "$work/authority-secret" -out "$work/authority" 2> /dev/null
# serve HOST: gives the server a certificate of the authority for this name.
serve() {
    local file
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=$1" -addext "subjectAltName=DNS:$1" -addext 'basicConstraints=critical,CA:FALSE' \
        -CA "$work/authority" -CAkey "$work/authority-secret" -keyout "$work/server-secret" -out "$work/server" 2> /dev/null
    for file in server server-secret; do docker exec -i -u postgres "$name" sh -c "umask 077; cat > /var/lib/postgresql/$file" < "$work/$file"; done
    psql -c "ALTER SYSTEM SET ssl_cert_file = '/var/lib/postgresql/server'" -c "ALTER SYSTEM SET ssl_key_file = '/var/lib/postgresql/server-secret'" -c "ALTER SYSTEM SET ssl = on" -c "SELECT pg_reload_conf()" > /dev/null
    sleep 1
}
export HEMLOCK_MIGRATE_FROM_TLS_MODE=verify-server
# tries WHAT HOST PASSWORD: a dry run into a new file. Prints what the server noted meanwhile.
tries() {
    local since
    since=$(docker logs "$name" 2>&1 | wc -l)
    if migrate "sqlite:$work/none.sqlite" "$(at "$2" postgres "$3")" --dry-run; then echo worked > "$work/end"; else echo refused > "$work/end"; fi
    sleep 0.5
    docker logs "$name" 2>&1 | sed "1,${since}d" > "$work/noted"
    check "$1: somebody came" has "$(< "$work/noted")" 'connection received'
}
# A wrong password shows in the log of the server when it arrives, so it tells whether it was sent.
tries 'a server without TLS' localhost wrong
check 'a server without TLS is refused' same "$(< "$work/end")" refused
check 'and hears no password' lacks "$(< "$work/noted")" 'password authentication failed'
serve orchard.test
tries 'an unknown authority' localhost wrong
check 'an unknown authority is refused' same "$(< "$work/end")" refused
check 'and its server hears no password' lacks "$(< "$work/noted")" 'password authentication failed'
export HEMLOCK_TRUSTSTORE_PATHS=$work/authority
if migrate "sqlite:$work/none.sqlite" "$(at 127.0.0.1 postgres wrong)" --dry-run; then check 'an address without a name is refused' false; fi
tries 'another name' localhost wrong
check 'a certificate for another name is refused' same "$(< "$work/end")" refused
check 'and that server hears no password' lacks "$(< "$work/noted")" 'password authentication failed'
serve localhost
tries 'a wrong password' localhost wrong
check 'a wrong password is refused' same "$(< "$work/end")" refused
check 'and the server that may hear it does' has "$(< "$work/noted")" 'password authentication failed'
check 'no message has the password' lacks "$(< "$work/log")" wrong
tries 'the right server' localhost word
check 'a server with a certificate of a private authority works' same "$(< "$work/end")" worked
check 'over TLS' has "$(< "$work/noted")" 'SSL enabled'
unset HEMLOCK_TRUSTSTORE_PATHS
export HEMLOCK_MIGRATE_FROM_TLS_TRUST_STORE_FILE=$work/authority
tries 'a file of its own' localhost word
check 'so does a file with the authority for this database alone' same "$(< "$work/end")" worked
unset HEMLOCK_MIGRATE_FROM_TLS_TRUST_STORE_FILE HEMLOCK_MIGRATE_FROM_TLS_MODE

echo 'A copy that is killed while it writes users'
psql -c "ALTER SYSTEM SET ssl = off" -c "SELECT pg_reload_conf()" > /dev/null
sleep 1
for target in "$(at 127.0.0.1 other)" "sqlite:$work/hemlock.sqlite"; do
    # Everything of each user, so that a mix of two copies would show.
    question="SELECT id, username, first_name, modified_at FROM user_account ORDER BY id"
    if [[ "$target" == sqlite* ]]; then
        kind=SQLite
        state() { sqlite3 "$work/hemlock.sqlite" "$question" | sha256sum; }
    else
        kind=PostgreSQL
        state() { docker exec "$name" psql -qtA -U postgres other -c "$question" | sha256sum; }
    fi
    works "$kind: the first copy" "$target" "$(at 127.0.0.1 postgres)"
    psql -c "UPDATE user_entity SET first_name = 'After $kind'"
    old=$(state)
    HEMLOCK_DB_URL=$target HEMLOCK_MIGRATE_FROM_URL=$(at 127.0.0.1 postgres) target/hemlock migrate > "$work/log" 2>&1 &
    own=$!
    for _ in $(seq 3000); do if grep -q "^.* 20000 of $crowd users" "$work/log" || ! kill -0 "$own" 2> /dev/null; then break; fi; sleep 0.02; done
    kill -9 "$own"
    wait "$own" 2> /dev/null || true
    check "$kind: it was killed among the users" lacks "$(< "$work/log")" 'copied the realm'
    check "$kind: it had written some" has "$(< "$work/log")" "20000 of $crowd users"
    sleep 1
    check "$kind: the realm is as it was" same "$(state)" "$old"
    works "$kind: the next run finishes" "$target" "$(at 127.0.0.1 postgres)"
    check "$kind: and brings what is new" lacks "$(state)" "$old"
done

echo "$passed checks passed, $failed failed"
[ "$failed" = 0 ]
