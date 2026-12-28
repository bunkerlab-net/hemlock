#!/usr/bin/env bash
# Exercise a local Hemlock binary and read Chromium's accessibility tree over its DevTools pipe.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-18941}
declare run url password reply
# shellcheck disable=SC1091 # The driver is checked as a file of its own.
. scripts/console-browser.sh

export HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=$password
count=${REALMS:-12}
PASSWORD="$password" jq -n '{realm:"ward0001", enabled:true, sslRequired:"none",
    internationalizationEnabled:true, supportedLocales:["en", "ar"], defaultLocale:"en",
    users:[{username:"ada", enabled:true, firstName:"Ada", lastName:"Gardner", email:"ada@example.org", emailVerified:true,
        clientRoles:{"realm-management":["view-users"]}, credentials:[{type:"password",value:env.PASSWORD,temporary:false}]}]}' >"$run/import/ward0001-realm.json"
for ((i=2; i<=count; i++)); do
    printf -v name 'ward%04d' "$i"
    printf '{"realm":"%s","enabled":true,"components":{"org.keycloak.keys.KeyProvider":[{"name":"curve","providerId":"ecdsa-generated"}]}}\n' "$name" >"$run/import/$name-realm.json"
done
SERVER_TIMEOUT=620 START_TIMEOUT=510 launch master
attach
desktop
call Emulation.setCPUThrottlingRate '{"rate":4}'
page=${url%/realms}/admin/master/console/
sign_in "$page" admin
await_text '^heading.*Welcome to master'
report_ready Admin
shot admin-home
tab_to '^button.*Select realm'
key Enter 13
await_text '^button.*ward0001'
shot admin-realms
tab_to '^button.*Next'
key Enter 13
await_text '^button.*ward0010'
printf -v last 'ward%04d' "$count"
tab_to '^textbox.*Search by name'
replace_text "$last"
await_text "^button.*$last"
start=$SECONDS
while grep -q ward0010 "$run/tree"; do
    if (( SECONDS - start >= 8 )); then shot failure; exit 1; fi
    tree >"$run/tree"
done
tab_to "^button.*$last"
key Enter 13
await_text "^heading.*Welcome to $last"
call Page.getNavigationHistory
address=$(jq -er '.result | .entries[.currentIndex].url' <<<"$reply")
[[ $address == "$page#/$last" ]]
printf 'Opening the shared address: %s\n' "$address"
attach
desktop
call Page.navigate "{\"url\":\"$address\"}"
await_text "^heading.*Welcome to $last"
shot admin-switched
call Network.clearBrowserCookies
printf 'Signing in as a user viewer\n'
sign_in "${url%/realms}/admin/ward0001/console/" ada
await_text '^heading.*Welcome to ward0001'
if grep -Eq '^button.*(Clients|Manage realms|Realm roles|Select realm)' "$run/tree"; then exit 1; fi
shot admin-restricted
tab_to '^button.*Users'
key Enter 13
await_text '^button.*ada'
shot admin-users
attach
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
call Page.navigate "{\"url\":\"${url%/realms}/admin/ward0001/console/?kc_locale=ar#/ward0001/users\"}"
await_text '^button.*ada'
shot admin-rtl
