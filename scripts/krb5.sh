#!/bin/sh
# Sets up and runs the MIT Kerberos server that test-valve.sh needs. It needs no rights and writes only
# to the folder that it gets.
#
# Usage: krb5.sh FOLDER PORT ADDRESS
set -eu
umask 077
dir="$1"
port="$2"
address="$3"

cat > "$dir/krb5.conf" << EOF
[libdefaults]
default_realm = EXAMPLE.ORG
dns_lookup_kdc = false
dns_canonicalize_hostname = false
rdns = false
forwardable = true
udp_preference_limit = 1
[realms]
EXAMPLE.ORG = {
    kdc = $address:$port
}
SALES.EXAMPLE.ORG = {
    kdc = $address:$port
}
[domain_realm]
.example.org = EXAMPLE.ORG
EOF

realm() {
    cat << EOF
$1 = {
    database_name = $dir/$1.db
    key_stash_file = $dir/$1.stash
    acl_file = $dir/none.acl
    max_life = 10h
    max_renewable_life = 7d
    supported_enctypes = aes256-cts:normal aes128-cts:normal
}
EOF
}
{
    echo "[kdcdefaults]"
    echo 'kdc_listen = ""'
    echo "kdc_tcp_listen = $address:$port"
    echo "[realms]"
    realm EXAMPLE.ORG
    realm SALES.EXAMPLE.ORG
    echo "[logging]"
    echo "kdc = FILE:$dir/kdc.log"
} > "$dir/kdc.conf"

export KRB5_CONFIG="$dir/krb5.conf" KRB5_KDC_PROFILE="$dir/kdc.conf"
for realm in EXAMPLE.ORG SALES.EXAMPLE.ORG; do
    kdb5_util create -s -r "$realm" -P "master of $realm" > /dev/null
done

kadmin.local -r EXAMPLE.ORG > /dev/null << EOF
add_principal +requires_preauth -pw secret john
add_principal -requires_preauth -pw secret lax
add_principal +requires_preauth -pw "pässwörd 😀" umlaut
add_principal +requires_preauth -pw secret -e aes256-cts:special salty
add_principal +requires_preauth -pw secret -e aes128-cts:normal small
add_principal +requires_preauth -pw secret -e aes128-sha2:normal modern
add_principal +requires_preauth -pw secret -e aes256-sha2:normal largest
add_principal +requires_preauth -pw secret -pwexpire yesterday stale
add_principal +requires_preauth +needchange -pw secret fresh
add_principal +requires_preauth -pw secret -expire yesterday former
add_principal +requires_preauth -allow_tix -pw secret disabled
add_policy -maxfailure 2 strict
add_principal +requires_preauth -policy strict -pw secret clumsy
add_principal +requires_preauth -pw secret john/admin
add_principal -randkey HTTP/www.example.org
add_principal -randkey -e aes128-cts:normal HTTP/small.example.org
add_principal -randkey -e aes128-sha2:normal HTTP/modern.example.org
add_principal -randkey -e aes256-sha2:normal HTTP/largest.example.org
add_principal -randkey HTTP/unknown.example.org
add_principal -pw trust -e aes256-cts:normal krbtgt/EXAMPLE.ORG@SALES.EXAMPLE.ORG
ktadd -norandkey -k $dir/keytab HTTP/www.example.org
ktadd -norandkey -k $dir/keytab HTTP/small.example.org
ktadd -norandkey -k $dir/keytab HTTP/modern.example.org
ktadd -norandkey -k $dir/keytab HTTP/largest.example.org
EOF
kadmin.local -r SALES.EXAMPLE.ORG > /dev/null << EOF
add_principal +requires_preauth -pw secret mary
add_principal -pw trust -e aes256-cts:normal krbtgt/EXAMPLE.ORG@SALES.EXAMPLE.ORG
EOF
exec krb5kdc -n -r EXAMPLE.ORG -r SALES.EXAMPLE.ORG
