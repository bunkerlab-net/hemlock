#!/bin/sh
# Runs the LDAP client against OpenLDAP in a container that exists only for this run: over plain
# LDAP, StartTLS and LDAPS, and once against a frozen server. Needs Docker and OpenSSL.
set -eu
cd "$(dirname "$0")/.."

image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
name="hemlock-graft-test-$$"
work="$(mktemp -d)"
cleanup() {
    # A paused container cannot be removed on every Docker version.
    docker unpause "$name" > /dev/null 2>&1 || true
    docker rm --force --volumes "$name" > /dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# A certificate authority and a server certificate that is valid for `localhost` only.
certificates() {
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=Graft test CA" \
        -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" \
        -keyout "$work/ca.key" -out "$work/ca.pem"
    openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" \
        -keyout "$work/server.key" -out "$work/server.csr"
    printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
        'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:localhost' > "$work/server.ext"
    openssl x509 -req -days 2 -in "$work/server.csr" -CA "$work/ca.pem" -CAkey "$work/ca.key" \
        -set_serial 2 -extfile "$work/server.ext" -out "$work/server.pem"
}
certificates > "$work/openssl.log" 2>&1 || { cat "$work/openssl.log" >&2; exit 1; }

# `bind_anon_cred` accepts a name with an empty password as an anonymous login, as many servers do.
# The service account gets at most 50 entries for each search, but any number of pages.
# Unused connections end after one second, so the tests meet connections that the server dropped.
cat > "$work/slapd.conf" << 'EOF'
include /etc/ldap/schema/core.schema
include /etc/ldap/schema/cosine.schema
include /etc/ldap/schema/inetorgperson.schema
modulepath /usr/lib/ldap
moduleload back_mdb
moduleload ppolicy
pidfile /tmp/slapd.pid
allow bind_anon_cred
idletimeout 1
TLSCACertificateFile /graft/ca.pem
TLSCertificateFile /graft/server.pem
TLSCertificateKeyFile /graft/server.key
TLSProtocolMin 3.4
database mdb
suffix "dc=example,dc=org"
rootdn "cn=root,dc=example,dc=org"
directory /tmp/db
index objectClass,uid eq
limits dn.exact="cn=service,dc=example,dc=org" size.soft=50 size.hard=50 size.pr=50 size.prtotal=unlimited
access to attrs=userPassword by dn.exact="cn=service,dc=example,dc=org" manage by anonymous auth by * none
access to * by dn.exact="cn=service,dc=example,dc=org" manage by * read
overlay ppolicy
ppolicy_use_lockout
EOF

{
    cat << 'EOF'
dn: dc=example,dc=org
objectClass: dcObject
objectClass: organization
dc: example
o: Example

dn: cn=service,dc=example,dc=org
objectClass: organizationalRole
objectClass: simpleSecurityObject
cn: service
userPassword: service-password

dn: cn=strict,dc=example,dc=org
objectClass: device
objectClass: pwdPolicy
cn: strict
pwdAttribute: userPassword
pwdMustChange: TRUE
pwdLockout: TRUE
pwdMaxFailure: 2

dn: ou=elsewhere,dc=example,dc=org
objectClass: referral
objectClass: extensibleObject
ou: elsewhere
ref: ldap://other.example/ou=elsewhere,dc=example,dc=org

dn: ou=crowd,dc=example,dc=org
objectClass: organizationalUnit
ou: crowd
EOF
    for i in $(seq 120); do
        printf '\ndn: uid=user%s,ou=crowd,dc=example,dc=org\nobjectClass: inetOrgPerson\nuid: user%s\ncn: User %s\nsn: %s\n' \
            "$i" "$i" "$i" "$i"
    done
} > "$work/seed.ldif"

cat > "$work/start.sh" << 'EOF'
set -e
mkdir /tmp/db
slapadd -q -f /graft/slapd.conf -l /graft/seed.ldif
exec slapd -d 0 -f /graft/slapd.conf -h "ldap:/// ldaps:///"
EOF
chmod -R a+rX "$work"

# The container's own time limit removes it if this script is killed.
docker run --detach --rm --name "$name" --publish 127.0.0.1::389 --publish 127.0.0.1::636 \
    --volume "$work:/graft:ro" --entrypoint timeout "$image" 900 sh /graft/start.sh > /dev/null

tries=0
until docker exec "$name" ldapsearch -x -H ldap://127.0.0.1 -b dc=example,dc=org -s base > /dev/null 2>&1; do
    tries=$((tries + 1))
    if [ "$tries" -gt 60 ]; then
        echo "OpenLDAP did not start" >&2
        docker logs "$name" >&2 || true
        exit 1
    fi
    sleep 0.5
done

HEMLOCK_TEST_LDAP_PORT="$(docker port "$name" 389/tcp | sed 's/.*://')"
HEMLOCK_TEST_LDAPS_PORT="$(docker port "$name" 636/tcp | sed 's/.*://')"
HEMLOCK_TEST_LDAP_CA="$work/ca.pem"
# Blood would otherwise repeat the verdict of a run without a server.
BLOOD_NO_VERDICT_CACHE=1
export HEMLOCK_TEST_LDAP_PORT HEMLOCK_TEST_LDAPS_PORT HEMLOCK_TEST_LDAP_CA BLOOD_NO_VERDICT_CACHE
echo "Testing on OpenLDAP 2.6.10, ports $HEMLOCK_TEST_LDAP_PORT and $HEMLOCK_TEST_LDAPS_PORT"

timeout 300 blood test crates/graft "$@"

# The kernel still accepts connections for a paused server, but nobody answers them.
docker pause "$name" > /dev/null
HEMLOCK_TEST_LDAP_FROZEN=1 timeout 120 blood test crates/graft -k "frozen OpenLDAP"
