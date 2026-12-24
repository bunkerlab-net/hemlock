#!/bin/sh
# Sets up and runs the OpenLDAP that test-graft.sh needs, inside an Alpine container.
set -eu
apk add --quiet --no-progress openldap openldap-back-mdb openldap-overlay-ppolicy openssl > /dev/null
mkdir /srv/db
cd /srv

# A certificate authority and a server certificate that is valid for `localhost` only.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=Graft test CA" \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" \
    -keyout ca.key -out ca.pem
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" \
    -keyout server.key -out server.csr
printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:localhost' > server.ext
openssl x509 -req -days 2 -in server.csr -CA ca.pem -CAkey ca.key \
    -set_serial 2 -extfile server.ext -out server.pem

# `bind_anon_cred` accepts a name with an empty password as an anonymous login, as many servers do.
# The service account gets at most 50 entries for each search, but any number of pages.
# Unused connections end after one second, so the tests meet connections that the server dropped.
cat > slapd.conf << 'EOF'
include /etc/openldap/schema/core.schema
include /etc/openldap/schema/cosine.schema
include /etc/openldap/schema/inetorgperson.schema
modulepath /usr/lib/openldap
moduleload back_mdb
moduleload ppolicy
pidfile /srv/slapd.pid
allow bind_anon_cred
idletimeout 1
TLSCACertificateFile /srv/ca.pem
TLSCertificateFile /srv/server.pem
TLSCertificateKeyFile /srv/server.key
TLSProtocolMin 3.4
database mdb
suffix "dc=example,dc=org"
rootdn "cn=root,dc=example,dc=org"
directory /srv/db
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
} > seed.ldif

slapadd -q -f slapd.conf -l seed.ldif
exec slapd -d 0 -f slapd.conf -h "ldap:/// ldaps:///"
