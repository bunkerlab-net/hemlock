#!/usr/bin/env bash
# Records how the token endpoint of Keycloak 26.8.4 answers to names and passwords, for the tests of
# `vein`. Run it again when the reference version changes, and read the difference. Needs Docker,
# curl, jq 1.7 and OpenSSL.
#
# It writes packages/vein/testdata/passwords.json: the realm, and one request on each line with the
# answer and the events. Of a token it keeps only that there was one. The secrets in it protect nothing.
set -euo pipefail

image=quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165
cd "$(dirname "$0")/.."
out=packages/vein/testdata/passwords.json
name="hemlock-record-passwords-$$"
work=$(mktemp -d)

cleanup() {
    docker rm --force --volumes "$name" > /dev/null 2>&1 || true
    rm "${work:?}"/*
    rmdir "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The container's own time limit removes it if this script is killed.
docker run --detach --rm --name "$name" --memory 1g --publish 127.0.0.1::8080 \
    --env KC_BOOTSTRAP_ADMIN_USERNAME=gardener --env KC_BOOTSTRAP_ADMIN_PASSWORD=gardener \
    --entrypoint timeout "$image" 900 /opt/keycloak/bin/kc.sh start-dev > /dev/null
host="http://127.0.0.1:$(docker port "$name" 8080/tcp | sed -n '1s/.*://p')"
tries=0
until curl --silent --fail --max-time 2 --output /dev/null "$host/realms/master"; do
    tries=$((tries + 1))
    if [ "$tries" -gt 180 ]; then docker logs --tail 30 "$name" >&2; exit 1; fi
    sleep 1
done

# admin METHOD PATH [JSON]. It has to succeed.
admin() {
    local pass status
    pass=$(curl --silent --fail "$host/realms/master/protocol/openid-connect/token" \
        --data grant_type=password --data client_id=admin-cli --data username=gardener --data password=gardener | jq --raw-output .access_token)
    status=$(curl --silent --request "$1" "$host/admin/realms$2" --output "$work/admin" --write-out '%{http_code}' \
        --header "Authorization: Bearer $pass" ${3:+--header "Content-Type: application/json" --data "$3"})
    case $status in 2*) ;; *) echo "$1 $2 gave $status: $(< "$work/admin")" >&2; exit 1 ;; esac
}

otp='a secret of 20 bytes'
realm=$(jq --null-input --arg otp "$otp" '
def user($name; $more): {id: "u-\($name)", username: $name, enabled: true, emailVerified: true, email: "\($name)@example.org", firstName: $name, lastName: "Lee", credentials: [{type: "password", value: "pw"}]} + $more;
def client($id; $more): {id: $id, clientId: $id, protocol: "openid-connect", enabled: true, publicClient: true, fullScopeAllowed: true, directAccessGrantsEnabled: true, redirectUris: ["http://app.example/*"], webOrigins: ["http://app.example"]} + $more;
{
    realm: "ward", enabled: true, sslRequired: "none", eventsEnabled: true, enabledEventTypes: ["LOGIN", "LOGIN_ERROR", "USER_DISABLED_BY_TEMPORARY_LOCKOUT", "USER_DISABLED_BY_TEMPORARY_LOCKOUT_ERROR"],
    bruteForceProtected: true, permanentLockout: false, failureFactor: 3, waitIncrementSeconds: 600, maxFailureWaitSeconds: 900, maxDeltaTimeSeconds: 43200,
    quickLoginCheckMilliSeconds: 0, minimumQuickLoginWaitSeconds: 60,
    clients: [
        client("app"; {}), client("strict"; {directAccessGrantsEnabled: false}), client("shy"; {consentRequired: true}), client("basic"; {}),
        client("robot"; {publicClient: false, secret: "s", serviceAccountsEnabled: true})
    ],
    users: [
        user("ann"; {}), user("gone"; {enabled: false}), user("busy"; {requiredActions: ["UPDATE_PASSWORD"]}), user("lou"; {}), user("bare"; {credentials: []}),
        user("otto"; {credentials: [{type: "password", value: "pw"}, {id: "c-otto", type: "otp", userLabel: "phone", secretData: ({value: $otp} | tojson),
            credentialData: ({subType: "totp", digits: 6, counter: 0, period: 30, algorithm: "HmacSHA1"} | tojson)}]})
    ]
}')
admin POST "" "$realm"
admin PUT /ward/authentication/required-actions/VERIFY_PROFILE '{"alias":"VERIFY_PROFILE","name":"Verify Profile","providerId":"VERIFY_PROFILE","enabled":false,"defaultAction":false,"priority":100,"config":{}}'
# The client `basic` takes the name and the password from a header.
admin POST /ward/authentication/flows '{"alias":"header","providerId":"basic-flow","topLevel":true,"builtIn":false}'
admin POST /ward/authentication/flows/header/executions/execution '{"provider":"http-basic-authenticator"}'
admin GET /ward/authentication/flows/header/executions
admin PUT /ward/authentication/flows/header/executions "$(jq '.[0] | .requirement = "REQUIRED"' "$work/admin")"
admin GET /ward/authentication/flows
admin PUT /ward/clients/basic "$(jq --argjson realm "$realm" '(.[] | select(.alias == "header").id) as $flow | ($realm.clients[] | select(.id == "basic")) + {authenticationFlowBindingOverrides: {direct_grant: $flow}}' "$work/admin")"

# The code of the authenticator app for this moment.
code() {
    local step hash offset
    step=$(printf '%016x' $(($(date +%s) / 30)))
    hash=$(printf '%s' "$step" | basenc --base16 --decode --ignore-garbage 2> /dev/null | openssl dgst -sha1 -mac HMAC -macopt "key:$otp" | sed 's/.* //')
    offset=$((16#${hash:39:1} * 2))
    printf '%06d' $(((16#${hash:offset:8} & 0x7fffffff) % 1000000))
}

: > "$work/steps"
# ask CLIENT [-h HEADER]... NAME=VALUE... `@code` stands for the code of the app.
ask() {
    local client=$1 arguments=() headers=() pairs=() pair status
    shift
    pairs=("client_id=$client")
    if [ "$client" = robot ]; then pairs+=(client_secret=s); fi
    pairs+=(grant_type=password)
    while [ $# -gt 0 ]; do
        case $1 in -h) headers+=("$2"); arguments+=(--header "$2"); shift 2 ;; *) pairs+=("$1"); shift ;; esac
    done
    for pair in "${pairs[@]}"; do arguments+=(--data-urlencode "${pair/@code/$(code)}"); done
    status=$(curl --silent "$host/realms/ward/protocol/openid-connect/token" --output "$work/answer" --dump-header "$work/headers" --write-out '%{http_code}' "${arguments[@]}")
    { jq . "$work/answer" 2> /dev/null || jq --raw-input --slurp . "$work/answer"; } > "$work/shown"
    [ -s "$work/shown" ] || echo '""' > "$work/shown"
    # The lock is counted beside the request.
    sleep 1
    admin GET "/ward/events?max=100"
    mv "$work/admin" "$work/events"
    admin DELETE /ward/events
    tr -d '\r' < "$work/headers" | jq --raw-input --slurp '[splits("\n") | select(test("^(content-type|cache-control|pragma|www-authenticate|access-control-[a-z-]+|set-cookie):"; "i")) | [(.[:index(":")] | ascii_downcase), .[index(":") + 2:]]]' > "$work/kept"
    jq --null-input --compact-output --argjson status "$status" --slurpfile body "$work/shown" --slurpfile kept "$work/kept" --slurpfile events "$work/events" \
        --argjson headers "$(printf '%s\n' "${headers[@]:-}" | jq --raw-input . | jq --slurp --compact-output 'map(select(. != ""))')" \
        --argjson form "$(for pair in "${pairs[@]}"; do jq --null-input --compact-output --arg pair "$pair" '$pair | [.[:index("=")], .[index("=") + 1:]]'; done | jq --slurp --compact-output .)" '
        {form: $form, headers: $headers, status: $status, kept: $kept[0], body: (if $status == 200 then ($body[0] | keys) else $body[0] end),
         events: ([$events[0][] | {type, clientId, userId, hasSession: (.sessionId != null), error, details: (.details // {} | with_entries(if .key | test("_id$") then .value = "" else . end))} | del(..|nulls)] | reverse)}' >> "$work/steps"
}
basic() { printf 'Authorization: Basic %s' "$(printf '%s' "$1" | base64 --wrap 0)"; }

admin DELETE /ward/events
ask app username=ann password=pw
ask app username=ann password=pw scope=openid -h "Origin: http://app.example"
ask app username=ann password=pw -h "Origin: http://evil.example"
ask app "username= ann@example.org " password=pw
ask app username=ANN password=pw
ask app username=ann password=wrong
ask app username=nobody password=pw
ask app password=pw
ask app username=ann
ask app username=bare password=pw
ask app username=service-account-robot password=pw
ask app username=gone password=pw
ask app username=gone password=wrong
ask app username=busy password=pw
ask app username=busy password=wrong
ask app username=otto password=pw
ask app username=otto password=wrong totp=@code
ask app username=otto password=pw totp=@code
ask app username=otto password=pw totp=@code
ask app username=otto password=pw totp=000000
ask app username=ann password=pw scope=bogus
ask app username=ann password=pw "scope=openid offline_access"
ask app username=ann username=lou password=pw
ask strict username=ann password=pw
ask shy username=ann password=wrong
ask robot username=ann password=pw
ask robot username=ann password=pw -h "$(basic ann:pw)"
ask basic
ask basic -h "$(basic ann:pw)"
ask basic -h "$(basic ann:wrong)"
ask basic -h "$(basic nobody:pw)"
ask basic username=ann password=pw
# The third failure locks the user, and then the right password does not help.
ask app username=lou password=wrong
ask app username=lou password=wrong
ask app username=lou password=wrong
ask app username=lou password=pw
ask app username=lou password=wrong

{
    echo '{"realm":'
    jq --compact-output . <<< "$realm"
    echo ',"steps":'
    jq --slurp --raw-output '"[", (to_entries[] | (if .key > 0 then "," else "" end) + (.value | tojson)), "]"' "$work/steps"
    echo '}'
} > "$out"
echo "passwords.json: $(wc -l < "$work/steps") steps"
