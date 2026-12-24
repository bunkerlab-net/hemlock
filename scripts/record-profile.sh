#!/usr/bin/env bash
# Records how Keycloak 26.8.4 checks, stores and finds users, for the tests of `phenotype`. Run it
# again when the reference version changes, and read the difference. Needs Docker, curl and jq.
#
# It writes one file for each scenario to packages/phenotype/testdata. A scenario is a realm and the
# steps that were taken in it, each with what Keycloak answered. Ids are replaced by `id-` and the
# username at that time. The tests take the same steps and compare the answers.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=$PWD/packages/phenotype/testdata
name="hemlock-record-profile-$$"
work=$(mktemp -d)

cleanup() {
    docker rm --force --volumes "$name" > /dev/null 2>&1 || true
    rm -r "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The container's own time limit removes it if this script is killed.
docker run --detach --rm --name "$name" --memory 1g --publish 127.0.0.1::8080 \
    --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
    --entrypoint timeout "$image" 1500 /opt/keycloak/bin/kc.sh start --db=dev-file --http-enabled=true --hostname-strict=false > /dev/null
url="http://$(docker port "$name" 8080)"
tries=0
until curl --fail --silent --max-time 2 --output /dev/null "$url/realms/master"; do
    tries=$((tries + 1))
    if [ "$tries" -gt 180 ]; then
        docker logs --tail 30 "$name" >&2
        exit 1
    fi
    sleep 1
done

new_token() {
    token=$(curl --fail --silent --show-error "$url/realms/master/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
}

# send METHOD URL [JSON] [TOKEN]. Sets `status` and `answer`.
send() {
    printf '%s' "${3:-}" > "$work/request.json"
    status=$(curl --silent --show-error --globoff --request "$1" "$2" --output "$work/answer" --write-out '%{http_code}' \
        --header "Authorization: Bearer ${4:-$token}" --header "Accept: application/json" \
        ${3:+--header "Content-Type: application/json" --data-binary "@$work/request.json"})
    answer=$(tr -d '\0' < "$work/answer")
}

# admin METHOD PATH [JSON], for what the tests do not repeat. It has to succeed.
admin() {
    send "$1" "$url/admin/realms/$realm$2" "${3:-}"
    case $status in 2*) ;; *) echo "$scenario: $1 $2 gave $status: $answer" >&2; exit 1 ;; esac
}

declare -A ids tokens

# log DO WHO REQUEST. Writes a step with the last answer. WHO is a username or a query.
log() {
    local sedding=() who
    for who in "${!ids[@]}"; do sedding+=(-e "s/${ids[$who]}/id-$who/g"); done
    printf '%s' "$answer" | jq --compact-output 'walk(if type == "object" then del(.createdTimestamp) else . end)' > "$work/shown" 2> /dev/null ||
        printf '%s' "$answer" | jq --raw-input --slurp . > "$work/shown"
    printf '%s' "${3:-null}" > "$work/request.json"
    # A body that is no JSON is kept as text.
    jq . "$work/request.json" > /dev/null 2>&1 || printf '%s' "$3" | jq --raw-input --slurp . > "$work/request.json"
    jq --null-input --compact-output --arg step "$1" --arg who "$2" --argjson status "$status" --slurpfile body "$work/request.json" --slurpfile answer "$work/shown" \
        '{do: $step, who: $who, body: $body[0], status: $status, answer: $answer[0]} | with_entries(select(.value != null and .value != ""))' |
        sed "${sedding[@]}" -e 's/x^//' >> "$work/steps"
}

# begin SCENARIO REALM
begin() {
    scenario=$1
    settings=$2
    ids=()
    tokens=()
    : > "$work/steps"
    new_token
    send POST "$url/admin/realms" "$(jq --compact-output --arg realm "$scenario" '. + {realm: $realm, enabled: true, accessTokenLifespan: 3600}' <<< "$settings")"
    realm=$scenario
    # Its page would interrupt every login. The tests of the page itself turn on what they need.
    admin PUT /authentication/required-actions/VERIFY_PROFILE '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
}

finish() {
    jq --slurp --argjson realm "$settings" '{realm: $realm, steps: .}' "$work/steps" |
        jq --compact-output '"{\"realm\":" + (.realm | tojson) + ",\"steps\":[", (.steps | to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]}"' |
        jq --raw-output . > "$out/$scenario.json"
    echo "$scenario: $(wc -l < "$work/steps") steps"
}

document() { send PUT "$url/admin/realms/$realm/users/profile" "$1"; log document "" "$1"; }
show_document() { send GET "$url/admin/realms/$realm/users/profile"; log show-document ""; }
metadata() { send GET "$url/admin/realms/$realm/users/profile/metadata"; log metadata ""; }

create() {
    send POST "$url/admin/realms/$realm/users" "$1"
    if [ "$status" = 201 ]; then
        local id
        # The newest user is the one with this username, or with this email address where that is the same.
        id=$(jq --raw-output '(.username // .email // "") | ascii_downcase' <<< "$1")
        local body=$1 found
        send GET "$url/admin/realms/$realm/users?max=1000&enabled=$(jq --raw-output '.enabled // false' <<< "$1")"
        found=$(jq --raw-output --arg name "$id" --arg mail "$(jq --raw-output '(.email // "") | ascii_downcase' <<< "$1")" \
            '[.[] | select((.username | ascii_downcase) == $name or (.username | ascii_downcase) == $mail)][0] | "\(.username) \(.id)"' <<< "$answer")
        ids[${found% *}]=${found##* }
        status=201
        answer=null
        log create "" "$body"
    else
        log create "" "$1"
    fi
}
update() { send PUT "$url/admin/realms/$realm/users/${ids[$1]}" "$2"; log update "$1" "$2"; }
show() { send GET "$url/admin/realms/$realm/users/${ids[$1]}?userProfileMetadata=true"; log show "$1"; }
unmanaged() { send GET "$url/admin/realms/$realm/users/${ids[$1]}/unmanagedAttributes"; log unmanaged "$1"; }
list() { send GET "$url/admin/realms/$realm/users?$1"; log list "$1"; }
count() { send GET "$url/admin/realms/$realm/users/count?$1"; log count "$1"; }
found() { list "$1&briefRepresentation=true"; count "$1"; }
change_realm() { send PUT "$url/admin/realms/$realm" "$1"; log realm "" "$1"; }

# action ALIAS ENABLED [DEFAULT]
action() {
    send GET "$url/admin/realms/$realm/authentication/required-actions/$1"
    local body
    body=$(jq --compact-output --argjson on "$2" --argjson default "${3:-false}" '.enabled = $on | .defaultAction = $default' <<< "$answer")
    send PUT "$url/admin/realms/$realm/authentication/required-actions/$1" "$body"
    log action "$1" "$body"
}

# A client for logins, with scopes that the document can name.
app() {
    admin POST /client-scopes '{"name":"garden","protocol":"openid-connect"}'
    admin POST /clients '{"clientId":"app","publicClient":true,"directAccessGrantsEnabled":true,"redirectUris":["http://localhost/*"]}'
    local client scope
    admin GET "/clients?clientId=app"
    client=$(jq --raw-output '.[0].id' <<< "$answer")
    admin GET /client-scopes
    scope=$(jq --raw-output '.[] | select(.name == "garden") | .id' <<< "$answer")
    admin PUT "/clients/$client/optional-client-scopes/$scope"
}

# account USERNAME [JSON]. Without a body it shows the user.
account() {
    if [ -z "${tokens[$1]:-}" ]; then
        tokens[$1]=$(curl --silent "$url/realms/$realm/protocol/openid-connect/token" --data grant_type=password --data client_id=app \
            --data scope=openid --data-urlencode "username=$1" --data password=pw | jq --raw-output .access_token)
    fi
    if [ -n "${2:-}" ]; then
        send POST "$url/realms/$realm/account" "$2" "${tokens[$1]}"
        log account "$1" "$2"
    else
        send GET "$url/realms/$realm/account" "" "${tokens[$1]}"
        log show-account "$1"
    fi
}

# ---------------------------------------------------------------- validators

# Each case becomes one attribute for each value, so that one request tests them all.
cases=$(cat << 'END'
[
{"id":"length","config":{"min":3,"max":5},"values":["ab","abc","abcde","abcdef","  ab  ","  abc  ","","   ","😀😀","😀😀😀","éé","\u00a0ab\u00a0","\u2003ab"]},
{"id":"length","config":{"min":"3"},"values":["ab","abc"," a "]},
{"id":"length","config":{"max":"3"},"values":["abcd","abc"," abc "]},
{"id":"length","config":{"min":3,"max":5,"trim-disabled":true},"values":["  a  ","  ab  ","abc"]},
{"id":"length","config":{"min":3,"max":5,"trim-disabled":"true"},"values":["  a  ","ab "]},
{"id":"length","config":{"min":3.9,"max":"5"},"values":["ab","abc","abcdef"]},
{"id":"length","config":{"min":-1,"max":2},"values":["a","abc"]},
{"id":"integer","config":{},"values":["1","-1","+1","1.0","1e3","abc"," 1","1 ","","9223372036854775807","9223372036854775808","-9223372036854775808","٣","१२","0x10","1_000","00012","-","+"]},
{"id":"integer","config":{"min":"2","max":"10"},"values":["1","2","10","11","x"]},
{"id":"integer","config":{"min":2},"values":["1","2"]},
{"id":"integer","config":{"max":2},"values":["3","2"]},
{"id":"double","config":{},"values":["1","-1.5","1e3","1E-3","NaN","Infinity","-Infinity","1d","1f",".5","5.","abc","1,5"," 1 ","","1e999","++1","e1"]},
{"id":"double","config":{"min":"1.5","max":"2.5"},"values":["1.4","1.5","2.5","2.6","NaN","Infinity"]},
{"id":"double","config":{"min":0.1},"values":["0.09","0.1","1e-300"]},
{"id":"double","config":{"max":1e10},"values":["10000000001","1e10"]},
{"id":"uri","config":{},"values":["http://example.org","https://example.org/a?b=c#d","ftp://example.org","example.org","//example.org","/path","http:","http://","http:///x","mailto:a@b","http://exa mple.org","http://[::1]/","http://[::1","http://example.org/%zz","http://example.org/%41","http://é.org/","http://example.org:99999/","http://example.org:abc/","","urn:a:b","HTTP://example.org","http://a_b.org","javascript:alert(1)","http://example.org/<script>","http://user@host/","http://ex.org/a|b","http://\\x","1http://a","http://a\u0001b"]},
{"id":"uri","config":{"allowedSchemes":["ftp","urn"]},"values":["http://example.org","ftp://example.org","urn:a:b","URN:a:b"]},
{"id":"uri","config":{"allowFragment":false},"values":["http://example.org#x","ftp://example.org#x","http://example.org"]},
{"id":"uri","config":{"allowFragment":"false","requireValidUrl":"false","allowedSchemes":["urn"]},"values":["urn:x#y","urn:x","relative","http://a"]},
{"id":"uri","config":{"requireValidUrl":false},"values":["example","http:abc"]},
{"id":"email","config":{},"values":["a@b","a@b.org","a.b@c.org",".a@b.org","a.@b.org","a..b@c.org","\"a b\"@c.org","\"a\\\"b\"@c.org","a@b..c","a@-b.org","a@b-.org","a@[127.0.0.1]","a@[::1]","a@b@c","@b","a@","a","","a b@c.org","é@b.org","a@é.org","a@b.org ","a+tag@b.org","a@b_c.org","<a@b.org>","xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx@b.org","xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx@b.org","a@xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx.org","a@xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx.org"]},
{"id":"email","config":{"max-local-length":5},"values":["abcde@b.org","abcdef@b.org"]},
{"id":"local-date","config":{},"values":["12/31/24","12/31/2024","2/29/2024","2/29/2023","13/1/2024","31/12/2024","2024-12-31","1/2/3","","x","1/1/2024x"," 1/1/2024"]},
{"id":"iso-date","config":{},"values":["2024-12-31","2024-02-29","2023-02-29","2024-1-1","24-01-01","12/31/2024","","2024-12-31T00:00:00","+12024-01-01","-0001-01-01","2024-13-01"," 2024-01-01"]},
{"id":"options","config":{"options":["red","green"," blue",1]},"values":["red","Red","green","blue"," blue","1",""]},
{"id":"options","config":{"options":[]},"values":["red"]},
{"id":"person-name-prohibited-characters","config":{},"values":["Ann","Ann O'Neil","Ann-Marie","A<b","A&B","A;B","A(b)","Ann\tB","Ann\nB","Ann\u00a0B","名前","A§","A😀","A\\b","A/b","A,b","","Dr. A","A\u0085","A\u007f"]},
{"id":"person-name-prohibited-characters","config":{"error-message":"myKey"},"values":["A<b"]},
{"id":"username-prohibited-characters","config":{},"values":["ann","ann o","ann'","ann;","ann,b","ann@x.org","a`b","ann\u00a0b","ann\u2003b","名前","a\u200bb","a_b-c.d+e","","a\u3000b","a\u180eb"]},
{"id":"up-username-not-idn-homograph","config":{},"values":["ann","аnn","名前","é","ann1_-.","a|b","α","ａnn","ª","ß","ﬁ","a\u0301"," "]},
{"id":"up-username-not-idn-homograph","config":{"error-message":"other"},"values":["α"]},
{"id":"multivalued","config":{"min":2,"max":"3"},"values":["a","b","c"]},
{"id":"not-empty","config":{},"values":["x","", " "]},
{"id":"not-blank","config":{},"values":["x",""," ","\u00a0"]},
{"id":"pattern","config":{"pattern":"[a-z]+"},"values":["abc","ABC","abc1","","abc\n"]},
{"id":"pattern","config":{"pattern":"[a-z]+","error-message":"wrong-letters"},"values":["1","a"]},
{"id":"pattern","config":{"pattern":"^\\d{3}-\\d{4}$"},"values":["123-4567","1234567","123-4567\n","１２３-４５６７"]},
{"id":"pattern","config":{"pattern":"(?i)straße|\\p{Lu}\\p{Ll}+"},"values":["STRASSE","Straße","STRAßE","École","école"]},
{"id":"pattern","config":{"pattern":"(?=.*\\d)(?=.*[a-z]).{4,8}"},"values":["abc1","abcd","ab1","abcdefgh1"]},
{"id":"pattern","config":{"pattern":"(\\w)\\1+"},"values":["aa","ab","aaa","a"]},
{"id":"pattern","config":{"pattern":"(?<!x)a|b++c"},"values":["a","bbc","xa","c"]},
{"id":"pattern","config":{"pattern":"[a-z&&[^aeiou]]*"},"values":["bcd","bad",""]},
{"id":"pattern","config":{"pattern":"\\Qa.b\\E.*"},"values":["a.bc","axbc"]},
{"id":"pattern","config":{"pattern":"."},"values":["😀","é","ab","\n","\r","\u2028"]},
{"id":"pattern","config":{"pattern":"\\s*\\S+\\s*"},"values":[" a ","\u00a0a","a b"]},
{"id":"pattern","config":{"pattern":"\\h\\v\\R"},"values":["\t\n\r\n"," \n\n","a"]},
{"id":"pattern","config":{"pattern":"\\p{IsLatin}+|\\p{javaUpperCase}+|\\p{IsAlphabetic}{2}"},"values":["abé","ΑΒΓ","аб","абв"]},
{"id":"pattern","config":{"pattern":"(?x) a b # comment"},"values":["ab","a b"]},
{"id":"pattern","config":{"pattern":"(?s).+"},"values":["a\nb"]},
{"id":"pattern","config":{"pattern":"(?<year>\\d{4})-\\k<year>"},"values":["2024-2024","2024-2023"]},
{"id":"pattern","config":{"pattern":"a{2,3}?b|\\x41\\u0042\\t"},"values":["aab","aaaab","AB\t"]},
{"id":"pattern","config":{"pattern":"(a|ab)(c|bcd)(d*)"},"values":["abcd","abc","acdd"]}
]
END
)
begin validators '{}'
# The first validators have no string value to read a default setting from, so every attribute may have many.
profile=$(jq --compact-output '{unmanagedAttributePolicy: "ENABLED", attributes: ([
    {name: "username", permissions: {view: ["admin"], edit: ["admin"]}}, {name: "email", permissions: {view: ["admin"], edit: ["admin"]}}] + [
    to_entries[] | .key as $case | .value as $own | $own.values | to_entries[] |
    {name: "v\($case)-\(.key)", multivalued: true, permissions: {view: ["admin"], edit: ["admin"]}, validations: {($own.id): $own.config}}])}' <<< "$cases")
document "$profile"
# In sorted order, because Hemlock does not keep the order of the attributes in a request. It decides
# the order of the errors about names that share a place in a Java map.
create "$(jq --compact-output --sort-keys '{username: "ann", attributes: ([to_entries[] | .key as $case | .value.values | to_entries[] | {key: "v\($case)-\(.key)", value: [.value]}] | from_entries)}' <<< "$cases")"
create '{"username":"bob","attributes":{"v0-0":["ab","abc","ab","abcdef"],"v7-0":["x","1","y"],"v15-0":["ftp://a#b","http://a b"],"v30-0":["a<","b","c>"],"v31-0":["1","2"],"v31-1":["1"," ","2","3"],"v31-2":["1","2","3","4"]}}'
finish

# ---------------------------------------------------------------- documents

begin documents '{}'
show_document
metadata
base='{"name":"username"},{"name":"email"}'
while read -r own; do [ -z "$own" ] || document "$own"; done << END
{"attributes":[]}
{"attributes":[{"name":"username"}]}
{}
{"attributes":[$base,{"name":"a b"},{"name":"é"},{"name":""},{"name":" "},{"displayName":"x"}]}
{"attributes":[$base,{"name":"x"},{"name":"x"},{"name":" x "}]}
{"attributes":[$base,{"name":"x","validations":{"nope":{}," ":{},"length":{}}}]}
{"attributes":[$base,{"name":"x","validations":{"length":{"min":5,"max":3}}}]}
{"attributes":[$base,{"name":"x","validations":{"length":{"min":"a","max":"b","trim-disabled":"c"}}}]}
{"attributes":[$base,{"name":"x","validations":{"length":{"min":null}}}]}
{"attributes":[$base,{"name":"x","validations":{"length":null}}]}
{"attributes":[$base,{"name":"x","validations":{"integer":{"min":"a"},"double":{"max":[1]}}}]}
{"attributes":[$base,{"name":"x","validations":{"integer":{"min":3,"max":3}}}]}
{"attributes":[$base,{"name":"x","validations":{"double":{"min":"3.5","max":"1.5"}}}]}
{"attributes":[$base,{"name":"x","validations":{"options":{}}}]}
{"attributes":[$base,{"name":"x","validations":{"options":{"options":"a"}}}]}
{"attributes":[$base,{"name":"x","validations":{"pattern":{}}}]}
{"attributes":[$base,{"name":"x","validations":{"pattern":{"pattern":"["}}}]}
{"attributes":[$base,{"name":"x","validations":{"pattern":{"pattern":"(a"}}}]}
{"attributes":[$base,{"name":"x","validations":{"pattern":{"pattern":"*"}}}]}
{"attributes":[$base,{"name":"x","validations":{"pattern":{"pattern":5}}}]}
{"attributes":[$base,{"name":"x","validations":{"multivalued":{}}}]}
{"attributes":[$base,{"name":"x","validations":{"multivalued":{"min":4,"max":3}}}]}
{"attributes":[$base,{"name":"x","validations":{"multivalued":{"min":"a","max":3}}}]}
{"attributes":[$base,{"name":"x","validations":{"email":{"max-local-length":0}}}]}
{"attributes":[$base,{"name":"x","validations":{"email":{"max-local-length":"x"}}}]}
{"attributes":[$base,{"name":"x","permissions":{"view":["root","user"],"edit":["guest"]}}]}
{"attributes":[$base,{"name":"x","required":{"roles":["root"],"scopes":["nope","email"]},"selector":{"scopes":["none"]}}]}
{"attributes":[$base,{"name":"x","group":"nope"}]}
{"attributes":[$base,{"name":"x","annotations":{"inputOptions":"a","inputOptionLabels":[]}}]}
{"attributes":[$base,{"name":"x","defaultValue":"abcdef","validations":{"length":{"max":3},"options":{"options":["a"]}}}]}
{"attributes":[{"name":"username","defaultValue":"x","validations":{"length":{"max":3}}},{"name":"email"}]}
{"attributes":[$base,{"name":"x","annotations":{"kc.scim.schema.attribute":"userName"}},{"name":"y","annotations":{"kc.scim.schema.attribute":"userName"}}]}
{"attributes":[$base,{"name":"x","multivalued":true,"annotations":{"kc.scim.schema.attribute":"urn:x:emails.value"}},{"name":"y","annotations":{"kc.scim.schema.attribute":"urn:x:emails.type"}}]}
{"attributes":[$base],"groups":[{"displayHeader":"x"},{"name":"g"},{}]}
{"attributes":[$base],"unmanagedAttributePolicy":"SOMETIMES"}
{"attributes":[$base],"unknown":1}
{"attributes":[$base,{"name":"x","unknown":1}]}
{"attributes":{"name":"x"}}
{"attributes":[$base,{"name":"x","validations":{"length":5}}]}
[]
{
{"attributes":[$base,{"name":"x","multivalued":"yes"}]}
{"attributes":[$base,{"name":"x","validations":{"up-blank-attribute-value":{},"up-immutable-attribute":{},"not-empty":{},"not-blank":null}}]}
END
document "{\"attributes\":[$base]}"
show_document
metadata
document "{\"attributes\":[$base]}"
# shellcheck disable=SC2016
document '{"attributes":[{"name":" username ","displayName":"${username}","permissions":{"view":["user","admin"],"edit":["admin"]},"validations":{"length":{"min":"3","max":255.0,"extra":[1,{"a":null,"b":2}]}}},{"name":"email","annotations":{"b":1,"a":[true],"c":{"x":"y"}}},
 {"name":"color","group":"look","displayName":"Colour","required":{"roles":["user","admin"],"scopes":["phone","email","profile"]},"selector":{"scopes":["phone"]},"defaultValue":"red","multivalued":true,"validations":{"options":{"options":["red","green"]}}}],
 "groups":[{"name":"look","displayHeader":"Look","displayDescription":"How it looks","annotations":{"k":"v"}},{"name":"rest"}],"unmanagedAttributePolicy":"ADMIN_VIEW"}'
show_document
metadata
# This one makes Keycloak fail.
document "{\"attributes\":[$base,{\"name\":\"x\",\"defaultValue\":\"red\",\"multivalued\":true,\"validations\":{\"multivalued\":{\"max\":2}}}]}"
finish

# ---------------------------------------------------------------- users in realms with different rules

user_steps() {
    create '{"username":"Ann","email":"Ann@Example.ORG","firstName":"Ann","lastName":"Bell","enabled":true,"emailVerified":true,"attributes":{"color":["red"],"LDAP_ID":["1"]}}'
    create '{"username":"Ann","email":"Ann@Example.ORG","firstName":"Ann","lastName":"Bell","enabled":true,"emailVerified":true}'
    ann=${!ids[*]}
    show "$ann"
    create '{"username":"ann"}'
    create '{"username":"ANN","email":"other@example.org"}'
    create '{"username":"ann@example.org"}'
    create '{"username":"bob","email":"ANN@example.org"}'
    create '{"username":"cat@example.org","email":"cat@example.org","firstName":"Cat"}'
    create '{"username":"dan","email":"cat@example.org"}'
    create '{"email":"only@example.org"}'
    create '{"username":""}'
    create '{}'
    create '{"username":"  "}'
    create '{"username":"ab"}'
    create '{"username":"e<","email":"nope","firstName":"<","lastName":"\u0001"}'
    create '{"username":"аnn2","firstName":""}'
    create '{"username":"ΣΑΣ","email":"σας@example.org","requiredActions":["VERIFY_EMAIL","nonsense","CONFIGURE_TOTP"]}'
    create '{"username":"fay","attributes":{"username":["other"],"firstName":["Fay"],"email":["fay@example.org"],"locale":["nl"],"unknown":["x"]}}'
    create '{"attributes":{"username":["gus"]}}'
    update "$ann" '{"firstName":"Anna"}'
    show "$ann"
    update "$ann" '{"username":"anna"}'
    update "$ann" '{"username":"ann","email":"cat@example.org"}'
    update "$ann" '{"email":"anna@example.org","emailVerified":false}'
    update "$ann" '{"email":"ANNA@example.org","username":"ann"}'
    show "$ann"
    update "$ann" '{"username":"cat@example.org"}'
    update "$ann" '{"username":""}'
    update "$ann" '{"email":""}'
    update "$ann" '{"attributes":{}}'
    update "$ann" '{"username":"ann","email":"anna@example.org","attributes":{}}'
    show "$ann"
    update "$ann" '{"enabled":false,"requiredActions":["UPDATE_PASSWORD","terms"],"lastName":"Bell","firstName":"A","attributes":{"color":["red"]}}'
    update "$ann" '{"username":"ann","email":"anna@example.org","enabled":false,"requiredActions":["UPDATE_PASSWORD","terms"],"lastName":"Bell","firstName":"A","attributes":{"color":["red"]}}'
    update "$ann" '{"requiredActions":["VERIFY_EMAIL"],"credentials":[{"type":"password","value":"x","temporary":true}]}'
    show "$ann"
    list "enabled=true"
}
begin rules-default '{}'
user_steps
finish
begin rules-edit '{"editUsernameAllowed":true}'
user_steps
finish
begin rules-email '{"registrationEmailAsUsername":true}'
user_steps
finish
begin rules-email-edit '{"registrationEmailAsUsername":true,"editUsernameAllowed":true}'
user_steps
finish
begin rules-duplicates '{"duplicateEmailsAllowed":true,"loginWithEmailAllowed":false}'
user_steps
finish
begin rules-names '{"loginWithEmailAllowed":false,"editUsernameAllowed":true,"internationalizationEnabled":true,"supportedLocales":["en","nl"],"defaultLocale":"en"}'
user_steps
finish
begin rules-mail '{"smtpServer":{"host":"localhost","from":"a@example.org"}}'
create '{"username":"ann","email":"é@example.org"}'
create '{"username":"bob","email":"bob@é.org"}'
change_realm '{"smtpServer":{"host":"localhost","from":"a@example.org","allowutf8":"true"}}'
create '{"username":"ann","email":"é@example.org"}'
show ann
action VERIFY_EMAIL true true
action TERMS_AND_CONDITIONS true false
create '{"username":"cat","attributes":{"terms_and_conditions":["1"]}}'
show cat
finish

# ---------------------------------------------------------------- who sees and changes which attribute

garden='{"attributes":[
 {"name":"username","displayName":"Name","permissions":{"view":["admin","user"],"edit":["admin","user"]},"validations":{"length":{"min":3,"max":20}}},
 {"name":"email","displayName":"Mail","required":{"roles":["user"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"validations":{"email":{},"length":{"max":40}},"annotations":{"k":"v"}},
 {"name":"firstName","displayName":" ","required":{"roles":["admin"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"text"}},
 {"name":"both","required":{},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"group":"g"},
 {"name":"admin-only","required":{"roles":["admin","user"]},"permissions":{"view":["admin"],"edit":["admin"]}},
 {"name":"seen","defaultValue":"dew","permissions":{"view":["admin","user"],"edit":["admin"]}},
 {"name":"secret","permissions":{"view":["user"],"edit":["user"]},"validations":{"length":{"max":3}}},
 {"name":"hidden","permissions":{"view":[],"edit":[]}},
 {"name":"bare"},
 {"name":"viewed","permissions":{"view":["admin","user"],"edit":[]},"validations":{"length":{"max":3}}},
 {"name":"many","multivalued":true,"permissions":{"view":["admin","user"],"edit":["admin","user"]},"validations":{"multivalued":{"max":3},"length":{"max":4}}},
 {"name":"some","multivalued":true,"required":{"roles":["user"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]}},
 {"name":"scoped","selector":{"scopes":["garden"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]}},
 {"name":"scope-need","required":{"scopes":["garden"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]}},
 {"name":"scope-role","required":{"roles":["user"],"scopes":["garden"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]}},
 {"name":"saml.persistent.name.id.for.x","permissions":{"view":["admin","user"],"edit":["admin","user"]}}
],"groups":[{"name":"g","displayHeader":"G"}]}'
good='{"username":"ann","enabled":true,"email":"ann@example.org","firstName":"Ann","attributes":{"both":["1"],"admin-only":["2"],"some":["a"],"many":["x","y"]},"credentials":[{"type":"password","value":"pw"}]}'
begin attributes '{"editUsernameAllowed":true}'
app
document "$garden"
metadata
create '{"username":"bob"}'
create "$good"
show ann
account ann
account ann '{"username":"ann","email":"ann@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"]}}'
show ann
account ann '{}'
account ann '{"username":"ann","email":"","firstName":"Ann","attributes":{"both":["1"],"some":["a"]}}'
account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"],"admin-only":["x"]}}'
account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"],"seen":["x"]}}'
account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"],"viewed":["x"]}}'
account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"],"unknown":["x"],"bare":["x"],"hidden":["x"]}}'
account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1","2"],"some":["","a"],"secret":["long one"],"many":["1"],"LDAP_ID":["1"],"disabledReason":["x"]}}'
account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"],"secret":["abc"],"scope-need":["q"],"scope-role":["r"],"scoped":["s"]}}'
account ann
show ann
account ann '{"username":"annie","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"]}}'
refill() { update ann "$(jq --compact-output '{username: "ann", email: "new@example.org", firstName: "Ann"} + .' <<< "$1")"; }
refill '{"attributes":{"both":["1"],"admin-only":["2"],"viewed":["longer"],"hidden":["h"],"bare":["b"]}}'
refill '{"attributes":{"both":["1"],"admin-only":["2"],"seen":["rain"],"secret":["abcd"],"LDAP_ID":["7"],"userCertificate":["c"],"saml.persistent.name.id.for.x":["p"]}}'
refill '{"attributes":{"both":["1"],"admin-only":["2"],"seen":["rain"],"secret":["abcd"],"userCertificate":["c"],"saml.persistent.name.id.for.x":["p"]}}'
refill '{"attributes":{"both":["1"],"admin-only":["2"],"seen":["rain"],"some":["b","a","b"],"many":["1","2"],"scoped":["s"]}}'
show ann
refill '{"attributes":{"both":[""],"admin-only":["2"],"some":[]}}'
refill '{"firstName":"","attributes":{"both":["1"],"admin-only":["2"]}}'
update ann '{"attributes":{"both":["1"],"admin-only":["2"]}}'
update ann '{"username":"ann","attributes":{"both":["1"],"admin-only":["2"]}}'
account ann
for policy in ENABLED ADMIN_EDIT ADMIN_VIEW; do
    document "$(jq --compact-output --arg policy "$policy" '.unmanagedAttributePolicy = $policy' <<< "$garden")"
    refill '{"attributes":{"both":["1"],"admin-only":["2"],"free":["f","g"],"blank":[""],"user.attributes.long":["l"],"some":["a"]}}'
    show ann
    unmanaged ann
    account ann
    account ann '{"username":"ann","email":"new@example.org","firstName":"Ann","attributes":{"both":["1"],"some":["a"],"free":["mine"],"LDAP_ID":["1"],"KC.email.pending":["z"]}}'
    account ann
    show ann
done
finish

# Without the two names, and with accounts of clients.
begin attributes-few '{}'
app
document '{"attributes":[{"name":"username"},{"name":"email"}],"unmanagedAttributePolicy":"ENABLED"}'
metadata
create '{"username":"ann","enabled":true,"firstName":"Ann","lastName":"Bell","attributes":{"a":["1"]},"credentials":[{"type":"password","value":"pw"}]}'
show ann
account ann
account ann '{"username":"ann","firstName":"Annie","attributes":{"b":["1"]}}'
account ann '{"username":"bob"}'
show ann
document '{"attributes":[{"name":"username","permissions":{"view":["admin"],"edit":["admin"]}},{"name":"email","permissions":{"view":["admin"],"edit":[]}}]}'
show ann
account ann
account ann '{"username":"ann","email":"new@example.org"}'
update ann '{"email":"new@example.org"}'
send POST "$url/admin/realms/$realm/clients" '{"clientId":"robot","serviceAccountsEnabled":true}'
log client robot '{"clientId":"robot","serviceAccountsEnabled":true}'
admin GET "/users?username=service-account-robot"
ids[service-account-robot]=$(jq --raw-output '.[0].id' <<< "$answer")
show service-account-robot
update service-account-robot '{"email":"robot@example.org","attributes":{"x":["1"]}}'
update service-account-robot '{"username":"other"}'
show service-account-robot
unmanaged service-account-robot
document '{"attributes":[{"name":"username"},{"name":"email","required":{}},{"name":"need","required":{},"permissions":{"view":["admin"],"edit":["admin"]}}]}'
update service-account-robot '{"attributes":{"y":["2"]}}'
update service-account-robot '{"username":"service-account-robot","email":"robot@example.org","attributes":{"y":["3"]}}'
create '{"username":"ΣΑΣ","email":"ΑΣ@example.org","attributes":{"need":["1"]}}'
show service-account-robot
finish

# Without the lengths of the default document, the columns of Keycloak's database are the limit.
begin limits '{}'
document '{"attributes":[{"name":"username"},{"name":"email"}],"unmanagedAttributePolicy":"ENABLED"}'
text() { printf "%0$1d" 0 | tr 0 "${2:-x}"; }
create "{\"username\":\"$(text 255 a)\"}"
create "{\"username\":\"$(text 256 a)\"}"
create "{\"username\":\"name\",\"firstName\":\"$(text 255)\"}"
create "{\"username\":\"first\",\"firstName\":\"$(text 256)\"}"
create "{\"username\":\"last\",\"lastName\":\"$(text 256)\"}"
create "{\"username\":\"mail\",\"email\":\"a@$(text 60 b).$(text 60 b).$(text 60 b).$(text 60 b).$(text 9 b)\"}"
create "{\"username\":\"mailer\",\"email\":\"a@$(text 60 b).$(text 60 b).$(text 60 b).$(text 60 b).$(text 10 b)\"}"
create "{\"username\":\"key\",\"attributes\":{\"$(text 255)\":[\"1\"]}}"
create "{\"username\":\"keys\",\"attributes\":{\"$(text 256)\":[\"1\"]}}"
create "{\"username\":\"value\",\"attributes\":{\"v\":[\"$(text 2048)\"]}}"
create "{\"username\":\"values\",\"attributes\":{\"v\":[\"$(text 2049)\"]}}"
update name "{\"username\":\"name\",\"firstName\":\"$(text 256)\"}"
show value
finish

# ---------------------------------------------------------------- search

begin search '{}'
document '{"attributes":[{"name":"username"},{"name":"email"},{"name":"firstName","permissions":{"view":["admin"],"edit":["admin"]}},{"name":"lastName","permissions":{"view":["admin"],"edit":["admin"]}}],"unmanagedAttributePolicy":"ENABLED"}'
while read -r own; do create "$own"; done << 'END'
{"username":"ann","email":"ann@example.org","firstName":"Ann","lastName":"Bell","enabled":true,"emailVerified":true,"createdTimestamp":1700000000000,"attributes":{"color":["Red","blue"],"size":["10"]}}
{"username":"anna.b","email":"anna@other.org","firstName":"Anna","lastName":"Bell Tower","enabled":true,"createdTimestamp":1700086400000,"attributes":{"color":["red"]}}
{"username":"bob","email":"bob_x@example.org","firstName":"Bob","lastName":"Annan","enabled":false,"createdTimestamp":1700172799999,"attributes":{"color":["green"],"a b":["c d"],"q\"x":["1"]}}
{"username":"b%b","firstName":"Percent","lastName":"100%","enabled":true,"createdTimestamp":1700172800000}
{"username":"b_b","firstName":"Under","lastName":"a_b","enabled":true,"createdTimestamp":1700200000000}
{"username":"back\\slash","firstName":"É","lastName":"Ünal","enabled":true,"createdTimestamp":1700300000000}
{"username":"éric","email":"eric@example.org","firstName":"Éric","enabled":true,"emailVerified":true,"createdTimestamp":1700400000000}
END
send POST "$url/admin/realms/$realm/clients" '{"clientId":"robot","serviceAccountsEnabled":true}'
log client robot '{"clientId":"robot","serviceAccountsEnabled":true}'
admin GET "/users?username=service-account-robot"
ids[service-account-robot]=$(jq --raw-output '.[0].id' <<< "$answer")
admin POST /identity-provider/instances '{"alias":"far","providerId":"oidc","enabled":true,"config":{"clientId":"x","authorizationUrl":"http://localhost/a","tokenUrl":"http://localhost/t"}}'
send POST "$url/admin/realms/$realm/users/${ids[ann]}/federated-identity/far" '{"identityProvider":"far","userId":"7","userName":"annie"}'
log identity ann '{"identityProvider":"far","userId":"7","userName":"annie"}'
for query in "idpAlias=far" "idpUserId=7" "idpAlias=far&idpUserId=7" "idpAlias=far&idpUserId=8" "idpAlias=far&username=bob"; do found "$query"; done
for query in "" search= search=ann search=ANN "search=ann*" "search=*ann" "search=*ann*" "search=%22ann%22" "search=%22ann%20b%22" "search=%22Bell%20Tower%22" "search=bell%20ann" "search=%20ann%20" \
    "search=b%25" "search=b_" "search=b_b" "search=back%5C" "search=*" "search=**" "search=a*n" "search=%C3%89" "search=%C3%BC" "search=robot" "search=service-account-robot" "search=example.org" "search=*example.org" \
    "search=ann&enabled=false" "search=*&emailVerified=true" "search=*&createdAfter=2023-11-15" "search=ann&username=bob" "search=id:nope" "search=username:ann" "search=username:ANN%20bob%20nobody%20ann" "search=email:ann@example.org" \
    "search=username:" "search=email:nope" "search=Username:ann" "search=%22" "search=%22%22" "search=?nn" \
    username=ann username=ANN "username=ann&exact=true" "username=ANN&exact=true" "username=n" "username=%25" "username=b%25b&exact=true" "username=b_b" "username=*" "username=back%5C" "username=back%5C%5C" "username=" \
    "email=example.org" "email=ann@example.org&exact=true" "firstName=an" "firstName=ann&exact=true" "firstName=%C3%A9" "lastName=bell" "lastName=bell%20tower&exact=true" "lastName=bell&firstName=ann" \
    enabled=true enabled=false emailVerified=true emailVerified=false exact=true exact=false "username=robot" "username=service-account-robot&exact=true" \
    "q=color:red" "q=color:RED" "q=color:re" "q=color:re&exact=false" "q=color:red%20size:10" "q=color:red%20color:blue" "q=%22a%20b%22:%22c%20d%22" "q=a%20b:c" "q=color" "q=" "q=color:" "q=nope:x" "q=username:ann" "q=username:ann&exact=true" "q=enabled:false" \
    "q=q%5C%22x:1" "q=color:%22red%22" "q=co%5C%5Clor:red" "q=color:r%5Ced" "q=color:red%5C" "q=%20color:red%20%20size:10%20" "q=color::red" "q=keycloak.session.realm.users.query.search:ann" \
    "createdAfter=2023-11-15" "createdBefore=2023-11-15" "createdAfter=2023-11-15&createdBefore=2023-11-15" "createdAfter=1700200000000" "createdBefore=1700000000000" "createdAfter=x" "createdBefore=2023-13-01" "createdAfter=2023-1-1" "createdAfter=" \
    "createdAfter=%2B12023-01-01" "createdBefore=-5" "idpAlias=nope" "idpUserId=nope"; do
    found "$query"
done
for query in "first=0&max=2" "first=2&max=2" "first=1" "max=0" "max=1" "first=-1&max=-1" "first=100" "first=0&max=2&search=b" "max=3&search=username:ann%20bob"; do list "$query"; done
list "username=ann"
finish

# ---------------------------------------------------------------- organizations

begin organization '{"organizationsEnabled":true}'
admin POST /organizations '{"name":"org","domains":[{"name":"org.example"}]}'
create '{"username":"ann","email":"ann@org.example","enabled":true}'
admin GET /organizations
org=$(jq --raw-output '.[0].id' <<< "$answer")
send POST "$url/admin/realms/$realm/organizations/$org/members" "${ids[ann]}"
log member ann '{"name":"org","domains":[{"name":"org.example"}]}'
update ann '{"email":"ann@elsewhere.example"}'
update ann '{"email":""}'
update ann '{"email":"nope"}'
update ann '{"email":"ann@org.example","attributes":{}}'
show ann
finish

# ---------------------------------------------------------------- forms

# The pages show texts, so every key that the profile can use gets a text that says which it is.
label_texts() {
    local texts
    texts=$(jq --null-input --compact-output '[
        "missingUsernameMessage", "missingEmailMessage", "missingFirstNameMessage", "missingLastNameMessage", "invalidEmailMessage", "usernameExistsMessage", "emailExistsMessage", "readOnlyUsernameMessage",
        "updateReadOnlyAttributesRejectedMessage", "error-invalid-length", "error-invalid-length-too-short", "error-invalid-length-too-long", "error-invalid-email", "error-user-attribute-required",
        "error-user-attribute-read-only", "error-invalid-multivalued-size", "error-username-invalid-character", "error-person-name-invalid-character", "error-invalid-value", "error-non-ascii-email"
    ] | map({key: ., value: "[\(.)|{0}|{1}|{2}]"}) | from_entries')
    admin POST /localization/en "$texts"
}

fetch() {
    # A login that worked ends at the client, where nobody answers, and leaves an empty page.
    : > "$work/page"
    curl --silent --show-error --globoff --location --max-redirs 12 --cookie "$work/jar" --cookie-jar "$work/jar" --header 'Accept-Language: en' --output "$work/page" "$@" 2> /dev/null || true
}
form_action() { grep -o 'action="[^"]*"' "$work/page" | head -n 1 | sed -e 's/^action="//' -e 's/"$//' -e 's/&amp;/\&/g'; }

# What a page says: its fields, in order, which of them are read-only, and the errors by field.
read_page() {
    if ! grep -q '<form' "$work/page"; then
        jq --null-input --compact-output '{done: true}'
        return
    fi
    local fields errors
    fields=$(tr '\n' ' ' < "$work/page" | { grep -o '<\(input\|select\|textarea\)[^>]*>' || true; } | { grep ' name="' || true; } | { grep -v 'type="\(hidden\|submit\|password\|button\)"' || true; } |
        while read -r tag; do
            field=${tag#* name=\"}
            field=${field%%\"*}
            case $tag in *disabled*) echo "$field!" ;; *) echo "$field" ;; esac
        done | awk '!seen[$0]++' | jq --raw-input . | jq --slurp --compact-output .)
    errors=$(tr '\n' ' ' < "$work/page" | { grep -o '\[[A-Za-z-]*|[^]]*\]' || true; } | sort -u | jq --raw-input . | jq --slurp --compact-output .)
    jq --null-input --compact-output --argjson fields "$fields" --argjson errors "$errors" '{fields: $fields, errors: $errors}'
}

# open_login USERNAME SCOPE. Leaves the page after the password on `$work/page`.
open_login() {
    : > "$work/jar"
    fetch "$url/realms/$realm/protocol/openid-connect/auth?client_id=app&response_type=code&redirect_uri=http%3A%2F%2Flocalhost%2Fcb&scope=openid${2:+%20$2}"
    fetch "$(form_action)" --data-urlencode "username=$1" --data password=pw
}

# submit DO WHO JSON. Fills in the form on the page. JSON is a list of names and values.
submit() {
    local arguments=() pair target
    while read -r pair; do arguments+=(--data-urlencode "$(jq --raw-output '.[0] + "=" + .[1]' <<< "$pair")"); done < <(jq --compact-output '.[]' <<< "$3")
    target=$(form_action)
    fetch "$target" "${arguments[@]}"
    status=200
    answer=$(read_page)
    log "$1" "$2" "$3"
}
page() { status=200; answer=$(read_page); log "$1" "$2"; }

# The events that a form left, oldest first.
events() {
    send GET "$url/admin/realms/$realm/events?type=UPDATE_PROFILE&type=UPDATE_EMAIL&type=REGISTER&max=100"
    answer=$(jq --compact-output '[.[] | {type, error, details: (.details | with_entries(select(.key | test("^(previous|updated)_|^context$"))))}] | reverse' <<< "$answer")
    log events ""
    admin DELETE /events
}

begin form-update-profile '{"editUsernameAllowed":true,"eventsEnabled":true}'
app
label_texts
document "$garden"
create '{"username":"ann","enabled":true,"email":"ann@example.org","firstName":"Ann","attributes":{"both":["1"],"admin-only":["2"]},"credentials":[{"type":"password","value":"pw"}],"requiredActions":["UPDATE_PROFILE"]}'
create '{"username":"bob","email":"bob@example.org","firstName":"Bob","attributes":{"both":["1"],"admin-only":["2"]}}'
open_login ann ""
page show-update-profile ann
submit update-profile ann '[]'
submit update-profile ann '[["username","bob"],["email","BOB@example.org"],["firstName","Ann"],["both","1"],["some","a"]]'
submit update-profile ann '[["username","ab"],["email","x"],["firstName",""],["both",""],["some",""],["many","1"],["secret","12345"]]'
submit update-profile ann '[["username","ann"],["email","new@example.org"],["firstName","Ann"],["both","1"],["some","a"],["admin-only","9"]]'
submit update-profile ann '[["username","Annie"],["email","New@example.org"],["both","2"],["some","a"],["some","b"],["many","1"],["many","2"],["scope-need","n"],["seen","dew"]]'
ids[annie]=${ids[ann]}
unset 'ids[ann]'
show annie
events
update annie '{"firstName":"Ann","requiredActions":["UPDATE_PROFILE"]}'
open_login annie garden
page show-update-profile-scoped annie
submit update-profile-scoped annie '[["username","annie"],["email","new@example.org"],["both","2"],["some","a"]]'
submit update-profile-scoped annie '[["username","annie"],["email","new@example.org"],["both","2"],["some","a"],["scope-need","1"],["scope-role","2"],["scoped","3"]]'
show annie
events
finish

begin form-update-profile-email '{"eventsEnabled":true,"registrationEmailAsUsername":true}'
app
label_texts
create '{"username":"ann","enabled":true,"email":"ann@example.org","firstName":"Ann","lastName":"Bell","credentials":[{"type":"password","value":"pw"}],"requiredActions":["UPDATE_PROFILE"]}'
open_login ann@example.org ""
page show-update-profile ann@example.org
submit update-profile ann@example.org '[["email","new@example.org"],["firstName","Ann"],["lastName","Bell"]]'
update ann@example.org '{"requiredActions":["UPDATE_PROFILE"]}'
open_login ann@example.org ""
submit update-profile ann@example.org '[["firstName","Anna"],["lastName","Bell"]]'
show ann@example.org
events
action UPDATE_EMAIL true
change_realm '{"registrationEmailAsUsername":false}'
update ann@example.org '{"requiredActions":["UPDATE_PROFILE"]}'
open_login ann@example.org ""
page show-update-profile ann@example.org
submit update-profile ann@example.org '[["username","ann"],["email","new@example.org"],["firstName","Anna"],["lastName","Bell"]]'
update ann@example.org '{"requiredActions":["UPDATE_PROFILE"]}'
open_login ann@example.org ""
submit update-profile ann@example.org '[["firstName","Ann"],["lastName","Bell"]]'
show ann@example.org
account ann@example.org
account ann@example.org '{"username":"ann@example.org","email":"new@example.org","firstName":"Ann","lastName":"Bell"}'
events
update ann@example.org '{"requiredActions":["UPDATE_EMAIL"]}'
open_login ann@example.org ""
page show-update-email ann@example.org
submit update-email ann@example.org '[["email",""]]'
submit update-email ann@example.org '[["email","nope"]]'
submit update-email ann@example.org '[["email","New@Example.org"],["firstName","Eve"]]'
show ann@example.org
events
finish

begin form-registration '{"registrationAllowed":true,"eventsEnabled":true}'
app
label_texts
create '{"username":"bob","email":"bob@example.org"}'
register() {
    : > "$work/jar"
    fetch "$url/realms/$realm/protocol/openid-connect/registrations?client_id=app&response_type=code&redirect_uri=http%3A%2F%2Flocalhost%2Fcb&scope=openid"
}
register
page show-registration ""
submit registration "" '[["password","pw"],["password-confirm","pw"]]'
submit registration "" '[["username","Bob"],["email","BOB@example.org"],["firstName","B"],["lastName","B"],["password","pw"],["password-confirm","pw"]]'
submit registration "" '[["username","bob@example.org"],["email","nope"],["firstName","<"],["lastName",""],["password","pw"],["password-confirm","pw"]]'
submit registration "" '[["username","Cat"],["email","Cat@example.org"],["firstName","Cat"],["lastName","C"],["extra","x"],["password","pw"],["password-confirm","pw"]]'
admin GET "/users?username=cat&exact=true"
ids[cat]=$(jq --raw-output '.[0].id' <<< "$answer")
show cat
change_realm '{"registrationEmailAsUsername":true}'
register
page show-registration ""
submit registration "" '[["email",""],["firstName","B"],["lastName","B"],["password","pw"],["password-confirm","pw"]]'
submit registration "" '[["email","cat@example.org"],["firstName","B"],["lastName","B"],["password","pw"],["password-confirm","pw"]]'
submit registration "" '[["email","nope"],["firstName","B"],["lastName","B"],["password","pw"],["password-confirm","pw"]]'
submit registration "" '[["email","Dan@example.org"],["firstName","Dan"],["lastName","D"],["password","pw"],["password-confirm","pw"]]'
admin GET "/users?username=dan@example.org&exact=true"
ids[dan@example.org]=$(jq --raw-output '.[0].id' <<< "$answer")
show dan@example.org
finish

# The review of data from an identity provider, which is another realm of the same server.
begin form-idp-review '{"eventsEnabled":true,"organizationsEnabled":true}'
app
label_texts
admin POST /organizations '{"name":"org","domains":[{"name":"org.example"}]}'
send POST "$url/admin/realms" '{"realm":"elsewhere","enabled":true}'
realm=elsewhere
admin PUT /authentication/required-actions/VERIFY_PROFILE '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
admin POST /clients '{"clientId":"neighbour","secret":"s","redirectUris":["*"],"standardFlowEnabled":true}'
admin POST /users '{"username":"ann","enabled":true,"email":"Ann@org.example","credentials":[{"type":"password","value":"pw"}]}'
admin POST /users '{"username":"cat","enabled":true,"email":"cat@org.example","emailVerified":true,"firstName":"Cat","lastName":"C","credentials":[{"type":"password","value":"pw"}]}'
realm=form-idp-review
inside=http://127.0.0.1:8080/realms/elsewhere/protocol/openid-connect
admin POST /identity-provider/instances "$(jq --null-input --compact-output --arg url "$url/realms/elsewhere/protocol/openid-connect" --arg inside "$inside" \
    '{alias: "far", providerId: "oidc", enabled: true, config: {clientId: "neighbour", clientSecret: "s", clientAuthMethod: "client_secret_post", authorizationUrl: "\($url)/auth", tokenUrl: "\($inside)/token", disableUserInfo: "true", defaultScope: "openid email profile", validateSignature: "false", syncMode: "IMPORT"}}')"
create '{"username":"bob","email":"bob@org.example"}'
through() {
    : > "$work/jar"
    fetch "$url/realms/$realm/protocol/openid-connect/auth?client_id=app&response_type=code&redirect_uri=http%3A%2F%2Flocalhost%2Fcb&scope=openid&kc_idp_hint=far"
    fetch "$(form_action)" --data-urlencode "username=$1" --data password=pw
}
through ann
page show-idp-review ann
submit idp-review ann '[]'
submit idp-review ann '[["username","bob"],["email","bob@org.example"],["firstName","<"],["lastName",""]]'
submit idp-review ann '[["username","ab"],["email","nope"],["firstName","Ann"],["lastName","Bell"]]'
submit idp-review ann '[["username","ann"],["email",""],["firstName","Ann"],["lastName","Bell"]]'
submit idp-review ann '[["username","Annie"],["email","ann@org.example"],["firstName","Ann"],["lastName","Bell"]]'
admin GET "/users?username=annie&exact=true"
ids[annie]=$(jq --raw-output '.[0].id' <<< "$answer")
show annie
events
# With an organization that has the provider and the domain, the address must stay in the domain.
admin GET /organizations
org=$(jq --raw-output '.[0].id' <<< "$answer")
send POST "$url/admin/realms/$realm/organizations/$org/identity-providers" far
admin PUT "/organizations/$org/identity-providers/far" '{"autoMembership":true,"membershipType":"MANAGED"}'
admin GET /identity-provider/instances/far
admin PUT /identity-provider/instances/far "$(jq --compact-output '.trustEmail = true' <<< "$answer")"
admin PUT "/organizations/$org" "$(jq --null-input --compact-output --arg id "$org" '{id: $id, name: "org", alias: "org", domains: [{name: "org.example", identityProviderAlias: "far"}]}')"
through cat
status=200
answer=$(read_page)
log managed cat
admin GET "/users?username=cat&exact=true"
ids[cat]=$(jq --raw-output '.[0].id // "none"' <<< "$answer")
admin GET "/organizations/$org/members"
[ "$(jq --raw-output '.[] | select(.username == "cat") | .membershipType' <<< "$answer")" = MANAGED ] || { echo "cat is not a managed member: $answer" >&2; exit 1; }
update cat '{"email":"cat@elsewhere.example"}'
update cat '{"email":"cat2@org.example"}'
show cat
finish
