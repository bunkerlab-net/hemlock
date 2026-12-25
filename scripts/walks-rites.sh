# shellcheck shell=bash disable=SC2154,SC1010
# The walks through what a user does around a login: required actions, links in mails, forgotten passwords and
# registration. `scripts/record-logins.sh` reads this file, and has the functions.

mailed='{"smtpServer":{"host":"127.0.0.1","port":"1025","from":"desk@example.org"}}'
on='{"enabled":true}'
# plus JSON... merges the settings of a realm.
plus() { printf '%s\n' "$@" | jq --slurp --compact-output 'reduce .[] as $one ({}; . * $one)'; }

if begin renew "$(realm_of "[$app,$shop]" "[$(person ann '{"requiredActions":["UPDATE_PASSWORD"]}'),$(person bo '{"requiredActions":["TERMS_AND_CONDITIONS","UPDATE_PASSWORD","UPDATE_PROFILE","unknown_action"]}'),$(person cy '{"requiredActions":["TERMS_AND_CONDITIONS"]}'),$(person dee '{"requiredActions":["UPDATE_PASSWORD"]}'),$(person eve)]" \
    "{\"passwordPolicy\":\"length(2) and notUsername(undefined)\",\"actions\":{\"TERMS_AND_CONDITIONS\":$on}}")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    reload a1
    fill a1 password-new= password-confirm=
    fill a1 password-new=wxyz password-confirm=other
    fill a1 password-new=x password-confirm=x
    fill a1 password-new=ann password-confirm=ann
    look ann
    # Another browser, whose login ends.
    go b1 "${want[@]}"
    fill b1 username=ann password=pw
    fill a1 password-new=wxyz password-confirm=wxyz logout-sessions=on
    look ann
    state ann
    again a1
    reload b1
    # Several actions, one after the other.
    go c1 "${want[@]}"
    fill c1 username=bo password=pw
    follow c1
    get c1 login-actions/required-action client_id=@ tab_id=@ client_data=@ execution=UPDATE_PASSWORD
    link c1 loginContinueLink
    get c1 login-actions/required-action client_id=@ tab_id=@ client_data=@
    get c1 login-actions/authenticate client_id=@ tab_id=@ client_data=@
    link c1 loginContinueLink
    fill c1 accept=
    look bo
    fill c1 firstName= email=nonsense
    fill c1 username=bo firstName=Bo lastName= email=bo@example.org
    fill c1 username=bo firstName=Bo lastName=Bee email=bo2@example.org
    old c1 username=bo firstName=Bo lastName=Bee email=bo3@example.org
    link c1 loginContinueLink
    fill c1 password-new=wxyz password-confirm=wxyz
    look bo
    state bo
    # Whoever does not accept the terms does not get in.
    go d1 "${want[@]}"
    fill d1 username=cy password=pw
    follow d1
    fill d1 cancel=
    look cy
    state cy
    # A required action needs a login first.
    go e1 "${want[@]}"
    get e1 login-actions/required-action client_id=@ tab_id=@ client_data=@ execution=UPDATE_PASSWORD
    link e1 loginContinueLink
    fill e1 username=dee password=pw
    follow e1
    # The administrator takes the action away.
    change user dee '{"requiredActions":[]}'
    reload e1
    state dee
    # Without a page.
    change user eve '{"requiredActions":["UPDATE_PASSWORD"]}'
    go f1 "${want[@]}"
    fill f1 username=eve password=pw
    go f1 "${want[@]}" prompt=none
    finish
fi

if begin asked "$(realm_of "[$app]" "[$(person ann),$(person bo "$(with "$password" "$device" "$(jq -c '.userLabel = "tablet"' <<< "$device")")"),$(person cy)]" "{\"actions\":{\"delete_account\":$on,\"UPDATE_PROFILE\":{\"enabled\":false},\"VERIFY_PROFILE\":$on}}")"; then
    go a1 "${want[@]}" kc_action=UPDATE_PASSWORD
    fill a1 username=ann password=pw
    follow a1
    fill a1 password-new=pw2 password-confirm=pw2 cancel-aia=true
    go a1 "${want[@]}" kc_action=UPDATE_PASSWORD
    follow a1
    fill a1 password-new=pw2 password-confirm=nonsense
    fill a1 password-new=pw2 password-confirm=pw2
    state ann
    # Unknown, switched off, and one that no client may ask for.
    go a1 "${want[@]}" kc_action=nonsense
    go a1 "${want[@]}" kc_action=UPDATE_PROFILE
    go a1 "${want[@]}" kc_action=TERMS_AND_CONDITIONS
    go a1 "${want[@]}" kc_action=VERIFY_PROFILE
    follow a1
    go a1 "${want[@]}" kc_action=update_user_locale
    follow a1
    go a1 "${want[@]}" kc_action=CONFIGURE_TOTP prompt=none
    # Nobody can cancel what the user has to do anyway.
    change user ann '{"requiredActions":["UPDATE_PASSWORD"]}'
    go a1 "${want[@]}" kc_action=UPDATE_PASSWORD
    follow a1
    fill a1 cancel-aia=true
    fill a1 password-new=pw password-confirm=pw
    look ann
    # Another action that is due comes first.
    change user ann '{"requiredActions":["CONFIGURE_RECOVERY_AUTHN_CODES"]}'
    go a1 "${want[@]}" kc_action=UPDATE_PASSWORD
    follow a1
    fill a1 generatedRecoveryAuthnCodes=@=generatedRecoveryAuthnCodes generatedAt=@=generatedAt "userLabel=Recovery codes"
    fill a1 cancel-aia=true
    look ann
    # The login is too old for a new password.
    change realm "" '{"passwordPolicy":"maxAuthAge(3)"}'
    nap 5
    go a1 "${want[@]}" kc_action=UPDATE_PASSWORD
    fill a1 password=pw
    follow a1
    fill a1 cancel-aia=true
    go a1 "${want[@]}" kc_action=CONFIGURE_TOTP
    follow a1
    fill a1 cancel-aia=true
    # Deleting a credential.
    go b1 "${want[@]}" kc_action=delete_credential:@credential-2
    fill b1 username=bo password=pw
    fill b1 otp=@code0
    follow b1
    fill b1 cancel-aia=
    go b1 "${want[@]}" kc_action=delete_credential
    go b1 "${want[@]}" kc_action=delete_credential:nonsense
    follow b1
    go b1 "${want[@]}" kc_action=delete_credential:@credential-0
    follow b1
    fill b1 accept=
    look bo
    go b1 "${want[@]}" kc_action=delete_credential:@credential-2
    follow b1
    fill b1 accept=
    look bo
    # Deleting the account.
    go c1 "${want[@]}" kc_action=delete_account
    fill c1 username=cy password=pw
    follow c1
    finish
fi

if begin gone "$(realm_of "[$app]" "[$(person ann '{"clientRoles":{"account":["delete-account"]}}'),$(person bo)]" "{\"actions\":{\"delete_account\":$on}}")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    nap 1
    go a1 "${want[@]}" kc_action=delete_account
    fill a1 password=pw
    follow a1
    fill a1 cancel-aia=
    nap 1
    go a1 "${want[@]}" kc_action=delete_account
    fill a1 password=pw
    follow a1
    fill a1
    look ann
    again a1
    go a2 "${want[@]}"
    go b1 "${want[@]}" kc_action=delete_account
    fill b1 username=bo password=pw
    follow b1
    look bo
    finish
fi

form_profile='{"attributes":[
    {"name":"username","displayName":"@{username}","validations":{"length":{"min":3,"max":255}},"permissions":{"view":["admin","user"],"edit":["admin","user"]}},
    {"name":"email","displayName":"@{email}","validations":{"email":{}},"required":{"roles":["user"]},"permissions":{"view":["admin","user"],"edit":["admin","user"]}},
    {"name":"locale","permissions":{"view":["admin","user"],"edit":["admin","user"]}},
    {"name":"badge","displayName":"Badge","validations":{"pattern":{"pattern":"^[A-Z]{2}[0-9]{4}$","error-message":"Two letters and four digits"}},"required":{},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"group":"work","annotations":{"inputHelperTextBefore":"On the <b>front</b>","inputHelperTextAfter":"@{email}","inputTypePlaceholder":"AB1234","inputTypeMaxlength":"6","inputTypeSize":"6"}},
    {"name":"ward","displayName":"Ward","validations":{"options":{"options":["one","two","three"]}},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"group":"work","annotations":{"inputType":"select","inputOptionLabels":{"one":"Ward one","two":"@{email}"}}},
    {"name":"shifts","displayName":"Shifts","multivalued":true,"validations":{"options":{"options":["early","late"]}},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"multiselect-checkboxes","inputOptionLabelsI18nPrefix":"shift"}},
    {"name":"days","displayName":"Days","multivalued":true,"validations":{"options":{"options":["mo","tu","we"]}},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"multiselect"}},
    {"name":"size","displayName":"Size","validations":{"options":{"options":["s","m"]}},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"select-radiobuttons"},"defaultValue":"m"},
    {"name":"phones","displayName":"Phones","multivalued":true,"validations":{"length":{"max":5}},"permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"html5-tel"}},
    {"name":"notes","displayName":"Notes","permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"textarea","inputTypeRows":"4","inputTypeCols":"40"}},
    {"name":"born","displayName":"Born","permissions":{"view":["admin","user"],"edit":["admin","user"]},"annotations":{"inputType":"html5-date"},"defaultValue":"2000-01-01"},
    {"name":"level","displayName":"Level","permissions":{"view":["admin","user"],"edit":["admin"]}},
    {"name":"secret","displayName":"Secret","permissions":{"view":["admin"],"edit":["admin"]}}],
    "groups":[{"name":"work","displayHeader":"Your work","displayDescription":"Where <i>you</i> are"},{"name":"home"}]}'
form_profile=$(jq --compact-output 'walk(if type == "string" then gsub("^@"; "$") else . end)' <<< "$form_profile")
if begin profile "$(realm_of "[$app]" "[$(person ann '{"requiredActions":["UPDATE_PROFILE"],"attributes":{"badge":["AB1234"],"ward":["two"],"shifts":["late"],"phones":["12","34"],"level":["9"],"secret":["s"],"notes":["a <b> & c"]}}'),$(person bob),$(person cyd),$(person dee '{"requiredActions":["UPDATE_PROFILE"],"attributes":{"badge":["AB1234"]}}')]" \
    "{\"registrationAllowed\":true,\"editUsernameAllowed\":true,\"profile\":$form_profile,\"actions\":{\"VERIFY_PROFILE\":$on}}")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    fill a1 username=an email= badge=nonsense ward=four shifts= size=xl phones=123456 "notes=<script>" level=1 secret=t other=x
    fill a1 username=ann email=ann@example.org badge=CD5678 ward=one shifts=early shifts=late days=mo size=s phones=1 phones=2 "notes= x " born=2001-02-03 level=1 secret=t other=x kc.email.pending=x terms_and_conditions=1
    look ann
    # The profile lacks something.
    go b1 "${want[@]}"
    fill b1 username=bob password=pw
    follow b1
    reload b1
    fill b1 username=bob email=bob@example.org badge=
    fill b1 username=ann email=cyd@example.org badge=AB1234
    fill b1 username=bob email=bob@example.org badge=AB1234 shifts=
    look bob
    go b1 "${want[@]}" prompt=none
    # An administrator completes it.
    go c1 "${want[@]}"
    fill c1 username=cyd password=pw
    change user cyd '{"attributes":{"badge":["AB1234"]}}'
    follow c1
    # No name can be changed.
    change realm "" '{"editUsernameAllowed":false}'
    go d1 "${want[@]}"
    fill d1 username=dee password=pw
    follow d1
    fill d1 username=other email=dee@example.org badge=AB1234
    look dee
    go e1 "${want[@]}" prompt=create
    fill e1 username=eve email=eve@example.org password=pw password-confirm=pw badge=x ward=nonsense
    fill e1 username=eve email=eve@example.org password=pw password-confirm=pw badge=AB1234 ward=one size=m level=1 secret=t other=x
    look eve
    finish
fi

if begin codes "$(realm_of "[$app]" "[$(person ann '{"requiredActions":["CONFIGURE_TOTP"]}'),$(person bo "$(with "$password" "$(jq -c '.userLabel = "phone"' <<< "$device")" | jq -c '. + {requiredActions: ["CONFIGURE_TOTP"]}')"),$(person cy '{"requiredActions":["CONFIGURE_RECOVERY_AUTHN_CODES"]}'),$(person dee '{"requiredActions":["CONFIGURE_TOTP"]}')]")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    link a1 mode-manual
    fill a1 totp= mode=manual
    fill a1 totp=000000 mode=manual
    link a1 mode-barcode
    fill a1 totp=@own totpSecret=@=totpSecret userLabel=
    look ann
    go b1 "${want[@]}"
    fill b1 username=bo password=pw
    fill b1 otp=@code0
    follow b1
    fill b1 totp=@own totpSecret=@=totpSecret userLabel=
    fill b1 totp=@own totpSecret=@=totpSecret userLabel=phone
    fill b1 totp=@own totpSecret=@=totpSecret userLabel=tablet logout-sessions=on
    look bo
    go c1 "${want[@]}"
    fill c1 username=cy password=pw
    follow c1
    fill c1 generatedRecoveryAuthnCodes=AAAABBBBCCCC generatedAt=1 userLabel=x
    fill c1 generatedRecoveryAuthnCodes=@=generatedRecoveryAuthnCodes generatedAt=@=generatedAt "userLabel=On paper"
    look cy
    go c1 "${want[@]}" kc_action=CONFIGURE_RECOVERY_AUTHN_CODES
    follow c1
    fill c1 cancel-aia=true
    # New codes on paper follow the device, if the realm says so and a flow asks for them.
    change action CONFIGURE_TOTP '{"config":{"add-recovery-codes":"true"}}'
    go d1 "${want[@]}"
    fill d1 username=dee password=pw
    follow d1
    fill d1 totp=@own totpSecret=@=totpSecret userLabel=x
    look dee
    finish
fi

if begin verify "$(realm_of "[$app,$shop]" "[$(person ann),$(person bo),$(person cy),$(person dee),$(person eve),$(person fay),$(person gus '{"email":""}'),$(person hal),$(person ida),$(person joe)]" "$(plus "$mailed" '{"verifyEmail":true,"actionTokenGeneratedByUserLifespan":300,"attributes":{"actionTokenGeneratedByUserLifespan.verify-email":"600"}}')")"; then
    # In the same browser.
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    letter ann
    reload a1
    letter none
    tap a1 login-actions/required-action
    letter none
    glance z1 ann
    look ann
    open a1 ann
    look ann
    state ann
    open a1 ann
    open a2 ann
    # In another one.
    go b1 "${want[@]}"
    fill b1 username=bo password=pw
    follow b1
    letter bo
    open c1 bo
    look bo
    open d1 bo
    tap c1 login-actions/action-token
    look bo
    reload b1
    tap d1 login-actions/action-token
    open e1 bo
    # The login goes on where it began.
    go f1 "${want[@]}"
    fill f1 username=hal password=pw
    follow f1
    letter hal
    open g1 hal
    change user hal '{"emailVerified":true}'
    reload f1
    tap g1 login-actions/action-token
    # Somebody else is logged in.
    go h1 "${want[@]}"
    fill h1 username=cy password=pw
    follow h1
    letter cy
    open a3 cy
    look cy
    # The address changed meanwhile.
    change user cy '{"email":"other@example.org"}'
    open i1 cy
    open h1 cy
    look cy
    # The user is off for a while, or the login is over.
    go j1 "${want[@]}"
    fill j1 username=dee password=pw
    follow j1
    letter dee
    change user dee '{"enabled":false}'
    open j1 dee
    open k1 dee
    change user dee '{"enabled":true}'
    lose j AUTH_SESSION_ID
    lose j KC_RESTART
    open j1 dee
    tap j1 login-actions/action-token
    # Late.
    change realm "" '{"attributes":{"actionTokenGeneratedByUserLifespan.verify-email":"3"}}'
    go l1 "${want[@]}"
    fill l1 username=eve password=pw
    follow l1
    letter eve
    nap 5
    open l1 eve
    open m1 eve
    get m1 login-actions/action-token key=nonsense
    get m1 login-actions/action-token
    # Again, after a while.
    change realm "" '{"attributes":{"actionTokenGeneratedByUserLifespan.verify-email":"600"}}'
    change action VERIFY_EMAIL '{"config":{"emailResendCooldownSeconds":"2"}}'
    go n1 "${want[@]}"
    fill n1 username=fay password=pw
    follow n1
    letter fay
    nap 4
    tap n1 login-actions/required-action
    letter fay
    # Nobody can verify an address that is not there.
    go o1 "${want[@]}"
    fill o1 username=gus password=pw
    # An application asks for it.
    change realm "" '{"verifyEmail":false}'
    go p1 "${want[@]}" kc_action=VERIFY_EMAIL
    fill p1 username=ida password=pw
    follow p1
    letter none
    fill p1
    letter ida
    fill p1
    fill p1 cancel-aia=true
    look ida
    # The mail server is away.
    change realm "" '{"verifyEmail":true,"smtpServer":{"host":"127.0.0.1","port":"1","from":"desk@example.org"}}'
    go q1 "${want[@]}"
    fill q1 username=joe password=pw
    follow q1
    look joe
    finish
fi

if begin reset "$(realm_of "[$app,$shop]" "[$(person ann),$(person bo '{"enabled":false}'),$(person cy "$(with "$password" "$device")"),$(person dee '{"email":""}'),$(person eve),$(person fay),$(person gus)]" "$(plus "$mailed" '{"resetPasswordAllowed":true,"passwordPolicy":"length(2)","actionTokenGeneratedByUserLifespan":300}')")"; then
    go a1 "${want[@]}"
    tap a1 login-actions/reset-credentials
    reload a1
    fill a1 username=
    fill a1 username=nobody
    letter none
    tap a1 login-actions/reset-credentials
    fill a1 username=bo
    letter none
    tap a1 login-actions/reset-credentials
    fill a1 username=dee
    letter none
    tap a1 login-actions/reset-credentials
    fill a1 username=ann
    letter ann
    # Too soon for another one.
    tap a1 login-actions/reset-credentials
    fill a1 username=ann@example.org
    letter none
    # In the same browser.
    glance z1 ann
    open a1 ann
    follow a1
    fill a1 password-new=x password-confirm=x
    fill a1 password-new=new password-confirm=new
    look ann
    state ann
    open a1 ann
    open a2 ann
    open b1 ann
    # In another browser, twice.
    go c1 "${want[@]}"
    tap c1 login-actions/reset-credentials
    fill c1 username=cy
    letter cy
    open d1 cy
    follow d1
    open e1 cy
    follow e1
    fill d1 password-new=new password-confirm=new logout-sessions=on
    fill d1 totp=@own totpSecret=@=totpSecret userLabel=phone
    look cy
    state cy
    fill e1 password-new=other password-confirm=other
    fill e1 totp=@own totpSecret=@=totpSecret userLabel=tablet
    look cy
    open f1 cy
    # Somebody else is logged in.
    go g1 "${want[@]}"
    tap g1 login-actions/reset-credentials
    fill g1 username=eve
    letter eve
    open a3 eve
    # The address changed, or the realm does not offer this any more.
    change user eve '{"email":"eve2@example.org"}'
    open g1 eve
    change user eve '{"email":"eve@example.org"}'
    change realm "" '{"resetPasswordAllowed":false}'
    open h1 eve
    go h1 "${want[@]}"
    get h1 login-actions/reset-credentials client_id=@ tab_id=@ client_data=@
    get z1 login-actions/reset-credentials client_id=app
    change realm "" '{"resetPasswordAllowed":true}'
    # Without a login that began at a client.
    get i1 login-actions/reset-credentials
    get j1 login-actions/reset-credentials client_id=app redirect_uri=http://app.example/after
    fill j1 username=fay
    letter fay
    open j1 fay
    follow j1
    fill j1 password-new=new password-confirm=new
    get k1 login-actions/reset-credentials client_id=app
    fill k1 username=gus
    letter gus
    open k1 gus
    follow k1
    fill k1 password-new=new password-confirm=new
    state gus
    get l1 login-actions/reset-credentials client_id=app redirect_uri=http://evil.example/
    get l1 login-actions/reset-credentials client_id=nobody
    # Whoever is logged in need not say who they are.
    go a4 "${want[@]}" prompt=login
    tap a4 login-actions/reset-credentials
    letter none
    finish
fi

if begin register "$(realm_of "[$app]" "[$(person ann)]" "{\"registrationAllowed\":true,\"passwordPolicy\":\"length(2) and notUsername(undefined) and notEmail(undefined)\",\"actions\":{\"TERMS_AND_CONDITIONS\":$on}}")"; then
    go a1 "${want[@]}"
    tap a1 login-actions/registration
    reload a1
    fill a1 username=
    fill a1 username=ann email=ann@example.org firstName= lastName= password=pass password-confirm=other
    fill a1 username=bob email=nonsense firstName=B lastName=B password=x password-confirm=x
    fill a1 username=bo email=bob@example.org firstName=B lastName=B password=bob@example.org password-confirm=bob@example.org
    fill a1 "username=<script>" email=bob@example.org "firstName=<b>" lastName=B password=pass password-confirm=pass
    fill a1 username=Bob email=Bob@Example.org firstName=B lastName=B password=pass password-confirm=pass enabled=false emailVerified=true locale=de realmRoles=admin requiredActions=x kc.email.pending=x terms_and_conditions=1 user.attributes.x=y other=x
    look bob
    state bob
    again a1
    go a2 "${want[@]}"
    # From the start, and with the name that the client knows.
    go b1 "${want[@]}" prompt=create login_hint=cy
    tap b1 login-actions/authenticate
    tap b1 login-actions/registration
    fill b1 username=cyd email=cy@example.org firstName=C lastName=Y password=pass password-confirm=pass termsAccepted=on
    look cyd
    # The address is the name.
    change realm "" '{"registrationEmailAsUsername":true}'
    go c1 "${want[@]}" prompt=create login_hint=dee@example.org
    fill c1 email=ann@example.org firstName=D lastName=E password=pass password-confirm=pass
    fill c1 email=dee@example.org username=other firstName=D lastName=E password=pass password-confirm=pass
    look dee@example.org
    # A duplicate address is fine for this realm.
    change realm "" '{"registrationEmailAsUsername":false,"loginWithEmailAllowed":false,"duplicateEmailsAllowed":true}'
    go d1 "${want[@]}" prompt=create
    fill d1 username=eve email=ann@example.org firstName=D lastName=E password=pass password-confirm=pass
    look eve
    # The address of somebody else as the name.
    go f1 "${want[@]}" prompt=create
    fill f1 username=ann@example.org email=fay@example.org firstName=F lastName=F password=pass password-confirm=pass
    change realm "" '{"registrationAllowed":false}'
    go e1 "${want[@]}" prompt=create
    go e1 "${want[@]}"
    get e1 login-actions/registration client_id=@ tab_id=@ client_data=@
    finish
fi

if begin newcomer "$(realm_of "[$app]" "[$(person ann)]" "$(plus "$mailed" "{\"registrationAllowed\":true,\"verifyEmail\":true,\"actions\":{\"TERMS_AND_CONDITIONS\":{\"enabled\":true,\"defaultAction\":true},\"UPDATE_PROFILE\":{\"defaultAction\":true}}}")")"; then
    # The password follows once the address is verified.
    go a1 "${want[@]}" prompt=create
    fill a1 username=bob email=bo@example.org firstName=B lastName=B password=pass password-confirm=pass
    look bob
    follow a1
    fill a1 accept=
    fill a1 username=bob email=bo@example.org firstName=B lastName=Bee
    letter bo
    open a1 bo
    follow a1
    fill a1 password-new=pass password-confirm=pass
    look bob
    state bob
    # The link in another browser, and the first one goes on.
    go b1 "${want[@]}" prompt=create
    fill b1 username=cyd email=cy@example.org firstName=C lastName=Y termsAccepted=on
    look cyd
    follow b1
    fill b1 username=cyd email=cy@example.org firstName=C lastName=Y
    letter cy
    open c1 cy
    tap c1 login-actions/action-token
    follow c1
    reload b1
    follow b1
    look cyd
    finish
fi

if begin orders "$(realm_of "[$app,{\"clientId\":\"off\",\"enabled\":false}]" "[$(person ann),$(person bo '{"enabled":false}'),$(person cy '{"email":""}'),$(person dee),$(person eve)]" "$(plus "$mailed" '{"actionTokenGeneratedByAdminLifespan":7200}')")"; then
    order bo execute-actions-email "" '["UPDATE_PASSWORD"]'
    order cy execute-actions-email "" '["UPDATE_PASSWORD"]'
    order ann execute-actions-email "" '["nonsense"]'
    order ann execute-actions-email "client_id=gone" '["UPDATE_PASSWORD"]'
    order ann execute-actions-email "client_id=off" '["UPDATE_PASSWORD"]'
    order ann execute-actions-email "redirect_uri=http://app.example/x" '["UPDATE_PASSWORD"]'
    order ann execute-actions-email "client_id=app&redirect_uri=http://evil.example/x" '["UPDATE_PASSWORD"]'
    letter none
    # One action, which works once.
    order ann execute-actions-email "lifespan=1200" '["UPDATE_PASSWORD"]'
    letter ann
    glance z1 ann
    open a1 ann
    look ann
    open b1 ann
    tap a1 login-actions/action-token
    follow a1
    fill a1 password-new=new password-confirm=new
    look ann
    state ann
    tap a1 login-actions/action-token
    tap b1 login-actions/action-token
    open c1 ann
    # Several, with a way back to the application.
    order ann execute-actions-email "client_id=app&redirect_uri=http://app.example/done" '["VERIFY_EMAIL","UPDATE_PROFILE","UPDATE_PASSWORD"]'
    letter ann
    open d1 ann
    tap d1 login-actions/action-token
    follow d1
    look ann
    fill d1 username=ann email=ann@example.org firstName=Ann lastName=B
    fill d1 password-new=pw password-confirm=pw
    look ann
    # Without anything to do, it can be opened again and again.
    order dee execute-actions-email "" '["UPDATE_PROFILE"]'
    letter dee
    open e1 dee
    tap e1 login-actions/action-token
    follow e1
    fill e1 username=dee email=dee@example.org firstName=e lastName=B
    open f1 dee
    order dee execute-actions-email "" '[]'
    letter dee
    open g1 dee
    tap g1 login-actions/action-token
    follow g1
    open f1 dee
    order dee execute-actions-email "" '["TERMS_AND_CONDITIONS"]'
    letter dee
    open g1 dee
    tap g1 login-actions/action-token
    follow g1
    # While somebody is in the middle of a login, or logged in.
    order ann execute-actions-email "client_id=app" '["UPDATE_PASSWORD"]'
    letter ann
    go h1 "${want[@]}"
    open h1 ann
    go i1 "${want[@]}"
    fill i1 username=dee password=pw
    open i1 ann
    go j1 "${want[@]}"
    fill j1 username=ann password=pw
    open j1 ann
    tap j1 login-actions/action-token
    follow j1
    fill j1 password-new=new password-confirm=new
    change user ann '{"email":"new@example.org"}'
    open k1 ann
    order dee reset-password-email "client_id=app" ''
    letter dee
    # Only the address.
    order eve send-verify-email "" ''
    letter eve
    open l1 eve
    tap l1 login-actions/action-token
    look eve
    change user eve '{"emailVerified":false}'
    order eve send-verify-email "client_id=app&redirect_uri=http://app.example/done&lifespan=600" ''
    letter eve
    open m1 eve
    tap m1 login-actions/action-token
    look eve
    finish
fi

if begin email "$(realm_of "[$app]" "[$(person ann '{"requiredActions":["UPDATE_EMAIL"],"emailVerified":true}'),$(person bo '{"requiredActions":["UPDATE_EMAIL"],"emailVerified":true}'),$(person cy '{"emailVerified":true}'),$(person dee '{"requiredActions":["UPDATE_PROFILE"],"emailVerified":true}')]" "$(plus "$mailed" "{\"actions\":{\"UPDATE_EMAIL\":{\"enabled\":true,\"config\":{\"emailResendCooldownSeconds\":\"2\"}}}}")")"; then
    # Without a mail.
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    fill a1 email=
    fill a1 email=nonsense
    fill a1 email=bo@example.org
    fill a1 email=ann2@example.org
    look ann
    # With one.
    change realm "" '{"verifyEmail":true}'
    go b1 "${want[@]}"
    fill b1 username=bo password=pw
    follow b1
    fill b1 email=bo2@example.org logout-sessions=on
    letter bo
    look bo
    go b2 "${want[@]}"
    fill b2 username=bo password=pw
    follow b2
    fill b2 email=bo3@example.org
    letter none
    nap 4
    fill b2 email=bo3@example.org
    letter late
    open c1 bo
    glance z1 late
    look bo
    open c1 late
    look bo
    state bo
    open c1 late
    # Somebody takes the address meanwhile.
    go d1 "${want[@]}" kc_action=UPDATE_EMAIL
    fill d1 username=cy password=pw
    follow d1
    fill d1 email=cy2@example.org
    letter cy
    change user dee '{"email":"cy2@example.org"}'
    open d1 cy
    look cy
    change user dee '{"email":"dee@example.org"}'
    open a1 cy
    change user cy '{"attributes":{"kc.email.pending":[]}}'
    open e1 cy
    look cy
    # A new address in the profile takes the same way.
    go f1 "${want[@]}"
    fill f1 username=dee password=pw
    follow f1
    fill f1 username=dee email=dee2@example.org firstName=D lastName=E
    letter dee
    look dee
    finish
fi

if begin tongue "$(realm_of "[$app]" "[$(person ann '{"requiredActions":["UPDATE_PASSWORD"]}'),$(person bo '{"attributes":{"locale":["fr"]}}')]" "$(plus "$mailed" '{"internationalizationEnabled":true,"supportedLocales":["en","de","fr"],"defaultLocale":"en","resetPasswordAllowed":true}')")"; then
    go a1 "${want[@]}"
    get a1 login-actions/authenticate client_id=@ tab_id=@ client_data=@ execution=@ kc_locale=de
    fill a1 username=ann password=pw
    look ann
    follow a1
    get a1 login-actions/required-action client_id=@ tab_id=@ client_data=@ execution=UPDATE_PASSWORD kc_locale=fr
    look ann
    fill a1 password-new=x password-confirm=y
    fill a1 password-new=pw password-confirm=pw
    look ann
    go b1 "${want[@]}" ui_locales=de
    fill b1 username=bo password=pw
    look bo
    go c1 "${want[@]}" ui_locales=de
    tap c1 login-actions/reset-credentials
    fill c1 username=bo
    letter bo
    order ann execute-actions-email "" '["UPDATE_PASSWORD"]'
    letter ann
    open d1 ann
    finish
fi
