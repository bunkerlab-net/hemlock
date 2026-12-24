#!/usr/bin/env bash
# Records how Keycloak 26.8.4 treats passwords, one-time codes and recovery codes, for the tests of
# `antigen`. Run it again when the reference version changes, and read the difference. Needs Docker,
# curl, jq, OpenSSL and zbarimg.
#
# It writes these files to packages/antigen/testdata:
#
#   kinds.json      The password policies that the server offers
#   policies.json   Policy texts, and what the realm stored
#   rules.json      Passwords under each policy
#   history.json    Changes of a password under the rules about old ones
#   requests.json   Users created with every form of credentials
#   devices.json    Logins with one-time codes, by their distance from the current one
#   apps.json       The authenticator apps that fit a policy
#   setups.json     What the pages show that set up a device
#   stored.json     Credentials as an export has them, with their passwords
#   accepted.json   Logins with credentials that Hemlock made
#   list.bloom      A password list that Keycloak prepared
#
# The secrets in these files were made for this and protect nothing.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=$PWD/packages/antigen/testdata
name="hemlock-record-antigen-$$"
work=$(mktemp -d)
mkdir -p "$out"

remove_server() {
    docker rm --force "$name" "$name-export" > /dev/null 2>&1 || true
    docker volume rm "$name" > /dev/null 2>&1 || true
}
cleanup() {
    remove_server
    rm -r "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# start_server [OPTION...]. The container's own time limit removes it if this script is killed.
start_server() {
    docker run --detach --name "$name" --memory 1g --publish 127.0.0.1::8080 --volume "$name:/opt/keycloak/data" \
        --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
        --entrypoint timeout "$image" 1500 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false "$@" > /dev/null
    url="http://$(docker port "$name" 8080)"
    local tries=0
    until curl --fail --silent --max-time 2 --output /dev/null "$url/realms/master"; do
        tries=$((tries + 1))
        if [ "$tries" -gt 180 ]; then
            docker logs --tail 30 "$name" >&2
            exit 1
        fi
        sleep 1
    done
}

# export_users FILE REALM [OPTION...]. The server has to stop first, because it locks its database.
export_users() {
    local file=$1 from=$2
    shift 2
    docker stop "$name" > /dev/null
    docker run --name "$name-export" --memory 1g --volume "$name:/opt/keycloak/data" --entrypoint timeout "$image" \
        300 /opt/keycloak/bin/kc.sh export --db=dev-file --realm "$from" --dir /opt/keycloak/data/export --users realm_file "$@" > "$work/export.log" 2>&1 ||
        { tail -n 30 "$work/export.log" >&2; exit 1; }
    docker cp "$name-export:/opt/keycloak/data/export/$from-realm.json" "$work/export.json" > /dev/null
    jq --compact-output '.users[] | {username, credentials}' "$work/export.json" > "$file"
    remove_server
}

new_token() {
    token=$(curl --fail --silent --show-error "$url/realms/master/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
}

# send METHOD URL [BODY] [TYPE]. Sets `status` and `answer`.
send() {
    printf '%s' "${3:-}" > "$work/request"
    status=$(curl --silent --show-error --globoff --request "$1" "$2" --output "$work/answer" --write-out '%{http_code}' \
        --header "Authorization: Bearer $token" --header "Accept: application/json" \
        ${3:+--header "Content-Type: ${4:-application/json}" --data-binary "@$work/request"})
    answer=$(tr -d '\0' < "$work/answer")
}

# admin METHOD PATH [JSON], for what the tests do not repeat. It has to succeed.
admin() {
    send "$1" "$url/admin/realms/$realm$2" "${3:-}"
    case $status in 2*) ;; *) echo "$realm: $1 $2 gave $status: $answer" >&2; exit 1 ;; esac
}

# log DO WHO BODY. Writes a step with the last answer.
log() {
    printf '%s' "$answer" | jq --compact-output . > "$work/shown" 2> /dev/null || printf '%s' "$answer" | jq --raw-input --slurp . > "$work/shown"
    printf '%s' "${3:-null}" > "$work/body"
    jq --null-input --compact-output --arg step "$1" --arg who "$2" --argjson status "$status" --slurpfile body "$work/body" --slurpfile answer "$work/shown" \
        '{do: $step, who: $who, body: $body[0], status: $status, answer: $answer[0]} | with_entries(select(.value != null and .value != ""))' >> "$work/steps"
}

# finish FILE. One step on each line.
finish() {
    jq --slurp --raw-output '"[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' "$work/steps" > "$out/$1.json"
    echo "$1: $(wc -l < "$work/steps") steps"
}

declare -A ids

# begin REALM SETTINGS
begin() {
    realm=$1
    ids=()
    : > "$work/steps"
    new_token
    send POST "$url/admin/realms" "$(jq --compact-output --arg realm "$realm" '. + {realm: $realm, enabled: true}' <<< "$2")"
    [ "$status" = 201 ] || { echo "$realm: $answer" >&2; exit 1; }
    admin PUT /authentication/required-actions/VERIFY_PROFILE '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
    admin POST /clients '{"clientId":"app","publicClient":true,"directAccessGrantsEnabled":true,"redirectUris":["http://localhost/*"]}'
}

text() { jq --null-input --compact-output --arg text "$1" '$text'; }
to_hex() { od -An -v -tx1 | tr -d ' \n'; }
from_hex() {
    local i
    # shellcheck disable=SC2059
    for ((i = 0; i < ${#1}; i += 2)); do printf "\\x${1:i:2}"; done
}
encoded() { jq --null-input --raw-output --arg text "$1" '$text | @uri'; }

create() {
    send POST "$url/admin/realms/$realm/users" "$1"
    if [ "$status" = 201 ]; then
        local created=$answer who
        who=$(jq --raw-output .username <<< "$1")
        send GET "$url/admin/realms/$realm/users?exact=true&username=$(encoded "$who")"
        ids[$who]=$(jq --raw-output '.[0].id' <<< "$answer")
        status=201
        answer=$created
    fi
}
set_policy() { admin PUT "" "$(jq --null-input --compact-output --arg policy "$1" '{passwordPolicy: $policy}')"; }

# reset WHO PASSWORD-AS-JSON [TEMPORARY]
reset() {
    local body
    body=$(jq --null-input --compact-output --argjson value "$2" --argjson temporary "${3:-null}" '{type: "password", value: $value, temporary: $temporary} | with_entries(select(.value != null))')
    send PUT "$url/admin/realms/$realm/users/${ids[$1]}/reset-password" "$body"
    log reset "$1" "$body"
}

# What the admin API shows, without what differs in each run.
shown='map((if (.createdDate // 0) > 1700000000000 then .createdDate = "now" else . end) | if (.id // "" | test("^fixed-")) then . else .id = "made" end)'
credentials() {
    send GET "$url/admin/realms/$realm/users/${ids[$1]}/credentials"
    answer=$(jq --compact-output "$shown" <<< "$answer")
    log credentials "$1"
}
actions() {
    send GET "$url/admin/realms/$realm/users/${ids[$1]}"
    answer=$(jq --compact-output '.requiredActions | sort' <<< "$answer")
    log actions "$1"
}

# login WHO PASSWORD [CODE]. Sets `status` and `answer`.
login() {
    status=$(curl --silent --show-error --output "$work/answer" --write-out '%{http_code}' "$url/realms/$realm/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=app --data-urlencode "username=$1" --data-urlencode "password=$2" ${3:+--data-urlencode "totp=$3"})
    answer=$(jq --compact-output '{error, error_description} | with_entries(select(.value != null))' "$work/answer")
}

# hashed PASSWORD ITERATIONS. A password as `credentialData` and `secretData`, made with OpenSSL.
hashed() {
    local salt=000102030405060708090a0b0c0d0e0f value
    value=$(openssl kdf -keylen 64 -kdfopt digest:SHA512 -kdfopt "pass:$1" -kdfopt "hexsalt:$salt" -kdfopt "iter:$2" -binary PBKDF2 | base64 --wrap 0)
    jq --null-input --compact-output --arg value "$value" --arg salt "$(from_hex "$salt" | base64)" --argjson iterations "$2" \
        '{type: "password", credentialData: ({hashIterations: $iterations, algorithm: "pbkdf2-sha512"} | tojson), secretData: ({value: $value, salt: $salt} | tojson)}'
}

# code SECRET DIGEST DIGITS COUNTER. A one-time code, by RFC 4226.
code() {
    local mac at number
    mac=$(from_hex "$(printf '%016x' "$4")" | openssl dgst "-$2" -mac HMAC -macopt "hexkey:$(printf '%s' "$1" | to_hex)" | sed 's/.*= //')
    at=$((16#${mac: -1} * 2))
    number=$((16#${mac:at:8} & 0x7fffffff))
    printf "%0$3d" "$((number % 10 ** $3))"
}

# steady PERIOD. Waits until the current step has at least 12 seconds left. Sets `step`.
steady() {
    while [ "$(($1 - $(date +%s) % $1))" -lt 12 ]; do sleep 1; done
    step=$(($(date +%s) / $1))
}

# ---------------------------------------------------------------- the browser

fetch() {
    # A login that worked ends at the client, where nobody answers, and leaves an empty page.
    : > "$work/page"
    curl --silent --show-error --globoff --location --max-redirs 12 --cookie "$work/jar" --cookie-jar "$work/jar" --header 'Accept-Language: en' --output "$work/page" "$@" 2> /dev/null || true
}
form_action() { grep -o 'action="[^"]*"' "$work/page" | sed -n -e '1s/^action="//' -e '1s/"$//' -e '1s/&amp;/\&/g' -e 1p; }
hidden() { tr '\n' ' ' < "$work/page" | grep -o "<input[^>]*name=\"$1\"[^>]*>" | sed -e 's/.*value="//' -e 's/".*//'; }
# plain ID. The text of the element.
plain() { tr '\n' ' ' < "$work/page" | grep -o "id=\"$1\"[^>]*>[^<]*" | sed -e 's/.*>//'; }
problems() { tr '\n' ' ' < "$work/page" | { grep -o 'id="input-error[^"]*"[^>]*>[^<]*' || true; } | sed -e 's/.*> *//' -e 's/ *$//' | jq --raw-input . | jq --slurp --compact-output .; }
# open_page WHO PASSWORD
open_page() {
    : > "$work/jar"
    fetch "$url/realms/$realm/protocol/openid-connect/auth?client_id=app&response_type=code&redirect_uri=http%3A%2F%2Flocalhost%2Fcb&scope=openid"
    fetch "$(form_action)" --data-urlencode "username=$1" --data-urlencode "password=$2"
}

# ---------------------------------------------------------------- password lists

printf 'password\nSecret123\r\n\nПАРОЛЬ\nİstanbul\nlast' > "$work/list.txt"
start_server
docker exec "$name" mkdir -p /opt/keycloak/data/password-blacklists
docker cp "$work/list.txt" "$name:/opt/keycloak/data/password-blacklists/list.txt" > /dev/null
docker exec "$name" /opt/keycloak/bin/kc.sh tools build-password-denylist /opt/keycloak/data/password-blacklists/list.txt \
    -o /opt/keycloak/data/password-blacklists/list.bloom > /dev/null
docker cp "$name:/opt/keycloak/data/password-blacklists/list.bloom" "$out/list.bloom" > /dev/null

# ---------------------------------------------------------------- policies

new_token
send GET "$url/admin/serverinfo"
jq '[.passwordPolicies[]] | sort_by(.id)' <<< "$answer" > "$out/kinds.json"

begin policies '{}'
while read -r own; do
    send PUT "$url/admin/realms/$realm" "$(jq --compact-output '{passwordPolicy: .}' <<< "$own")"
    said=$status
    reason=$answer
    send GET "$url/admin/realms/$realm"
    answer=$(jq --null-input --compact-output --arg reason "$reason" --argjson realm "$answer" '{reason: ($reason | fromjson? // $reason), stored: $realm.passwordPolicy}')
    status=$said
    log policy "" "$own"
done << 'END'
"length"
"length()"
"length(8)"
"length(8) and digits(2)"
" length(8)  and  digits(2) "
"length(8)and digits(2)"
"length(8) and length(9) and digits(1)"
"length(8) and digits(1) and length(9)"
"nope(1)"
"nope"
"LENGTH(8)"
"length(x)"
"maxLength(x)"
"lowerCase(x)"
"digits(x)"
"forceExpiredPasswordChange(x)"
"length(-1)"
"length(+8)"
"length(٣)"
"length(99999999999)"
"length( 8)"
"length(8"
"length("
"length(8))"
"length (8)"
"length(8) AND digits(1)"
"notUsername"
"notUsername(undefined)"
"notUsername()"
"notEmail( )"
"regexPattern"
"regexPattern()"
"regexPattern( )"
"regexPattern([)"
"regexPattern([a-z]+)"
"regexPattern((a|b){2})"
"regexPattern(a and b)"
"hashAlgorithm"
"hashAlgorithm()"
"hashAlgorithm(md5)"
"hashAlgorithm(pbkdf2)"
"hashIterations"
"hashIterations(0)"
"hashIterations(-5)"
"hashIterations(-1)"
"hashIterations(5) and hashAlgorithm(argon2)"
"passwordBlacklist"
"passwordBlacklist()"
"passwordBlacklist(nope.txt)"
"passwordBlacklist(a/b)"
"passwordBlacklist(list.txt)"
"passwordBlacklist( list.txt )"
"passwordBlacklist(list.bloom)"
"passwordHistory and passwordAge and forceExpiredPasswordChange and maxAuthAge and recoveryCodesWarningThreshold"
"passwordHistory(-1) and passwordAge(0) and maxAuthAge(-3) and recoveryCodesWarningThreshold(-2)"
" and length(8)"
"length(8) and "
"length(8) and  and digits(1)"
"   "
""
END
finish policies

rules=$(cat << 'END'
[
{"policy":"length(3)","passwords":["ab","abc"," ab","éé","😀a","😀",""," ","   "]},
{"policy":"length","passwords":["1234567","12345678"]},
{"policy":"length(1000)","passwords":["a"]},
{"policy":"maxLength(3)","passwords":["abcd","abc","😀ab"]},
{"policy":"digits(2)","passwords":["a1","a12","a１２","٣٤","𝟏𝟐","²³","ⅷⅷ"]},
{"policy":"lowerCase(2)","passwords":["A","aa","ßé","ªº","ⅷⅷ","ǅǅ","𝐚𝐚","ﬁﬁ","名前"]},
{"policy":"upperCase(2)","passwords":["a","AA","ÉÜ","ⅧⅧ","ǅǅ","𝐀𝐀","ⒶⒶ"]},
{"policy":"specialChars(2)","passwords":["ab","!!","😀","𝐀","𐀀","  ","é名","²³","ⅷⅷ","_-","a\u0301\u0301","\t\n"]},
{"policy":"digits(0) and lowerCase(-1)","passwords":["!"]},
{"policy":"notUsername","username":"ann.straße","passwords":["ann.straße","ANN.STRAßE","ann.STRASSE","xann.straße"]},
{"policy":"notUsername","username":"σίσυφος","passwords":["ΣΊΣΥΦΟΣ","σίσυφοσ","ΣΊΣΥΦΟς"]},
{"policy":"notUsername","username":"kelvin.ist","passwords":["\u212aelvin.ist","KELVIN.İST","kelvin.ıst"]},
{"policy":"notContainsUsername","username":"cat.σας","passwords":["xCAT.ΣΑΣx","CAT.ΣΑΣ","cat.σα","cat"]},
{"policy":"notEmail","email":"dan@example.org","passwords":["DAN@example.org","dan@example.org ","dan"]},
{"policy":"notEmail","passwords":["x"]},
{"policy":"regexPattern([a-z]+\\d)","passwords":["abc1","abc","xabc1x","1"]},
{"policy":"regexPattern((?=.*[A-Z]).{3,5})","passwords":["abA","abc","ABCDEF"]},
{"policy":"passwordBlacklist(list.txt)","passwords":["password","PASSWORD","secret123","пароль","last","İSTANBUL","i\u0307stanbul","istanbul","password ","fine"]},
{"policy":"passwordBlacklist","passwords":["password"]},
{"policy":"upperCase(1) and length(5) and digits(1)","passwords":["a","A","Abcde","Abcd1"]},
{"policy":"digits(1) and length(5) and upperCase(1)","passwords":["a","a1","abcd1"]},
{"policy":"hashIterations(0)","passwords":["a"]},
{"policy":"hashIterations(-5) and hashAlgorithm(pbkdf2-sha256)","passwords":["a"]},
{"policy":"hashIterations(101)","passwords":["a"]}
]
END
)
begin rules '{}'
# Without the validators of the user profile, so that a username can have letters of any script.
admin PUT /users/profile '{"attributes":[{"name":"username"},{"name":"email"}]}'
while read -r own; do
    set_policy "$(jq --raw-output .policy <<< "$own")"
    status=204
    answer=
    log policy "" "$(jq --compact-output .policy <<< "$own")"
    who=$(jq --raw-output --arg other "user$(wc -l < "$work/steps")" '.username // $other' <<< "$own")
    body=$(jq --compact-output --arg who "$who" '{username: $who, email, enabled: true} | with_entries(select(.value != null))' <<< "$own")
    [ -n "${ids[$who]:-}" ] || create "$body"
    log create "$who" "$body"
    while read -r password; do reset "$who" "$password"; done < <(jq --compact-output '.passwords[]' <<< "$own")
done < <(jq --compact-output '.[]' <<< "$rules")
finish rules

# ---------------------------------------------------------------- old passwords

begin history '{}'
day=86400000
now=$(($(date +%s) * 1000))
# try_all POLICY WHO PASSWORD... Each change is followed by what is stored.
try_all() {
    local policy=$1 who=$2 password
    shift 2
    set_policy "$policy"
    status=204
    answer=
    log policy "" "$(text "$policy")"
    if [ -z "${ids[$who]:-}" ]; then
        create "$(jq --null-input --compact-output --arg who "$who" '{username: $who, enabled: true}')"
        log create "$who" "$(jq --null-input --compact-output --arg who "$who" '{username: $who, enabled: true}')"
    fi
    for password in "$@"; do
        reset "$who" "$(text "$password")"
        credentials "$who"
    done
}
try_all "" ann a b a a
try_all "passwordHistory(3)" bob a a b a c a d a b c
try_all "passwordHistory(2)" bob c x
try_all "" bob y y
try_all "passwordHistory(1)" cat a a b a
try_all "passwordHistory(0)" dan a a b a
try_all "passwordHistory(-1)" eve a a
try_all "passwordAge(0)" fay a a b a
try_all "passwordAge(1)" gus a a b a c a b
try_all "passwordAge(-1)" hal a a b
try_all "passwordAge(1) and passwordHistory(2)" ivy a b c a
try_all "passwordHistory(2) and passwordAge(1)" ivy a b
# A password with a date long ago, which moves to the history with that date.
set_policy "passwordAge(5)"
status=204
answer=
log policy "" '"passwordAge(5)"'
body=$(jq --null-input --compact-output --argjson own "$(hashed old 1)" --argjson at "$((now - 9 * day))" '{username: "jan", enabled: true, credentials: [$own + {createdDate: $at, userLabel: "mine"}]}')
create "$body"
log create jan "$(jq --compact-output '.credentials[0].createdDate = -9' <<< "$body")"
reset jan '"old"'
reset jan '"a"'
credentials jan
reset jan '"old"'
credentials jan
reset jan '"a"' true
reset jan '"b"' true
actions jan
reset jan '"c"'
actions jan
finish history

# ---------------------------------------------------------------- credentials in requests

begin requests '{"passwordPolicy":"length(3)"}'
old=$(hashed old 1)
otp='{"type":"otp","secretData":"{\"value\":\"12345678901234567890\"}","credentialData":"{\"subType\":\"totp\",\"digits\":6,\"counter\":0,\"period\":30,\"algorithm\":\"HmacSHA1\"}"}'
number=0
while read -r own; do
    number=$((number + 1))
    who="user$number"
    body=$(jq --compact-output --arg who "$who" '{username: $who, enabled: true, credentials: .}' <<< "$own")
    create "$body"
    log create "$who" "$body"
    [ "$status" = 201 ] || continue
    credentials "$who"
    actions "$who"
    login "$who" old
    log login "$who" '"old"'
    login "$who" plain
    log login "$who" '"plain"'
done < <(jq --null-input --compact-output --argjson old "$old" --argjson otp "$otp" '
    ($old | {type, algorithm: (.credentialData | fromjson | .algorithm), hashIterations: 1, hashedSaltedValue: (.secretData | fromjson | .value), salt: (.secretData | fromjson | .salt)}) as $ancient |
    [{type: "password", value: "plain"}],
    [{value: "plain"}],
    [{type: "password", value: "plain", temporary: true}],
    [{value: "plain", temporary: true}],
    [{type: "password", value: "pl"}],
    [{type: "otp", value: "plain"}],
    [{type: "password", value: ""}],
    [{type: "password"}],
    [{}],
    [$old],
    [$old + {id: "fixed-1", userLabel: "My password", createdDate: 1600000000000, priority: 77}],
    [$old + {temporary: true}],
    [$old, {type: "password", value: "plain"}],
    [{type: "password", value: "plain"}, $old],
    [{type: "password", value: "plain", userLabel: "Named", id: "fixed-2", createdDate: 1600000000000}],
    [$old + {type: "password-history"}, {type: "password", value: "plain"}],
    [$ancient],
    [$ancient + {algorithm: "nope"}],
    [$old + {credentialData: "{\"hashIterations\":1,\"algorithm\":\"nope\",\"additionalParameters\":{}}"}],
    [$old + {credentialData: "x"}],
    [$old + {credentialData: "{}", secretData: "{}"}],
    [$otp],
    [$otp + {type: "totp"}],
    [$otp + {userLabel: "phone"}, $otp + {userLabel: "tablet"}],
    [$otp + {userLabel: "phone"}, $otp + {userLabel: " PHONE"}],
    [$otp, $otp],
    [{type: "totp", hashedSaltedValue: "12345678901234567890", digits: 6, period: 30, counter: 0, algorithm: "HmacSHA1"}],
    [{type: "hotp", hashedSaltedValue: "12345678901234567890", digits: 8, period: 0, counter: 7, algorithm: "HmacSHA256"}],
    [{type: "recovery-authn-codes", userLabel: "Recovery codes", secretData: "{\"codes\":[{\"number\":1,\"encodedHashedValue\":\"YQ==\"}]}", credentialData: "{\"hashIterations\":1,\"algorithm\":\"RS512\",\"totalCodes\":12,\"remainingCodes\":1}"}],
    [{type: "recovery-authn-codes", secretData: "{\"codes\":[]}", credentialData: "{\"totalCodes\":1,\"remainingCodes\":0}"}, {type: "recovery-authn-codes", secretData: "{\"codes\":[]}", credentialData: "{\"totalCodes\":2,\"remainingCodes\":0}"}],
    [{type: "webauthn", userLabel: "key", secretData: "{}", credentialData: "{\"aaguid\":\"00000000-0000-0000-0000-000000000000\",\"credentialId\":\"AA\",\"counter\":0,\"credentialPublicKey\":\"AA\",\"transports\":[]}"}],
    [{type: "kerberos", secretData: "{}", credentialData: "{}"}],
    [{secretData: "{}", credentialData: "{}"}]')

# Changes of one credential.
body=$(jq --null-input --compact-output --argjson old "$old" --argjson otp "$otp" '{username: "zoe", enabled: true, credentials: [$old + {id: "fixed-a"}, $otp + {id: "fixed-b", userLabel: "one"}, $otp + {id: "fixed-c", userLabel: "two"}]}')
create "$body"
log create zoe "$body"
# change METHOD PATH [TEXT]
change() {
    send "$1" "$url/admin/realms/$realm/users/${ids[zoe]}/credentials/$2" "${3:-}" text/plain
    log "$1" "$2" "$(text "${3:-}")"
}
change PUT fixed-b/userLabel "Zoe's phone"
change PUT fixed-b/userLabel " "
change PUT fixed-b/userLabel TWO
change PUT nope/userLabel x
credentials zoe
change POST fixed-c/moveToFirst
credentials zoe
change POST fixed-c/moveAfter/fixed-a
credentials zoe
change POST fixed-c/moveAfter/nope
change POST fixed-c/moveAfter/fixed-c
change POST nope/moveToFirst
credentials zoe
change DELETE nope
change DELETE fixed-c
credentials zoe
send PUT "$url/admin/realms/$realm/users/${ids[zoe]}" "$(jq --compact-output '{credentials: [.credentials[0], {type: "password", value: "pl"}]}' <<< "$body")"
log update zoe "$(jq --compact-output '{credentials: [.credentials[0], {type: "password", value: "pl"}]}' <<< "$body")"
send PUT "$url/admin/realms/$realm/users/${ids[zoe]}" "$(jq --compact-output '{credentials: [.credentials[0], {type: "password", value: "plain"}]}' <<< "$body")"
log update zoe "$(jq --compact-output '{credentials: [.credentials[0], {type: "password", value: "plain"}]}' <<< "$body")"
credentials zoe
login zoe plain
log login zoe '"plain"'
finish requests

# ---------------------------------------------------------------- one-time codes

begin devices '{}'
number=0
# device POLICY DATA SECRET STEP... Logs in a new user with one device, with the codes at these
# distances from the current step or counter.
device() {
    local policy=$1 data=$2 secret=$3 key=$3 who digest digits period base body offset
    shift 3
    number=$((number + 1))
    who="user$number"
    admin PUT "" "$policy"
    status=204
    answer=
    log policy "" "$policy"
    # `12345678901234567890` in base32, and the same with habits that people have.
    case $(jq --raw-output '.secretEncoding // ""' <<< "$data") in BASE32 | base32) key=12345678901234567890 ;; esac
    body=$(jq --null-input --compact-output --arg who "$who" --argjson old "$old" --arg data "$data" --arg secret "$(jq --null-input --compact-output --arg secret "$secret" '{value: $secret}')" \
        '{username: $who, enabled: true, credentials: [$old, {type: "otp", credentialData: $data, secretData: $secret}]}')
    create "$body"
    log create "$who" "$body"
    digest=$(jq --raw-output '.algorithm | ascii_downcase | ltrimstr("hmac")' <<< "$data")
    digits=$(jq --raw-output .digits <<< "$data")
    if [ "$(jq --raw-output .subType <<< "$data")" = totp ]; then
        period=$(jq --raw-output .period <<< "$data")
        steady "$period"
        base=$step
    else
        base=$(jq --raw-output .counter <<< "$data")
    fi
    for offset in "$@"; do
        login "$who" old "$(code "$key" "$digest" "$digits" $((base + offset)))"
        log code "$who" "$offset"
    done
}
totp='{"otpPolicyType":"totp","otpPolicyAlgorithm":"HmacSHA1","otpPolicyInitialCounter":0,"otpPolicyDigits":6,"otpPolicyLookAheadWindow":1,"otpPolicyPeriod":30,"otpPolicyCodeReusable":false}'
hotp=$(jq --compact-output '.otpPolicyType = "hotp"' <<< "$totp")
usual='{"subType":"totp","digits":6,"counter":0,"period":30,"algorithm":"HmacSHA1"}'
counted='{"subType":"hotp","digits":6,"counter":5,"period":30,"algorithm":"HmacSHA1"}'
raw=12345678901234567890
device "$totp" "$usual" $raw 0 0
device "$totp" "$usual" $raw -2 2 -1 1 0 -1 1
device "$(jq --compact-output '.otpPolicyCodeReusable = true' <<< "$totp")" "$usual" $raw 0 0 1 1
device "$(jq --compact-output '.otpPolicyLookAheadWindow = 0' <<< "$totp")" "$usual" $raw -1 1 0
device "$(jq --compact-output '.otpPolicyLookAheadWindow = 3' <<< "$totp")" "$usual" $raw -4 4 -3 3
device "$totp" "$(jq --compact-output '.digits = 8 | .algorithm = "HmacSHA256"' <<< "$usual")" $raw 0 0
device "$totp" "$(jq --compact-output '.digits = 8 | .algorithm = "HmacSHA512" | .period = 60' <<< "$usual")" $raw 1 1
device "$totp" "$(jq --compact-output '.digits = 7' <<< "$usual")" $raw 0
device "$totp" "$(jq --compact-output '.secretEncoding = "BASE32"' <<< "$usual")" GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ 0
device "$totp" "$(jq --compact-output '.secretEncoding = "base32"' <<< "$usual")" "gezd gnbv-gy3t qojq gezd gnbv gy3t qojq" 0
device "$hotp" "$usual" "gÉheim" 0
device "$hotp" "$counted" $raw 0 0 -1 2 1 3 5
device "$(jq --compact-output '.otpPolicyLookAheadWindow = 3' <<< "$hotp")" "$counted" $raw 3 2 9 7
finish devices

begin apps '{}'
for kind in totp hotp; do for algorithm in HmacSHA1 HmacSHA256 HmacSHA512; do for digits in 6 8; do for period in 30 60; do
    admin PUT "" "$(jq --compact-output --arg kind $kind --arg algorithm $algorithm --argjson digits $digits --argjson period $period \
        '.otpPolicyType = $kind | .otpPolicyAlgorithm = $algorithm | .otpPolicyDigits = $digits | .otpPolicyPeriod = $period' <<< "$totp")"
    admin GET ""
    jq --compact-output '{policy: with_entries(select(.key | startswith("otpPolicy"))), apps: .otpSupportedApplications}' <<< "$answer" >> "$work/steps"
done; done; done; done
finish apps

begin setups '{"passwordPolicy":"hashAlgorithm(pbkdf2-sha512) and hashIterations(1)"}'
admin PUT /users/profile '{"attributes":[{"name":"username"},{"name":"email"},{"name":"firstName"},{"name":"lastName"}]}'
# set_up POLICY DISPLAY-NAME WHO LABEL
set_up() {
    local secret uri digest digits counter
    admin PUT "" "$(jq --compact-output --arg display "$2" '.displayName = $display' <<< "$1")"
    [ -n "${ids[$3]:-}" ] || create "$(jq --null-input --compact-output --arg who "$3" '{username: $who, email: "\($who | gsub("[^a-z]"; ""))@example.org", firstName: "A", lastName: "B", enabled: true, credentials: [{type: "password", value: "pw"}]}')"
    admin PUT "/users/${ids[$3]}" '{"requiredActions":["CONFIGURE_TOTP"]}'
    open_page "$3" pw
    # A second device has to pass the first one before.
    if ! grep -q totpSecret "$work/page"; then
        fetch "$(form_action)" --data-urlencode "otp=$(code "$first" sha1 6 $(($(date +%s) / 30 + 1)))"
    fi
    secret=$(hidden totpSecret)
    first=${first:-$secret}
    tr '\n' ' ' < "$work/page" | sed -e 's/.*id="kc-totp-secret-qr-code" src="data:image\/png;base64, *//' -e 's/".*//' | base64 --decode > "$work/code.png"
    uri=$(zbarimg --quiet --raw "$work/code.png")
    digest=$(jq --raw-output '.otpPolicyAlgorithm | ascii_downcase | ltrimstr("hmac")' <<< "$1")
    digits=$(jq --raw-output .otpPolicyDigits <<< "$1")
    if [ "$(jq --raw-output .otpPolicyType <<< "$1")" = totp ]; then
        steady "$(jq --raw-output .otpPolicyPeriod <<< "$1")"
        counter=$step
    else
        counter=$(jq --raw-output .otpPolicyInitialCounter <<< "$1")
    fi
    local answers=()
    fetch "$(form_action)" --data-urlencode "totpSecret=$secret" --data-urlencode "userLabel=$4" --data totp=
    answers+=("$(problems)")
    fetch "$(form_action)" --data-urlencode "totpSecret=$secret" --data-urlencode "userLabel=$4" --data totp=000
    answers+=("$(problems)")
    fetch "$(form_action)" --data-urlencode "totpSecret=$secret" --data-urlencode "userLabel=$4" --data "totp=$(code "$secret" "$digest" "$digits" "$counter")"
    answers+=("$(problems)")
    jq --null-input --compact-output --argjson policy "$1" --arg display "$2" --arg who "$3" --arg label "$4" --arg secret "$secret" --arg uri "$uri" --argjson empty "${answers[0]}" --argjson wrong "${answers[1]}" --argjson right "${answers[2]}" \
        '{policy: $policy, display: $display, who: $who, label: $label, secret: $secret, uri: $uri, empty: $empty, wrong: $wrong, right: $right}' >> "$work/steps"
}
first=
set_up "$totp" "" ann phone
login ann pw "$(code "$first" sha1 6 "$step")"
jq --null-input --compact-output --argjson status "$status" '{again: $status}' >> "$work/steps"
# From here on, one code has to pass the first device more than once.
lenient=$(jq --compact-output '.otpPolicyCodeReusable = true' <<< "$totp")
set_up "$lenient" "" ann ""
set_up "$lenient" "" ann PHONE
set_up "$lenient" "" ann tablet
first=
set_up "$(jq --compact-output '.otpPolicyDigits = 8 | .otpPolicyAlgorithm = "HmacSHA256" | .otpPolicyInitialCounter = 5' <<< "$hotp")" "My: Realm & Co/é*~" "bob o'neil+x@example.org" ""
first=
set_up "$(jq --compact-output '.otpPolicyPeriod = 60 | .otpPolicyAlgorithm = "HmacSHA512"' <<< "$totp")" "<b>Garden</b>" cat "Cat's"
finish setups

# Recovery codes, from the page that makes them to the first one used.
admin GET /authentication/flows/browser/executions
admin PUT /authentication/flows/browser/executions "$(jq --compact-output '.[] | select(.providerId == "auth-recovery-authn-code-form") | .requirement = "ALTERNATIVE"' <<< "$answer")"
create '{"username":"rec","email":"rec@example.org","firstName":"A","lastName":"B","enabled":true,"requiredActions":["CONFIGURE_RECOVERY_AUTHN_CODES"],"credentials":[{"type":"password","value":"pw"}]}'
open_page rec pw
codes=$(hidden generatedRecoveryAuthnCodes)
fetch "$(form_action)" --data-urlencode "generatedRecoveryAuthnCodes=$codes" --data-urlencode "generatedAt=$(hidden generatedAt)" --data-urlencode "userLabel=$(hidden userLabel)"
create '{"username":"used","email":"used@example.org","firstName":"A","lastName":"B","enabled":true,"requiredActions":["CONFIGURE_RECOVERY_AUTHN_CODES"],"credentials":[{"type":"password","value":"pw"}]}'
open_page used pw
spent=$(hidden generatedRecoveryAuthnCodes)
fetch "$(form_action)" --data-urlencode "generatedRecoveryAuthnCodes=$spent" --data-urlencode "generatedAt=$(hidden generatedAt)" --data-urlencode "userLabel=$(hidden userLabel)"
open_page used pw
one=${spent%%,*}
fetch "$(form_action)" --data-urlencode "recoveryCodeInput=${one:0:4}-${one:4:4}-${one:8:4}"

# Passwords under every kind of hash.
while read -r own; do
    set_policy "$(jq --raw-output '.[0]' <<< "$own")"
    create "$(jq --compact-output '{username: .[1], enabled: true, credentials: [{type: "password", value: .[2]}]}' <<< "$own")"
    [ "$status" = 201 ] || { echo "$own: $answer" >&2; exit 1; }
done << 'END'
["","argon2","correct horse"]
["hashIterations(2)","argon2-2","pässwörd 😀"]
["hashIterations(101)","argon2-101","x"]
["hashAlgorithm(pbkdf2)","pbkdf2","correct horse"]
["hashAlgorithm(pbkdf2-sha256)","pbkdf2-sha256","correct horse"]
["hashAlgorithm(pbkdf2-sha512)","pbkdf2-sha512","correct horse"]
["hashAlgorithm(pbkdf2-sha256) and hashIterations(3)","pbkdf2-sha256-3","pässwörd 😀"]
["hashAlgorithm(pbkdf2) and hashIterations(3)","pbkdf2-3","pässwörd 😀"]
["hashAlgorithm(pbkdf2-sha512) and hashIterations(3)","pbkdf2-sha512-3","0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890"]
["hashAlgorithm(pbkdf2-sha512) and hashIterations(1) and passwordHistory(3)","history","one"]
END
reset history '"two"' > /dev/null

# ---------------------------------------------------------------- credentials that Hemlock made

HEMLOCK_ANTIGEN_OFFER="$work/offer.json" BLOOD_NO_VERDICT_CACHE=1 blood test packages/antigen -k "makes credentials that Keycloak accepts" > /dev/null
new_token
send POST "$url/admin/realms" "$(jq --compact-output .realm "$work/offer.json")"
[ "$status" = 201 ] || { echo "offer: $answer" >&2; exit 1; }
kept=$realm
realm=offer
: > "$work/steps"
while read -r own; do
    who=$(jq --raw-output .username <<< "$own")
    password=$(jq --raw-output .password <<< "$own")
    login "$who" "wrong$password"
    before=$status
    if [ "$(jq 'has("secret")' <<< "$own")" = true ]; then
        counter=$(jq --raw-output '.counter // -1' <<< "$own")
        if [ "$counter" -lt 0 ]; then
            steady "$(jq --raw-output .period <<< "$own")"
            counter=$step
        fi
        login "$who" "$password" "$(code "$(jq --raw-output .secret <<< "$own")" "$(jq --raw-output .digest <<< "$own")" "$(jq --raw-output .digits <<< "$own")" "$counter")"
    else
        login "$who" "$password"
    fi
    jq --null-input --compact-output --arg who "$who" --argjson wrong "$before" --argjson right "$status" '{who: $who, wrong: $wrong, right: $right}' >> "$work/steps"
done < <(jq --compact-output '.logins[]' "$work/offer.json")
finish accepted

realm=$kept
export_users "$work/first" "$realm"

# record_argon2 NAME OPTION... Another server, whose Argon2 has other settings.
record_argon2() {
    local who=$1
    shift
    start_server "$@"
    begin others '{}'
    create "$(jq --null-input --compact-output --arg who "$who" '{username: $who, enabled: true, credentials: [{type: "password", value: "correct horse"}]}')"
    export_users "$work/$who" others "$@"
}
hashing=--spi-password-hashing--argon2
record_argon2 argon2-i $hashing--type=i $hashing--version=1.0 $hashing--memory=512 $hashing--iterations=3 $hashing--parallelism=2 $hashing--hash-length=24
record_argon2 argon2-d $hashing--type=d $hashing--parallelism=3 $hashing--memory=1024 $hashing--hash-length=80
record_argon2 argon2-id-10 $hashing--version=1.0

# Each user with the password, and with the recovery codes where there are any.
jq --slurp --raw-output --arg codes "$codes" --arg spent "$spent" '
    {"argon2-2": "pässwörd 😀", "argon2-101": "x", "pbkdf2-sha256-3": "pässwörd 😀", "pbkdf2-3": "pässwörd 😀", history: "two",
     "pbkdf2-sha512-3": ("0123456789" * 15 + "0"), rec: "pw", used: "pw", ann: "pw", cat: "pw", "bob o'"'"'neil+x@example.org": "pw"} as $passwords |
    [.[] | . + {password: ($passwords[.username] // "correct horse")} | if .username == "rec" then .codes = ($codes | split(",")) elif .username == "used" then .codes = ($spent | split(",")) else . end] |
    "[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' \
    "$work/first" "$work/argon2-i" "$work/argon2-d" "$work/argon2-id-10" > "$out/stored.json"
echo "Recorded credentials in $out"
