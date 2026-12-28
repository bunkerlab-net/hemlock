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
    users:([{username:"ada", enabled:true, firstName:"Ada", lastName:"Gardner", email:"ada@example.org", emailVerified:true,
        clientRoles:{"realm-management":["view-users"]}, credentials:[{type:"password",value:env.PASSWORD,temporary:false}]},
        {username:"wilson", enabled:true, firstName:"Daniel", lastName:"Wilson", email:"daniel.wilson@example.org", emailVerified:true,
        clientRoles:{"realm-management":["realm-admin"]}, credentials:[{type:"password",value:env.PASSWORD,temporary:false}]}] +
        (["Alice Kim", "Amina Saad", "Ben Murphy", "Carla Petrov", "Diego Cano", "Emil Graf", "Farah Isa", "Grace Chang", "Hana Endo", "Ian Adams", "Julia Costa", "Kai Chan", "Laura Hill", "Lina Jouda", "Mateo Ruiz", "Nadya Ilyin", "Omar Yousef", "Paula Ortiz", "Riley Cruz", "Sam Jones", "Theo King", "Uma Jain", "Vera Perez", "Yara Nasser"] |
        map(split(" ") | {username:(.[0]|ascii_downcase), enabled:(.[0]!="Ben" and .[0]!="Lina"), firstName:.[0], lastName:.[1], email:((.[0]|ascii_downcase)+"@example.org"), emailVerified:true})))}' >"$run/import/ward0001-realm.json"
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
tab_to '^button.*master '
key Enter 13
await_text '^button.*ward0001'
shot admin-switcher
printf -v last 'ward%04d' "$count"
tab_to '^textbox.*Search by name'
replace_text "$last"
await_text "^button.*$last"
start=$SECONDS
while grep -q ward0001 "$run/tree"; do
    if (( SECONDS - start >= 8 )); then shot failure; exit 1; fi
    tree >"$run/tree"
done
tab_to "^button.*$last"
key Enter 13
await_text "^heading.*Welcome to $last"
call Page.getNavigationHistory
address=$(jq -er '.result | .entries[.currentIndex].url' <<<"$reply")
[[ $address == "$page#/$last" ]]
tab_to '^button.*Users'
key Enter 13
await_text '^textbox.*Search user'
tab_to "^button.*$last "
key Enter 13
await_text '^heading.*Recently used'
shot admin-recent
tab_to '^button.*ward0001'
key Enter 13
await_text '^switch.*Select ada'
await_text '^columnheader.*Username'
await_text '^cell.*alice@example.org'
shot users
tall
shot users-page
zoom users
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
await_text '^switch.*Select ada'
shot users-phone
attach
desktop
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Page.navigate "{\"url\":\"${page}#/ward0001/users\"}"
await_text '^switch.*Select ada'
shot users-dark
tab_to '^button.*admin '
key Enter 13
await_text '^button.*Manage account'
shot admin-person
attach
desktop
call Page.navigate "{\"url\":\"${page}#/ward0001/users\"}"
await_text '^switch.*Select ada'
tab_to '^switch.*Select alice'
key Enter 13
await_text '^button.*Delete .1.'
shot users-selected
attach
desktop
call Page.navigate "{\"url\":\"${page}#/ward0001/users\"}"
await_text '^switch.*Select ada'
tab_to '^textbox.*Search user'
replace_text 'nasser'
await_text '^switch.*Select yara'
shot users-search
attach
desktop
call Page.navigate "{\"url\":\"${page}#/ward0001/users\"}"
await_text '^switch.*Select ada'
tab_to '^button.*Create user'
key Enter 13
await_text '^textbox.*Username'
tall
await_text '^button.*Save'
shot users-create
tab_to '^textbox.*Username'
replace_text 'juniper'
tab_to '^textbox.*Email'
replace_text 'juniper@example.org'
tab_to '^textbox.*First name'
replace_text 'June'
tab_to '^textbox.*Last name'
replace_text 'Lake'
tab_to '^button.*Save'
key Enter 13
await_text '^switch.*Select juniper'
shot users-created
attach
desktop
call Page.navigate "{\"url\":\"${page}#/ward0001/users\"}"
await_text '^switch.*Select ada'
tab_to '^textbox.*Search user'
replace_text 'juniper'
await_text '^switch.*Select juniper'
tab_to '^button.*Delete juniper'
key Enter 13
await_text '^button.*Confirm'
shot users-delete
tab_to '^button.*Confirm'
key Enter 13
await_text '^StaticText.*No results found'
printf 'Opening the shared address: %s\n' "$address"
attach
desktop
call Page.navigate "{\"url\":\"$address\"}"
await_text "^heading.*Welcome to $last"
shot admin-switched
call Network.clearBrowserCookies
attach
desktop
sign_in "${url%/realms}/admin/ward0001/console/?kc_locale=ar#/ward0001/users" wilson
await_text '^switch.*Select ada'
shot users-ar
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
shot users-ar-phone
attach
desktop
call Network.clearBrowserCookies
printf 'Signing in as a user viewer\n'
sign_in "${url%/realms}/admin/ward0001/console/" ada
await_text '^heading.*Welcome to ward0001'
if grep -Eq '^button.*(Clients|Manage realms|Realm roles|Select realm)' "$run/tree"; then exit 1; fi
shot admin-restricted
tab_to '^button.*Users'
key Enter 13
await_text '^button.*ada'
if grep -Eq '^(button|switch).*(Delete|Select ada|Create user)' "$run/tree"; then exit 1; fi
shot admin-users
attach
call Emulation.setEmulatedMedia '{"features":[{"name":"prefers-color-scheme","value":"dark"}]}'
call Emulation.setDeviceMetricsOverride '{"width":390,"height":844,"deviceScaleFactor":2,"mobile":true}'
call Page.navigate "{\"url\":\"${url%/realms}/admin/ward0001/console/?kc_locale=ar#/ward0001/users\"}"
await_text '^button.*ada'
shot admin-rtl
