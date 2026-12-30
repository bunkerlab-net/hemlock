#!/usr/bin/env bash
# Makes certificate authorities, certificates of people and lists of revoked ones, to try logins with a certificate.
#
# Usage: scripts/pki.sh FOLDER [ADDRESS]
#
#   ADDRESS  Where the lists and the OCSP responder will be. It goes into the certificates. Lists are at
#            ADDRESS/lists/NAME.crl and the responder is at ADDRESS/ocsp.
#
# FOLDER gets NAME.crt and NAME.key for each certificate, NAME.der64 with its bare base64, trust.crt with the root,
# chain.crt with the authority that signs people, and lists/. Two authorities have the same names as ours and other keys.
set -euo pipefail

folder=${1:?"usage: scripts/pki.sh FOLDER [ADDRESS]"}
address=${2:-http://127.0.0.1:1}
mkdir -p "$folder/lists"
cd "$folder"

# settings AUTHORITY: what `openssl ca` needs to know about it.
settings() {
    printf '%s\n' '[ca]' 'default_ca = own' '[own]' "database = $1.d/index" "serial = $1.d/serial" "crlnumber = $1.d/number" "new_certs_dir = $1.d" \
        "certificate = $1.crt" "private_key = $1.key" 'default_md = sha256' 'policy = any' 'unique_subject = no' 'preserve = yes' 'email_in_dn = yes' \
        'copy_extensions = none' 'crl_extensions = list' '[list]' 'authorityKeyIdentifier = keyid' '[any]' 'countryName = optional' 'organizationName = optional' \
        'organizationalUnitName = optional' 'commonName = optional' 'emailAddress = optional' 'serialNumber = optional' 'domainComponent = optional'
}

# keep AUTHORITY: starts its books.
keep() {
    mkdir -p "$1.d"
    : > "$1.d/index"
    echo 1001 > "$1.d/serial"
    echo 01 > "$1.d/number"
    settings "$1" > "$1.d/settings"
}

# sign NAME SUBJECT AUTHORITY EXTENSIONS [START] [END] [DIGEST]
sign() {
    printf '%s\n' '[more]' "$4" > "$1.extensions"
    openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -utf8 -keyout "$1.key" -subj "$2" -out "$1.request" 2> /dev/null
    openssl ca -batch -notext -utf8 -preserveDN -config "$3.d/settings" -extfile "$1.extensions" -extensions more -startdate "${5:-20260101000000Z}" -enddate "${6:-20991231235959Z}" \
        -md "${7:-sha256}" -in "$1.request" -out "$1.crt" 2> "$1.log" || { sed 's/^/pki: /' "$1.log" >&2; return 1; }
    openssl x509 -in "$1.crt" -outform DER | base64 -w 0 > "$1.der64"
    rm "$1.extensions" "$1.request" "$1.log"
}

# root NAME SUBJECT [DIGEST] [KEY]
root() {
    local key=(ec -pkeyopt ec_paramgen_curve:P-256)
    if [ $# -gt 3 ]; then key=("$4"); fi
    openssl req -x509 -newkey "${key[@]}" "-${3:-sha256}" -nodes -utf8 -keyout "$1.key" -subj "$2" -days 26000 \
        -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign' -out "$1.crt" 2> /dev/null
    openssl x509 -in "$1.crt" -outform DER | base64 -w 0 > "$1.der64"
    keep "$1"
}

# list NAME AUTHORITY [LAST] [NEXT] [DIGEST]: what the authority has revoked so far.
list() {
    local dates=(-crldays 20000)
    if [ $# -gt 2 ]; then dates=(-crl_lastupdate "$3" -crl_nextupdate "$4"); fi
    openssl ca -batch -config "$2.d/settings" -md "${5:-sha256}" -gencrl "${dates[@]}" -out "lists/$1.txt" 2> /dev/null
    openssl crl -in "lists/$1.txt" -outform DER -out "lists/$1.crl"
}

authority=$'basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid'
purpose=$'keyUsage=critical,digitalSignature\nextendedKeyUsage=clientAuth\ncertificatePolicies=1.2.3.4,1.2.3.5'
places="crlDistributionPoints=URI:$address/lists/issuing.crl"$'\n'"authorityInfoAccess=OCSP;URI:$address/ocsp"
# names EMAIL UPN
names() { echo "subjectAltName=email:$1,otherName:1.3.6.1.4.1.311.20.2.3;UTF8:$2"; }

for own in '' twin-; do
    root "${own}root" '/C=DE/O=Clinic/CN=Clinic Root'
    sign "${own}issuing" '/C=DE/O=Clinic/CN=Clinic Issuing' "${own}root" "$authority"
    keep "${own}issuing"
done
cp root.crt trust.crt
cp issuing.crt chain.crt

sign ann '/C=DE/O=Clinic/OU=Ward 1/CN=ann/emailAddress=ann@clinic.test' issuing "$purpose"$'\n'"$places"$'\n'"$(names ann@clinic.test ann@upn.test)"
sign bob '/C=DE/O=Clinic/OU=Ward 1/CN=bob/emailAddress=bob@clinic.test' issuing "$purpose"$'\n'"$places"$'\n'"$(names bob@clinic.test bob@upn.test)"
# Somebody else with the names of ann.
sign twin '/C=DE/O=Clinic/OU=Ward 1/CN=ann/emailAddress=ann@clinic.test' twin-issuing "$purpose"$'\n'"$(names ann@clinic.test ann@upn.test)"
sign late '/C=DE/O=Clinic/CN=ann' issuing "$purpose" 20250101000000Z 20250201000000Z
sign early '/C=DE/O=Clinic/CN=ann' issuing "$purpose" 20980101000000Z 20990101000000Z
sign shared '/C=DE/O=Clinic/CN=shared' issuing "$(names shared@clinic.test nobody@upn.test)"
# Somebody who chose an organization that looks like the name of ann.
sign sly '/C=DE/CN=eve/O=x, CN=ann' issuing "$purpose"
# Who answers in the name of the authority.
sign answers '/C=DE/O=Clinic/CN=Clinic Answers' issuing 'extendedKeyUsage=OCSPSigning'
sign bare '/C=DE/O=Clinic/CN=bare' issuing 'basicConstraints=CA:FALSE'
sign joint '/C=DE/O=Clinic "West" \+ East/OU=Jörg \\ Söhne/CN=joint+serialNumber=A7/DC=clinic' issuing 'subjectAltName=email:joint@clinic.test'
sign odd '/C=DE/O=Clinic/CN=ann' issuing "$purpose"$'\n1.2.3.4.5.6=critical,ASN1:NULL'
sign weak '/C=DE/O=Clinic/CN=ann' issuing "$purpose" 20260101000000Z 20991231235959Z sha1
# Below an authority that its own authority does not allow, and below a person.
sign deeper '/C=DE/O=Clinic/CN=Clinic Deeper' issuing "$authority"
keep deeper
sign deep '/C=DE/O=Clinic/CN=ann' deeper "$purpose"
keep ann
sign forged '/C=DE/O=Clinic/CN=bob' ann "$purpose"
# An old root that signed itself with SHA-1, as many had it before 2015, and SHA-256 below it. Then an authority whose own
# certificate has such a signature, and somebody else with the name of the root.
root old-root '/C=DE/O=Clinic/CN=Clinic Old Root' sha1 rsa:2048
root old-twin-root '/C=DE/O=Clinic/CN=Clinic Old Root' sha1 rsa:2048
sign old-issuing '/C=DE/O=Clinic/CN=Clinic Old Issuing' old-root "$authority"
keep old-issuing
sign old-ann '/C=DE/O=Clinic/CN=ann' old-issuing "$purpose"$'\n'"$(names ann@clinic.test ann@upn.test)"
sign soft-issuing '/C=DE/O=Clinic/CN=Clinic Soft Issuing' old-root "$authority" 20260101000000Z 20991231235959Z sha1
keep soft-issuing
sign soft-ann '/C=DE/O=Clinic/CN=ann' soft-issuing "$purpose"$'\n'"$(names ann@clinic.test ann@upn.test)"

list empty issuing
openssl ca -batch -config issuing.d/settings -revoke bob.crt -crl_reason keyCompromise 2> /dev/null
list issuing issuing
list old issuing 20250101000000Z 20250201000000Z
list twin twin-issuing
list soft old-issuing 20260101000000Z 20990101000000Z sha1
