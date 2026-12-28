#!/bin/sh
# Runs the OpenLDAP that directory.sh needs, inside a container of vegardit/openldap: COUNT people with the
# password `pw-UID`, twenty groups in which everybody is once, and a few people with awkward names.
#
# Usage: openldap-people.sh COUNT [PORT]
set -eu
count="$1"
port="${2:-389}"
mkdir -p /srv/db
cd /srv

cat > slapd.conf << 'EOF'
include /etc/ldap/schema/core.schema
include /etc/ldap/schema/cosine.schema
include /etc/ldap/schema/inetorgperson.schema
modulepath /usr/lib/ldap
moduleload back_mdb
pidfile /srv/slapd.pid
allow bind_anon_cred
database mdb
maxsize 1073741824
suffix "dc=example,dc=org"
rootdn "cn=root,dc=example,dc=org"
directory /srv/db
index objectClass,uid,mail,entryUUID,member eq
index createTimestamp,modifyTimestamp eq
limits dn.exact="cn=service,dc=example,dc=org" size=unlimited time=unlimited
access to attrs=userPassword by dn.exact="cn=service,dc=example,dc=org" manage by anonymous auth by * none
access to * by dn.exact="cn=service,dc=example,dc=org" manage by * read
EOF

awk -v count="$count" 'BEGIN {
    base = "dc=example,dc=org"
    print "dn: " base "\nobjectClass: dcObject\nobjectClass: organization\ndc: example\no: Example\n"
    print "dn: cn=service," base "\nobjectClass: organizationalRole\nobjectClass: simpleSecurityObject\ncn: service\nuserPassword: service-password\n"
    print "dn: ou=people," base "\nobjectClass: organizationalUnit\nou: people\n"
    print "dn: ou=groups," base "\nobjectClass: organizationalUnit\nou: groups\n"
    for (i = 1; i <= count; i++)
        printf "dn: uid=user%d,ou=people,%s\nobjectClass: inetOrgPerson\nuid: user%d\ncn: User %d\ngivenName: User\nsn: Number %d\nmail: user%d@example.org\nuserPassword: pw-user%d\n\n", i, base, i, i, i, i, i
    split("a*b (paren) back\\slash x,y", names, " ")
    for (i = 1; i in names; i++) {
        rdn = names[i]
        gsub(/\\/, "\\5c", rdn); gsub(/,/, "\\2c", rdn)
        plain = names[i]
        printf "dn: uid=%s,ou=people,%s\nobjectClass: inetOrgPerson\nuid: %s\ncn: %s\ngivenName: Very\nsn: Odd\nmail: odd%d@example.org\nuserPassword: pw-odd%d\n\n", rdn, base, plain, plain, i, i
    }
    for (g = 0; g < 20; g++) {
        printf "dn: cn=group%d,ou=groups,%s\nobjectClass: groupOfNames\ncn: group%d\n", g, base, g
        for (i = g + 1; i <= count; i += 20) printf "member: uid=user%d,ou=people,%s\n", i, base
        print ""
    }
}' > seed.ldif

slapadd -q -f slapd.conf -l seed.ldif
exec slapd -d 0 -f slapd.conf -h "ldap://:$port/"
