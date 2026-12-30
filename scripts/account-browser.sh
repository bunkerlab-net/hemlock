#!/usr/bin/env bash
# Exercise a local Hemlock binary and read Chromium's accessibility tree over its DevTools pipe.
set -euo pipefail
cd "$(dirname "$0")/.."
declare run url password
# shellcheck disable=SC1091 # The driver is checked as a file of its own.
. scripts/console-browser.sh
for lang in en ar de; do
    PASSWORD="$password" jq -n --arg lang "$lang" --slurpfile seed packages/stem/testdata/master.json \
        --slurpfile keys packages/heart/testdata/walks/keys.json --slurpfile codes packages/heart/testdata/walks/choice.json '
        ($keys[0].realm.users | map(.credentials[] | select(.userLabel == "Blue" or .userLabel == "Red" or .userLabel == "Phone"))) as $keys |
        ($codes[0].realm.users[0].credentials | map(select(.type != "password"))) as $codes |
        {
        realm:$lang, displayName:"Hemlock", enabled:true, sslRequired:"none", internationalizationEnabled:true,
        userManagedAccessAllowed:($lang=="en"), organizationsEnabled:($lang=="en"),
        authenticatorConfig:($seed[0].authenticatorConfig | map(del(.id))),
        authenticationFlows:($seed[0].authenticationFlows | map(del(.id) |
          if .alias == "forms" then .authenticationExecutions |= map(select(.authenticator == "auth-username-password-form"))
          elif .alias == "Browser - Conditional 2FA" then
            .authenticationExecutions |= (map(if .requirement == "DISABLED" then .requirement = "ALTERNATIVE" else . end)
            + [{authenticator:"webauthn-authenticator-passwordless", requirement:"ALTERNATIVE", priority:60}])
          else . end)),
        identityProviders:[
          {alias:"research",providerId:"oidc",displayName:"Research Hub",enabled:true,config:{}},
          {alias:"work",providerId:"oidc",displayName:"Work",enabled:true,config:{}},
          {alias:"school",providerId:"oidc",displayName:"School",enabled:true,config:{}}
        ],
        groups:[{name:"College", subGroups:[{name:"Mathematics"},{name:"Physics"}]},{name:"Library"}],
        clients:[{clientId:"catalogue", name:"Catalogue", description:"Search the library", enabled:true,
          consentRequired:true, alwaysDisplayInConsole:true, protocol:"openid-connect",publicClient:true}],
        supportedLocales:["en","ar","de"], defaultLocale:$lang, users:[
            {username:"ada", enabled:true, email:"ada@example.org", emailVerified:true,
             firstName:"Ada", lastName:"Lovelace", clientRoles:{account:["manage-account"]},
             groups:["/College/Mathematics","/College/Physics","/Library"],
             clientConsents:[{clientId:"catalogue", grantedClientScopes:["email","profile"]}],
             federatedIdentities:[{identityProvider:"research", userId:"a1", userName:"ada.research"}],
             credentials:([{type:"password", value:env.PASSWORD, temporary:false}] + $keys + $codes)},
            (["keeper","fay","ben","cal"][] as $user |
              {username:$user,enabled:true,email:($user+"@example.org"),emailVerified:true,firstName:$user,lastName:"Test",
               clientRoles:(if $user=="keeper" then {"realm-management":["realm-admin"]} else {account:["manage-account"]} end),
               credentials:[{type:"password",value:env.PASSWORD,temporary:false}]})
        ]
    }' >"$run/import/$lang-realm.json"
done
BROWSER_TIMEOUT=360 SERVER_TIMEOUT=480 launch en

# The owner, two requests and an unshared user are independent of the browser sessions below.
seed_resources() {
    local token admin client secret settings pat person album name org owner
    token=$url/en/protocol/openid-connect/token
    admin=${url%/realms}/admin/realms/en
    secret=$(openssl rand -hex 20)
    local auth
    auth=$(curl -fsS "$token" -d "grant_type=password&client_id=admin-cli&username=keeper&password=$password" | jq -er .access_token)
    api() { curl -fsS -H "Authorization: Bearer $auth" -H 'Content-Type: application/json' "$@"; }
    api "$admin/clients" -d "{\"clientId\":\"gallery\",\"secret\":\"$secret\",\"serviceAccountsEnabled\":true,\"authorizationServicesEnabled\":true}"
    client=$(api "$admin/clients?clientId=gallery" | jq -er '.[0].id')
    owner=$(api "$admin/users?username=ada" | jq -er '.[0].id')
    settings=$admin/clients/$client/authz/resource-server
    for name in read write; do api "$settings/scope" -d "{\"name\":\"$name\"}" -o /dev/null; done
    album=$(api "$settings/resource" -d "{\"name\":\"Album\",\"ownerManagedAccess\":true,\"owner\":{\"id\":\"$owner\"},\"scopes\":[{\"name\":\"read\"},{\"name\":\"write\"}]}" | jq -er ._id)
    pat=$(curl -fsS "$token" -d "grant_type=client_credentials&client_id=gallery&client_secret=$secret" | jq -er .access_token)
    for person in ben cal; do
        curl -fsS "$url/en/authz/protection/permission/ticket" -H "Authorization: Bearer $pat" -H 'Content-Type: application/json' \
            -d "{\"resource\":\"$album\",\"scopeName\":\"write\",\"requesterName\":\"$person\",\"granted\":false}" -o /dev/null
    done
    api "$admin/organizations" -d '{"name":"Foundry","domains":[{"name":"foundry.example"}]}'
    org=$(api "$admin/organizations" | jq -er '.[0].id')
    api "$admin/organizations/$org/members" -d "\"$owner\""
}
seed_resources
login() {
    local page="$url/$1/account/?kc_locale=$1"
    if [[ ${2:-} == account ]]; then
        page="$url/$1/protocol/openid-connect/auth?client_id=account&response_type=code&scope=openid&redirect_uri=$url/$1/account/"
    fi
    sign_in "$page" ada
    if [[ ${2:-} == offline ]]; then
        local event request
        while IFS= read -r -d '' -t 10 event <&6; do
            [[ $event == *'"method":"Fetch.requestPaused"'* ]] || continue
            request=$(jq -er '.params.requestId' <<<"$event")
            break
        done
        shot loading
        call Fetch.failRequest "{\"requestId\":\"$request\",\"errorReason\":\"InternetDisconnected\"}"
        call Fetch.disable
        await_text '^button.*Try [Aa]gain'
        shot offline
        tab_to '^button.*Try [Aa]gain'
        key Enter 13
        grep -q 'Could not connect' .tmp/shots/offline.txt
    fi
    await_text $'^textbox\t.*\tada@example.org\t'
    if [[ ${2:-} == account ]]; then
        report_ready Account
    fi
}
confirm() {
    tab_to "^button.*$1"
    key Enter 13
    await_text '^button.*Confirm'
    tab_to '^button.*Confirm'
    key Enter 13
    await_text "$2"
}
navigate() {
    tab_to "^button.*$1"
    key Enter 13
    await_text "^heading.*$1.*true$"
    await_text "$2"
}
attach
for agent in 'X11; Linux x86_64) Firefox/148.0' 'iPhone; CPU iPhone OS 18_0) Version/18.0 Mobile Safari/604.1' \
             'Windows NT 10.0) Edg/148.0' 'Android 15) Chrome/150.0 Mobile'; do
    call Emulation.setUserAgentOverride "{\"userAgent\":\"Mozilla/5.0 ($agent\"}"
    login en account
    call Network.clearBrowserCookies
done
call Emulation.setUserAgentOverride '{"userAgent":""}'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
call Emulation.setCPUThrottlingRate '{"rate":4}'
call Fetch.enable "{\"patterns\":[{\"urlPattern\":\"$url/en/account\",\"resourceType\":\"Fetch\"}]}"
login en offline
shot phone
call Emulation.setCPUThrottlingRate '{"rate":1}'
call Emulation.setDeviceMetricsOverride '{"width":1280,"height":800,"deviceScaleFactor":1,"mobile":false}'
shot desktop
tab_to '^textbox.*Email'
shot focus
replace_text invalid
tab_to '^button.*Save'
key Enter 13
await_text '^textbox.*Email.*:'
shot invalid
tab_to '^textbox.*Email'
replace_text ada@example.org
tab_to '^textbox.*First name'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
replace_text 'AugustaAdaKingCountessOfLovelaceAugustaAdaKingCountessOfLove'
await_text '^textbox.*CountessOfLove'
shot long-name
replace_text Augusta
await_text $'^textbox\tFirst name.*\tAugusta\ttrue'
call Emulation.setDeviceMetricsOverride '{"width":1280,"height":800,"deviceScaleFactor":1,"mobile":false}'
tab_to '^button.*Save'
await_text $'^button\tSave\t\ttrue'
key Enter 13
await_text 'Your account has been updated'
shot saved
navigate 'Signing in' 'Update Password'
await_text 'Blue'
await_text 'Red'
await_text 'Phone'
await_text 'Recovery codes'
screen_pair signing
navigate 'Device activity' 'Current session'
grep -Eq '^heading.*Firefox.*Linux' "$run/tree" || { printf 'Device activity lost the Firefox on Linux session\n' >&2; shot failure; exit 1; }
for _ in {1..6}; do
    key PageDown 34
    tree >"$run/tree"
    if grep -q 'Sign out all devices' "$run/tree"; then break; fi
done
await_text 'Sign out all devices'
tab_to '^button.*Sign out all devices'
key Enter 13
await_text '^button.*Confirm'
tab_to '^button.*Cancel'
key Enter 13
await_text 'Current session'
screen_pair devices
tab_to '^button.*Refresh the page'
key Enter 13
await_text 'Current session'
navigate 'Linked accounts' 'ada.research'
screen_pair linked
tab_to '^textbox.*Unlinked login providers'
replace_text School
await_text '^button.*Link account: School'
if grep -q 'Link account: Work' "$run/tree"; then exit 1; fi
tab_to '^button.*Unlink account: Research Hub'
key Enter 13
await_text '^button.*Confirm'
tab_to '^button.*Cancel'
key Enter 13
await_text '^button.*Unlink account: Research Hub'
navigate 'Applications' 'Catalogue'
tab_to '^button.*Application details for Catalogue'
key Enter 13
await_text 'Email address'
screen_pair applications
tall
tab_to '^button.*Remove access: Catalogue'
key Enter 13
await_text '^button.*Confirm'
tab_to '^button.*Cancel'
key Enter 13
await_text 'Catalogue'
desktop
navigate 'Groups' 'College/Mathematics'
screen_pair groups
tab_to '^(button|switch).*Direct membership'
key Enter 13
await_text 'College/Physics'
if grep -Eq $'^StaticText\t/College\t' "$run/tree"; then exit 1; fi
call Page.reload
await_text $'^StaticText\t/College\t'
navigate 'Personal info' 'Augusta'
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Page.reload
await_text $'^textbox\tFirst name.*\tAugusta\t$'
shot dark
zoom dark
desktop
navigate 'Signing in' 'Update Password'
tall
shot signing-dark
navigate 'Device activity' 'Current session'
shot devices-dark
confirm 'Sign out Firefox' 'Signed out Firefox'
if grep -q '^heading.*Firefox' "$run/tree"; then exit 1; fi
navigate 'Linked accounts' 'ada.research'
shot linked-dark
confirm 'Unlink account: Research Hub' 'Successfully unlinked account'
await_text '^button.*Link account: Research Hub'
navigate 'Applications' 'Catalogue'
tab_to '^button.*Application details for Catalogue'
key Enter 13
await_text 'Email address'
shot applications-dark
confirm 'Remove access: Catalogue' 'Successfully removed consent'
confirm 'End application session: Account' 'Ended the application session for Account'
navigate 'Groups' 'College/Physics'
shot groups-dark
desktop
call Emulation.setEmulatedMedia '{"features":[]}'
login ar
await_text $'^heading\tالبيانات الشخصية'
shot arabic
zoom arabic
desktop
navigate 'عملية تسجيل الدخول' 'إعداد طرق تسجيل الدخول'
tall
shot signing-arabic
navigate 'نشاط الأجهزة' 'الجلسة الحالية'
shot devices-arabic
navigate 'الحسابات المرتبطة' 'ada.research'
shot linked-arabic
navigate 'التطبيقات' 'Catalogue'
tab_to '^button.*تفاصيل التطبيق.*Catalogue'
key Enter 13
await_text 'لديه صلاحية وصول إلى'
shot applications-arabic
navigate 'المجموعات' 'College/Physics'
shot groups-arabic
desktop
login de
await_text $'^heading\tPersönliche'
zoom german

# Exercise resource ownership, a recipient, and both decisions on real UMA tickets.
desktop
call Network.clearBrowserCookies
login en
navigate Organizations 'Foundry'
screen_pair organizations
navigate Resources 'Album'
activate() { printf 'Choose %s\n' "$1"; tab_to "^button.*$1"; key Enter 13; await_text "$2"; }
activate 'Album' 'Accept: ben'
screen_pair resources
activate 'Accept: ben' 'Edit: ben'
activate 'Deny: cal' 'Resource successfully shared'
for _ in {1..60}; do
    tree >"$run/tree"
    if ! grep -Eq '(Accept|Deny): (ben|cal)' "$run/tree" && grep -q 'Edit: ben' "$run/tree"; then break; fi
done
if grep -Eq '(Accept|Deny): (ben|cal)|Edit: cal' "$run/tree"; then shot failure; exit 1; fi
activate 'Share: Album' 'Add users to share'
tab_to '^textbox.*Add users to share'
replace_text fay
tab_to '^(button|switch|checkbox).*read'
key Enter 13
activate 'Done' 'Edit: fay'
await_text 'Has access to: Album'
screen_pair resources-granted
for lang in de ar; do
    if [[ $lang == de ]]; then back=Zurück; list='Meine Ressourcen'; else back=رجوع; list='الموارد الخاص بي'; fi
    call Page.navigate "{\"url\":\"$url/en/account/resources?kc_locale=$lang\"}"
    await_text "^heading.*$list"
    activate Album "^button.*$back"
    screen_pair "resources-$lang"
    activate "$back" '^button.*Album'
done
call Network.clearBrowserCookies
sign_in "$url/en/account/?kc_locale=en" fay
await_text 'fay@example.org'
navigate Resources 'Shared with Me'
activate 'Shared with Me' 'Album'
activate 'Album' 'read'
screen_pair resources-received
if grep -Eq '^button.*Share: Album|^StaticText.*write' "$run/tree"; then exit 1; fi
call Network.clearBrowserCookies
login en
navigate Resources 'Album'
activate 'Album' 'Edit: fay'
activate 'Edit: fay' 'Done'
tab_to '^(button|switch|checkbox).*write'
key Enter 13
activate 'Done' 'Resource successfully updated'
await_text '^StaticText.*read, write'
activate 'Unshare all' '^button.*Confirm'
screen_pair resources-confirm
activate Confirm 'Resource successfully un-shared'
await_text '^button.*Share: Album'
for _ in {1..60}; do
    tree >"$run/tree"
    if ! grep -Eq '^button.*(Unshare all|Edit: (fay|ben))' "$run/tree"; then break; fi
done
if grep -Eq '^button.*(Unshare all|Edit: (fay|ben))' "$run/tree"; then shot failure; exit 1; fi
call Network.clearBrowserCookies
sign_in "$url/en/account/?kc_locale=en" fay
await_text 'fay@example.org'
navigate Resources 'Shared with Me'
activate 'Shared with Me' '^button.*My Resources'
await_text '^StaticText.*Resources: 0'
if grep -q 'Album' "$run/tree"; then shot failure; exit 1; fi
screen_pair resources-revoked
