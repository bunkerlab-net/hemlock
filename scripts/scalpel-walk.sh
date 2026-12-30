#!/usr/bin/env bash
# The commands that scripts/compare-scalpel.sh runs twice: with the programs of Keycloak in its container, and with
# ours. It needs ADMIN and REGISTRATION, the two programs, SERVER, the base URL, and OUT, an empty folder.
#
# Each step leaves NNN.name, NNN.code, NNN.out and NNN.err in OUT. `help` before a step says that the texts are our
# own, so only the exit code and the stream count. `unordered` says that the server may send its list in any order. `differs REASON` accepts another text for the next step, and
# `differs-code REASON` also another exit code.
set -uo pipefail

cd "$(mktemp -d)" || exit 1
# Java takes the home of the user from the system and not from HOME, so every step with a session names its file.
export HOME=$PWD
config=$PWD/admin.config
register=$PWD/registration.config
n=0
kind=same
reason=

help() { kind=help; }
differs() { kind=text; reason=$1; }
differs-code() { kind=code; reason=$1; }
unordered() { kind=unordered; }

step() {
    n=$((n + 1))
    here=$OUT/$(printf %03d "$n")
    echo "$kind|$reason|$*" > "$here.name"
    shift
    if [ -n "${INPUT:-}" ]; then "$@" > "$here.out" 2> "$here.err" <<< "$INPUT"; else "$@" > "$here.out" 2> "$here.err" < /dev/null; fi
    echo $? > "$here.code"
    kind=same reason=
}
answer() { tr -d '\n' < "$here.out"; }

# The program with the file of the session, and without it.
# shellcheck disable=SC2086 # ADMIN and REGISTRATION can have two words.
{
a() { step "admin $*" $ADMIN "$@" --config "$config"; }
A() { step "admin $*" $ADMIN "$@"; }
r() { step "registration $*" $REGISTRATION "$@" --config "$register"; }
R() { step "registration $*" $REGISTRATION "$@"; }
}

if [[ ${SCALPEL_V2:-} == 1 ]]; then
    v2() { A --v2 --config "$config" client "$@"; }
    a --v2 config credentials --server "$SERVER" --user "$USER_NAME" --password "$USER_PASSWORD" --realm master --openapi-url "$OPENAPI"
    A --v2 --config "$config" config openapi "$OPENAPI"
    A --v2 --config "$config" config editor true
    v2 create oidc shopping --login-flows STANDARD --redirect-uris 'https://example.test/*' --enabled true --auth-method client-secret --auth-secret example-secret -c
    v2 get shopping -c
    v2 edit shopping
    v2 patch oidc shopping --display-name Grocery -c
    v2 apply saml taxes --client-signature-required false --sign-documents true -c
    v2 list --fields clientId,enabled --sort 'clientId|desc' --q 'clientId eq "taxes" or clientId eq "shopping"' --offset 0 --limit 2 -c
    INPUT='{"clientId":"shopping","protocol":"openid-connect"}' v2 apply -f - -c
    printf '%s' '{"clientId":"shopping","protocol":"openid-connect"}' > shopping.json
    v2 apply -f shopping.json -c
    v2 create oidc invalid --login-flows STANDARD
    v2 delete taxes
    v2 delete shopping
    v2 get shopping
    exit 0
fi

login=(--server "$SERVER" --realm master)

# Arguments, before there is any server.
help; A
help; A --help
help; A -x
help; A help
for own in config create get update delete new-object get-roles add-roles remove-roles set-password; do help; A help "$own"; done
help; A help config credentials
help; A help config truststore
help; A help config nonsense
A help nonsense
A help --help
A nonsense
A creat
A --nonsense
A -h
help; A config
A config nonsense
for own in "config credentials" "config truststore" create get update delete new-object add-roles remove-roles set-password; do
    # shellcheck disable=SC2086
    { help; A $own; help; A $own --help; A $own --nonsense; }
done
help; A get-roles --help
for own in --server --realm --client --user --password --secret --keystore --storepass --keypass --alias --truststore --trustpass --config --token -r -a -q -h -s -d -F --format -o -l; do A get "$own"; done
for own in -f -b; do A create "$own"; done
for own in --uusername --uid --gname --gpath --gid --rname --rid --cclientid --cid --rolename --roleid; do A add-roles "$own"; done
A get realms extra
A get realms two extras
A get realms --limt 3
A get realms -l x
A get realms -l=x
A get realms -l1
A get realms -H=maybe
A get realms -c -c
A get realms -r a -r b
A get realms -r -r
A get realms -- -x
A get realms --format xml
A get realms -q broken
A get realms -h broken
A get realms --config a --no-config
A create realms -o -i
A create realms -f a -b b
A create realms -s broken
A create realms -s .a=b
A create realms -s 'a[x]=b'
A create realms -s 'a]=b'
A create realms -s 'a.=b'
A create realms -f /nonexistent
A create realms -s a=b -b '{}'
A update realms -m -n
A config credentials --server nonsense
A config credentials --server http://localhost:1
A config credentials --server http://localhost:1 --realm x --no-config
A config truststore /nonexistent
A config truststore --server x --delete
A config truststore /etc/passwd --delete
A config truststore --delete --trustpass x
A get-roles --uid a --uusername b
A get-roles --gid a --gname b
A get-roles --rid a --rname b
A get-roles --cid a --cclientid b
A get-roles --roleid a --rolename b
A get-roles --uid a --gid b
A get-roles --uid a --rid b
A get-roles --gid a --rid b
A get-roles --all --effective
A get-roles --all --available
A add-roles --uid x
A add-roles --rolename x
A remove-roles --rolename x
A remove-roles --uid x
A add-roles --uid x --gid y --rolename z
A set-password -p x
A set-password --username x --userid y
KC_CLI_PASSWORD=x A set-password

# Objects without a server.
A new-object -s a=b -s 'b.c=1' -s 'l[2]=true' -s 'l+=x' -s 'd=1.50' -s 'e=[]' -s 'f={}' -s "g='q'" -s 'h=1e3' -s 'i=12345678901234567890' -s 'n=null' -s 'k= x' -s 'z='
A new-object -c -s a=b -s 'o=[{"a":1},[2,3]]' -s 'h=1e30' -s 'd=0.00001' -s 'v=01' -s 'w=-0.0' -s 'big=100000000.5' -s 'u=é"/'
A new-object -s "a='x"
A new-object -s 'a."b.c"=x' -s 'a.d="y"'
echo '{"b" : 1.10, "a":1,"b":2}' > object.json
echo '[1,2]' > list.json
echo '{"a":' > broken.json
A new-object -f object.json
A new-object -f object.json -c
A new-object -f object.json -c -s c=1
A new-object -f list.json
A new-object -f list.json -s a=b
differs 'the JSON parser has its own words'; A new-object -f broken.json
A new-object -f /nonexistent
INPUT='{"x":1}' A new-object -f - -s y=2
A new-object -f -
{ printf '[0'; printf ',%s' {1..60000}; printf ']'; } > long.json
# shellcheck disable=SC2016 # The inner shell reads the variables.
step 'admin new-object for a reader that has enough' bash -c '$ADMIN new-object -f long.json | true; echo "${PIPESTATUS[0]}"'

# Without a session, and with a server that is away.
a get realms
differs 'ours says what to do'; A get realms --no-config --server "$SERVER"
differs 'Java names every address of the host'; A get realms --no-config --server http://localhost:1 --realm x --token t
A get realms --no-config --server http://localhost:1 --realm x --user u
differs 'Java names every address of the host'; A config credentials --config "$config" --server http://localhost:1 --realm x --user u --password p
a config credentials --status

# Logging in.
a config credentials "${login[@]}"
a get realms
a config credentials "${login[@]}" --user "$USER_NAME" --password wrong
a config credentials "${login[@]}" --user "$USER_NAME" --password "$USER_PASSWORD" --client nobody
a config credentials --server "$SERVER" --realm nowhere --user "$USER_NAME" --password "$USER_PASSWORD"
a config credentials "${login[@]}" --user "$USER_NAME"
a config credentials "${login[@]}" --client admin-cli
KC_CLI_PASSWORD=$USER_PASSWORD a config credentials "${login[@]}" --user "$USER_NAME"
step 'the rights of the file' stat -c %a "$config"
a config credentials --status
a config credentials "${login[@]}" --user "$USER_NAME" --password "$USER_PASSWORD"

# Realms.
a create realms -s realm=walk -s enabled=true
a create realms -s realm=walk -s enabled=true
a create realms -s realm=walk2 -i
a create realms -s realm=walk3 -o --fields realm,enabled
a create realms -b '{"realm":"walk4"}'
a create realms -b '{"realm":'
unordered; a get realms --fields realm,enabled
a get realms/walk --fields realm,enabled,accessTokenLifespan
a get realms/walk --fields 'realm,smtpServer(*)' -c
unordered; a get realms --fields realm,enabled --format csv
unordered; a get realms --fields realm,enabled --format csv --noquotes
a get realms/walk --fields 'a('
a get realms/walk --fields ''
a get realms/nowhere
a update realms/walk -s accessTokenLifespan=77 -s 'attributes.color=red'
a get realms/walk --fields 'accessTokenLifespan,attributes(color)'
a update realms/walk -d attributes.color -s displayName=Walk -o --fields displayName,accessTokenLifespan
a update realms/walk -s 'accessTokenLifespan=nonsense'
echo '{"displayName":"From a file"}' > realm.json
a update realms/walk -f realm.json -m -s 'displayNameHtml=<b>x</b>'
a get realms/walk --fields displayName,displayNameHtml,accessTokenLifespan
a update realms/walk -f realm.json
a delete realms/walk2
a delete realms/walk3
a delete realms/walk4
a delete realms/walk4
a get serverinfo --fields 'nonsense'

# Users, and the ways to show them.
a create users -r walk -s username=ann -s enabled=true -s email=ann@example.org
a create users -r walk -s username=ann -s enabled=true
a create users -r walk -s username=bob -s enabled=true -s 'attributes.team=["red","blue"]' -i
bob=$(answer)
INPUT='{"username":"cat","enabled":true}' a create users -r walk -f - -o --fields username,enabled
a get users -r walk --fields username,enabled,email
a get users -r walk -q username=ann -q exact=true --fields username
a get users -r walk -o 1 -l 1 --fields username
a get users -r walk --offset 1 --limit 5 --fields username --format csv --noquotes
a get users/count -r walk
a get users -r walk --fields 'username,nothing' --format csv
a get users -r walk --fields username --format CSV -q search=an
a get "users/$bob" -r walk --fields '*,-id,-createdTimestamp,-access'
a get "users/$bob" -r walk --fields 'username,attributes(*)'
a update "users/$bob" -r walk -s firstName=Bob -s 'emailVerified=true'
a get "users/$bob" -r walk --fields firstName,emailVerified,username
a update "users/$bob" -r walk -b '{"lastName":"Builder"}'
a update "users/$bob" -r walk -s lastName=B -n -o --fields lastName
a update "users/nobody" -r walk -s lastName=B
a create users -r walk -b '<user/>' -h 'Content-Type=application/xml'
a get users -r walk -h 'Accept=application/json' --fields username
a get "users/$bob" -r walk -a "$SERVER/admin" --fields username
a get "$SERVER/admin/realms/walk/users/$bob" --fields username
a get "users/$bob" -r walk -a "$SERVER/admin/" --fields username

# Passwords.
a set-password -r walk --username ann --new-password one
a set-password -r walk --userid "$bob" -p two -t
KC_CLI_PASSWORD=three a set-password -r walk --username bob
a set-password -r walk --username nobody -p x
a set-password -r walk --userid nobody -p x
a set-password -r walk --username ann
a get "users/$bob" -r walk --fields requiredActions
a update "users/$bob/reset-password" -r walk -s type=password -s value=four -s temporary=true -n

# Groups, clients and roles.
a create groups -r walk -s name=Admins -i
group=$(answer)
a create groups -r walk -b '{"name":"Others"}'
a create clients -r walk -s clientId=shop -s 'redirectUris=["http://localhost/*"]' -i
shop=$(answer)
a create clients -r walk -s clientId=shop
a get clients -r walk -q clientId=shop --fields 'clientId,redirectUris'
a get "clients/$shop" -r walk --fields 'clientId,protocolMappers(name)' --format csv
a create roles -r walk -s name=reader
a create roles -r walk -s name=reader
a create roles -r walk -s name=writer -s 'description=Can write' -o --fields name,description
a create "clients/$shop/roles" -r walk -s name=buyer
a get roles -r walk --fields name -q search=er
a get-roles -r walk --rolename reader --fields name,composite
a get-roles -r walk --rolename nothing
a get-roles -r walk --cclientid shop --fields name
a get-roles -r walk --cid "$shop" --rolename buyer --fields name
a get-roles -r walk --cclientid nothing
unordered; a get-roles -r walk --uusername ann --fields name
a get-roles -r walk --uusername nobody
a add-roles -r walk --uusername ann --rolename reader --rolename writer
a add-roles -r walk --uid "$bob" --cclientid shop --rolename buyer
a add-roles -r walk --uusername ann --rolename nothing
a add-roles -r walk --uusername ann --roleid nothing
a add-roles -r walk --gname Admins --rolename reader
a add-roles -r walk --gid "$group" --cid "$shop" --rolename buyer
a add-roles -r walk --gpath /Others --rolename writer
a add-roles -r walk --gname Nothing --rolename writer
a add-roles -r walk --rname reader --rolename writer
a add-roles -r walk --rname nothing --rolename writer
a add-roles -r walk --rname reader --cclientid shop --rolename buyer
unordered; a get-roles -r walk --uusername ann --format csv --fields name
unordered; a get-roles -r walk --uusername ann --effective --fields name
a get-roles -r walk --uid "$bob" --cclientid shop --fields name
a get-roles -r walk --uid "$bob" --cclientid shop --effective --fields name
a get-roles -r walk --uid "$bob" --cclientid shop --available --fields name
a get-roles -r walk --uid "$bob" --all --fields 'clientMappings(shop(mappings(name)))'
unordered; a get-roles -r walk --uusername bob --available --fields name
a get-roles -r walk --gname Admins --fields name
a get-roles -r walk --gid "$group" --cclientid shop --fields name
a get-roles -r walk --gpath /Others --effective --fields name
a get-roles -r walk --rname reader --fields name
a get-roles -r walk --rname reader --cclientid shop --fields name
unordered; a get-roles -r walk --rname reader --all --fields name
a get-roles -r walk --rname reader --available
a get-roles -r walk --rname reader --effective
a remove-roles -r walk --uusername ann --rolename writer
a remove-roles -r walk --uid "$bob" --cclientid shop --rolename buyer
a remove-roles -r walk --gname Admins --rolename reader
a remove-roles -r walk --gid "$group" --cid "$shop" --rolename buyer
a remove-roles -r walk --rname reader --rolename writer
a remove-roles -r walk --uusername ann --rolename nothing
unordered; a get-roles -r walk --uusername ann --fields name
a delete "roles/writer" -r walk
a delete "roles/writer" -r walk
a get "clients/$shop/installation/providers/keycloak-oidc-keycloak-json" -r walk --fields realm,resource
a get "clients/$shop/installation/providers/nothing" -r walk
a create "clients-initial-access" -r walk -s count=5 -s expiration=600 -o --fields count
a create "clients-initial-access" -r walk -s count=5 -s expiration=600 -o --fields token
initial=$(answer | sed "s/.*: \"//; s/\".*//")

# One login for one command.
A get realms/walk --no-config "${login[@]}" --user "$USER_NAME" --password "$USER_PASSWORD" --fields realm
A get realms/walk --no-config "${login[@]}" --user "$USER_NAME" --password wrong
differs 'one login is enough for both requests'; A get-roles --no-config "${login[@]}" --user "$USER_NAME" --password "$USER_PASSWORD" -r walk --rolename reader --fields name
a create clients -s clientId=robot -s publicClient=false -s serviceAccountsEnabled=true -s standardFlowEnabled=false -s secret=robot-secret
a config credentials "${login[@]}" --client robot --secret wrong
A get realms/walk --no-config "${login[@]}" --client robot --secret robot-secret
KC_CLI_CLIENT_SECRET=robot-secret a config credentials "${login[@]}" --client robot
a config credentials --status
a get realms/walk
A get realms/walk --server "$SERVER" --realm master --token nonsense --no-config
a config credentials "${login[@]}" --user "$USER_NAME" --password "$USER_PASSWORD"
a config truststore object.json
a config truststore --delete
a get realms/walk --fields realm

# Client registration.
help; R
help; R --help
for own in config create get update delete attrs update-token; do help; R help "$own"; done
for own in credentials initial-token registration-token truststore; do help; R help config "$own"; help; R config "$own"; help; R config "$own" --help; R config "$own" --nonsense; done
for own in create get update delete update-token; do help; R "$own"; help; R "$own" --help; R "$own" --nonsense; done
R help nonsense
R nonsense
R attrs
R attrs -e oidc
R attrs -e saml2
R attrs -e nonsense
R attrs protocolMappers
R attrs protocolMappers.config
R attrs authorizationSettings.resources
R attrs authorizationSettings.scopes
R attrs jwks.keys -e oidc
R attrs nonsense
R attrs a b
R create -s a
R create -s a=b
R create -s redirectUris=x
R create -s 'redirectUris[0]=x'
R create -s notBefore=x
R create -s attributes.x=y
R create -s clientId=x -o -i
R create -e saml2 -s a=b
R create -f /nonexistent
differs 'the message names no Java class'; R create -e nonsense -s clientId=x
echo '{"clientId":"filed","nonsense":1}' > strange.json
echo '{"clientId":"filed"}' > client.json
echo '{"client_name":"oidc"}' > oidc.json
echo 'nonsense' > nonsense.txt
R create -f strange.json
R create -f strange.json -e default
R create -f client.json -e oidc
R create -f oidc.json -e default
R create -f nonsense.txt
R get -e nonsense x
R update x
R update -s a=b
R update x -s a
R update x -s enabled=true -e saml2
R config credentials --status
R config initial-token t
R config initial-token t --realm x --user u
R config registration-token t
R config registration-token t --server http://localhost:1
R config registration-token t --server http://localhost:1 --realm x
R config registration-token t --server http://localhost:1 --realm x --client c --user u
r get x
r create -s clientId=x
at=(--server "$SERVER" --realm walk)
r create -s clientId=first "${at[@]}"
r create -s clientId=first "${at[@]}" -t "$initial"
r get first "${at[@]}" -t nonsense
r config initial-token "$initial" "${at[@]}"
r create -s clientId=second -i
unordered; r create -f client.json -s 'redirectUris=["http://localhost/*"]' -o
r create -f client.json
INPUT='{"client_name":"by OIDC","redirect_uris":["http://localhost/*"]}' r create -f - -i
oidc=$(answer)
unordered; r get filed
unordered; r get filed -c
r get filed -e install
unordered; r get "$oidc" -e oidc
r get nobody
r update filed -s enabled=false -s 'redirectUris+=http://other/*'
unordered; r update filed -s 'attributes.color=red' -o
unordered; r update filed -d redirectUris -o
r update filed -f client.json
unordered; r update filed -f client.json -m -s name=Filed -o -c
unordered; r update "$oidc" -e oidc -s client_name=changed -o
r update filed -s 'nonsense=1'
r delete second
r delete second
r config registration-token nonsense "${at[@]}" --client filed
r get filed
r config registration-token --delete "${at[@]}" --client filed
r get filed
r config initial-token --delete "${at[@]}"
r create -s clientId=third
r config credentials "${login[@]}" --user "$USER_NAME" --password "$USER_PASSWORD"
unordered; r create -s clientId=walker -o --server "$SERVER" --realm master
r update-token walker
unordered; r get walker
r update-token nobody
r delete walker
r config credentials "${login[@]}" --user "$USER_NAME" --password wrong
r config truststore /nonexistent
step 'the rights of the file' stat -c %a "$register"
a delete realms/walk
a delete "clients/$(a get clients -q clientId=robot --fields id --format csv --noquotes; answer)"
