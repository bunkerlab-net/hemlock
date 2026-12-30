#!/usr/bin/env bash
# Runs the Kerberos package against a real MIT Kerberos server: passwords, and tickets of `kinit` that curl
# and `gss-client` bring. Arguments go to the first `blood test`.
#
# It uses the programs that are installed and installs nothing. Without them it says NOT TESTED and fails.
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in krb5kdc kdb5_util kadmin.local kinit kvno gss-client curl; do
    if ! command -v "$tool" > /dev/null; then
        echo "NOT TESTED on MIT Kerberos: $tool is not installed" >&2
        exit 1
    fi
done
if [[ $(curl --version) != *SPNEGO* ]]; then
    echo "NOT TESTED on MIT Kerberos: curl has no SPNEGO" >&2
    exit 1
fi

mkdir -p .tmp
dir=$(mktemp -d "$PWD/.tmp/krb5.XXXXXX")
running=()
# Starts a program in the background. `timeout` passes a signal on to everything that the program started.
start() {
    "$@" &
    running+=("$!")
}
cleanup() {
    if [ "${#running[@]}" -gt 0 ]; then
        kill "${running[@]}" 2> /dev/null || true
        wait "${running[@]}" 2> /dev/null || true
    fi
    rm -rf "$dir"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

port=$((20000 + RANDOM % 10000))
door=$((port + 1))
# The last one keeps a list of used tickets out of the folder that all programs share.
export KRB5_CONFIG="$dir/krb5.conf" KRB5_KDC_PROFILE="$dir/kdc.conf" KRB5CCNAME="FILE:$dir/cache" KRB5RCACHEDIR="$dir"

# To use another server, replace this call. What it has to leave in the folder: `krb5.conf`, `keytab`, and a
# KDC with the users and services of krb5.sh. Its own time limit ends it if this script is killed.
start timeout 600 scripts/krb5.sh "$dir" "$port" 127.0.0.1 > "$dir/setup.log" 2>&1
kdc=${running[0]}

tries=0
until kinit john@EXAMPLE.ORG <<< secret > /dev/null 2>&1; do
    tries=$((tries + 1))
    if [ "$tries" -gt 60 ] || ! kill -0 "$kdc" 2> /dev/null; then
        echo "The KDC did not start" >&2
        cat "$dir/setup.log" >&2
        exit 1
    fi
    sleep 0.5
done
echo "Testing on MIT Kerberos, port $port"

# Blood would otherwise repeat the verdict of a run without a server.
export BLOOD_NO_VERDICT_CACHE=1 HEMLOCK_TEST_KRB5="$dir"
# A signal ends `wait`, but not a program in the foreground.
start timeout 300 blood test packages/valve --skip-tag door "$@"
wait "${running[1]}"

HEMLOCK_TEST_KRB5_DOOR=$door start timeout 280 blood test packages/valve -k "real clients" > "$dir/door.log" 2>&1
server=${running[2]}

# visit HOST [CURL OPTION...]
visit() {
    local host=$1
    shift
    curl --silent --show-error --max-time 10 --noproxy '*' --resolve "$host:$door:127.0.0.1" --negotiate --user : "$@" "http://$host:$door/"
}

# expect TEXT ANSWER
expect() {
    if [[ $2 != *"$1"* ]]; then
        echo "expected: $1" >&2
        echo "got: $2" >&2
        exit 1
    fi
    echo "ok: $1"
}

tries=0
until curl --silent --output /dev/null --max-time 2 --noproxy '*' "http://127.0.0.1:$door/"; do
    tries=$((tries + 1))
    if [ "$tries" -gt 240 ] || ! kill -0 "$server" 2> /dev/null; then
        echo "The door did not open" >&2
        cat "$dir/door.log" >&2
        exit 1
    fi
    sleep 0.5
done

# One service for each encryption.
for host in www small modern largest; do expect "welcome john@EXAMPLE.ORG" "$(visit "$host.example.org")"; done
expect "welcome john@EXAMPLE.ORG with a ticket" "$(visit www.example.org --delegation always)"
expect "refused Refusal.NoKey" "$(visit unknown.example.org)"

# A captured token is of no use a second time.
visit www.example.org --verbose --output /dev/null 2> "$dir/trace"
token=$(sed -n 's/^> Authorization: //p' "$dir/trace" | tr -d '\r' | tail -n 1)
expect "refused Refusal.Replayed" "$(curl --silent --max-time 10 --noproxy '*' --resolve "www.example.org:$door:127.0.0.1" --header "Authorization: $token" "http://www.example.org:$door/")"

# The service gets a new key. The old ticket still counts, and so does one for the new key.
kadmin.local -r EXAMPLE.ORG -q "ktadd -k $dir/keytab HTTP/www.example.org" > /dev/null 2>&1
expect "welcome john@EXAMPLE.ORG" "$(visit www.example.org)"
kinit john@EXAMPLE.ORG <<< secret > /dev/null
expect "welcome john@EXAMPLE.ORG" "$(visit www.example.org)"

# MIT Kerberos checks our proof, and with SPNEGO also how we negotiate.
greet() { gss-client -port "$door" "$@" 127.0.0.1 HTTP@www.example.org hello 2>&1 || true; }
expect "GSS_C_MUTUAL_FLAG" "$(greet)"
expect "GSS_C_MUTUAL_FLAG" "$(greet -spnego)"

# A user of another realm, over the trust between the two.
kinit mary@SALES.EXAMPLE.ORG <<< secret > /dev/null
expect "welcome mary@SALES.EXAMPLE.ORG" "$(visit www.example.org)"

# Somebody without a ticket is asked for one, and curl gives up.
kdestroy
expect "who are you" "$(visit www.example.org)"

curl --silent --max-time 5 --noproxy '*' "http://127.0.0.1:$door/quit" > /dev/null 2>&1 || true
wait "$server" || { cat "$dir/door.log" >&2; exit 1; }

# The whole login of the server, up to the code for the application.
kinit john@EXAMPLE.ORG <<< secret > /dev/null
HEMLOCK_TEST_KRB5_HALL=$dir start timeout 280 blood test packages/heart -k "real browsers" --timeout 90 > "$dir/hall.log" 2>&1
hall=${running[3]}
tries=0
until [ -s "$dir/hall" ]; do
    tries=$((tries + 1))
    if [ "$tries" -gt 1200 ] || ! kill -0 "$hall" 2> /dev/null; then cat "$dir/hall.log" >&2; exit 1; fi
    sleep 0.2
done
site=$(< "$dir/hall")
until curl --silent --output /dev/null --max-time 2 --noproxy '*' "http://127.0.0.1:$site/realms/hall"; do sleep 0.2; done
# browse JAR ADDRESS [CURL OPTION...] shows the head and the body.
browse() { local jar=$1 to=$2; shift 2; curl --silent --show-error --include --max-time 10 --noproxy '*' --resolve "www.example.org:$site:127.0.0.1" --cookie "$dir/$jar" --cookie-jar "$dir/$jar" "$@" "$to"; }
login="http://www.example.org:$site/realms/hall/protocol/openid-connect/auth?redirect_uri=http%3A%2F%2Fapp.example%2Fcb&response_type=code&scope=openid&state=s1&client_id"
ticket() { browse "$1" "$login=$2" --negotiate --user : "${@:3}"; }
expect "code=" "$(ticket john tickets)"
expect "WWW-Authenticate: Negotiate o" "$(ticket john2 tickets)"
expect "code=" "$(browse john "$login=app&prompt=none")"
expect "code=" "$(ticket john3 only)"
# The ticket takes the place of nothing else.
expect 'id="password"' "$(ticket john4 more)"
# Somebody of a realm that ours trusts, somebody whose name a local user has, and a used token.
kinit mary@SALES.EXAMPLE.ORG <<< secret > /dev/null
expect "code=" "$(ticket mary tickets)"
kinit lax@EXAMPLE.ORG <<< secret > /dev/null
expect 'id="password"' "$(ticket lax tickets)"
kinit john@EXAMPLE.ORG <<< secret > /dev/null
ticket john5 tickets --verbose --output /dev/null 2> "$dir/trace"
token=$(sed -n 's/^> Authorization: //p' "$dir/trace" | tr -d '\r' | tail -n 1)
expect 'id="password"' "$(browse thief "$login=tickets" --header "Authorization: $token")"
# Without a ticket the page goes on to the password.
kdestroy
page=$(ticket nobody tickets)
expect "HTTP/1.1 401" "$page"
expect "data-relay" "$page"
action() { sed -n 's/.*<form id="'"$1"'"[^>]* action="\([^"]*\)".*/\1/p' | sed -e 's/&amp;/\&/g' -e 1q; }
form=$(browse nobody "$(action kc-relay-form <<< "$page")" --data continue=CONTINUE)
expect 'id="password"' "$form"
# The Kerberos server also checks the password that somebody types.
form=$(browse nobody "$(action kc-form-login <<< "$form")" --data username=john --data password=pw)
expect 'id="password"' "$form"
expect "code=" "$(browse nobody "$(action kc-form-login <<< "$form")" --data username=john --data password=secret)"
expect "HTTP/1.1 401" "$(ticket nobody2 only)"
touch "$dir/over"
wait "$hall" || { cat "$dir/hall.log" >&2; exit 1; }
echo "Everything is tested on MIT Kerberos"
