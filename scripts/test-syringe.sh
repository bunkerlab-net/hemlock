#!/bin/sh
# Sends mails to a real server, Mailpit, and reads them back: in clear text, with STARTTLS and with TLS,
# each with a login. The mails around a login are among them, and their links are opened. Needs Docker and OpenSSL.
#
# MAILPIT_CONTAINER names a sleeping container of Mailpit to use, as CI does. Without it, the script
# starts one and removes it again. Arguments go to `blood test`.
set -eu
cd "$(dirname "$0")/.."

container="${MAILPIT_CONTAINER:-}"
work="$(mktemp -d)"
own=
cleanup() {
    rm -rf "$work"
    if [ -n "$own" ]; then docker rm --force "$own" > /dev/null 2>&1 || true; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# A certificate authority and a server certificate that is valid for `localhost` only.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=Syringe test CA" \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" \
    -keyout "$work/ca.secret" -out "$work/ca.cert" 2> /dev/null
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=localhost" \
    -CA "$work/ca.cert" -CAkey "$work/ca.secret" -addext "basicConstraints=critical,CA:FALSE" \
    -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=serverAuth" \
    -addext "subjectAltName=DNS:localhost" -keyout "$work/server.secret" -out "$work/server.cert" 2> /dev/null
chmod 644 "$work/server.secret"

if [ -z "$container" ]; then
    # The container's own time limit removes it if this script is killed.
    own="$(docker run --detach --rm --init --memory 256m --no-healthcheck --entrypoint sleep \
        --publish 127.0.0.1::1025 --publish 127.0.0.1::1465 --publish 127.0.0.1::8025 --publish 127.0.0.1::8465 \
        docker.io/axllent/mailpit:v1.35.1 900)"
    container="$own"
fi
docker cp --quiet "$work/server.cert" "$container:/server.cert"
docker cp --quiet "$work/server.secret" "$container:/server.secret"
# One server takes clear text and STARTTLS, and the other one only TLS.
docker exec --detach --env "MP_SMTP_AUTH=mailer:p@ss+w/rd=" "$container" /mailpit --smtp 0.0.0.0:1025 --listen 0.0.0.0:8025 \
    --smtp-tls-cert /server.cert --smtp-tls-key /server.secret --smtp-auth-allow-insecure --smtp-strict-rfc-headers --smtp-disable-rdns
docker exec --detach --env "MP_SMTP_AUTH=mailer:p@ss+w/rd=" "$container" /mailpit --smtp 0.0.0.0:1465 --listen 0.0.0.0:8465 \
    --smtp-tls-cert /server.cert --smtp-tls-key /server.secret --smtp-require-tls --smtp-strict-rfc-headers --smtp-disable-rdns

# A container of CI also listens on IPv6, which is a second line.
port() { docker port "$container" "$1/tcp" | sed -n '1s/.*://p'; }

tries=0
until curl --silent --fail --output /dev/null "http://127.0.0.1:$(port 8025)/readyz" && curl --silent --fail --output /dev/null "http://127.0.0.1:$(port 8465)/readyz"; do
    tries=$((tries + 1))
    if [ "$tries" -gt 60 ]; then
        echo "Mailpit did not start" >&2
        exit 1
    fi
    sleep 0.5
done

HEMLOCK_TEST_SMTP_PORT="$(port 1025)"
HEMLOCK_TEST_SMTPS_PORT="$(port 1465)"
HEMLOCK_TEST_SMTP_INBOX="http://127.0.0.1:$(port 8025)"
HEMLOCK_TEST_SMTPS_INBOX="http://127.0.0.1:$(port 8465)"
HEMLOCK_TEST_SMTP_CA="$work/ca.cert"
# Blood would otherwise repeat the verdict of a run without a server.
BLOOD_NO_VERDICT_CACHE=1
export HEMLOCK_TEST_SMTP_PORT HEMLOCK_TEST_SMTPS_PORT HEMLOCK_TEST_SMTP_INBOX HEMLOCK_TEST_SMTPS_INBOX HEMLOCK_TEST_SMTP_CA BLOOD_NO_VERDICT_CACHE
echo "Testing on Mailpit, ports $HEMLOCK_TEST_SMTP_PORT and $HEMLOCK_TEST_SMTPS_PORT"

# The scripted servers of the other tests run with `blood test`.
timeout 600 blood test packages/syringe packages/heart -k Mailpit "$@"
