# shellcheck shell=bash disable=SC2154,SC1010,SC2016
# The walks through logins at identity providers. The provider is a second realm of the same server, which the
# setting `peer` describes. `scripts/record-logins.sh` reads this file, and has the functions.

# donor WALK ALIAS [JSON]. An `oidc` provider for the peer of a walk.
donor() {
    local home=http://localhost:8080/realms/$1-idp
    jq --null-input --compact-output --arg alias "$2" --arg home "$home" --argjson more "${3:-{\}}" '{alias: $alias, providerId: "oidc", enabled: true, config: {
        clientId: "hemlock", clientSecret: "s3cret", clientAuthMethod: "client_secret_post", issuer: $home, authorizationUrl: "\($home)/protocol/openid-connect/auth",
        tokenUrl: "\($home)/protocol/openid-connect/token", userInfoUrl: "\($home)/protocol/openid-connect/userinfo", jwksUrl: "\($home)/protocol/openid-connect/certs",
        logoutUrl: "\($home)/protocol/openid-connect/logout", useJwksUrl: "true", validateSignature: "true", syncMode: "IMPORT"}} * $more'
}
# peer WALK CLIENTS USERS. The other realm. Its clients `hemlock` and `asks` belong to the first one, and `asks` needs a consent.
peer() {
    jq --null-input --compact-output --arg walk "$1" --argjson users "$2" --argjson more "${3:-{\}}" '{clients: [
        {clientId: "hemlock", secret: "s3cret", redirectUris: ["http://localhost:8080/realms/\($walk)/broker/*"]},
        {clientId: "asks", secret: "s3cret", consentRequired: true, redirectUris: ["http://localhost:8080/realms/\($walk)/broker/*"]}], users: $users} * $more'
}
# known ID NAME ALIAS. A user who has an account at a provider already.
known() { jq --null-input --compact-output --arg id "$1" --arg name "$2" --arg alias "$3" '{federatedIdentities: [{identityProvider: $alias, userId: $id, userName: $name}]}'; }
sworn='{"emailVerified":true}'
list() { printf '%s\n' "$@" | jq --slurp --compact-output .; }
ann=00000000-0000-4000-8000-00000000000a
bob=00000000-0000-4000-8000-00000000000b
cyd=00000000-0000-4000-8000-00000000000c

# A login at a provider, for users whom the realm knows, and everything that can go wrong on the way.
if begin graft "$(realm_of "[$app,$shop]" "$(list "$(person ann "$(known $ann ann kin)")" "$(person bob "$(plus "$(known $bob bob kin)" '{"enabled":false}')")" "$(person cyd "$(plus "$(known $cyd cyd kin)" '{"requiredActions":["UPDATE_PASSWORD"]}')")")" "$(plus \
    "{\"peer\":$(peer graft "$(list "$(person ann "{\"id\":\"$ann\"}")" "$(person bob "{\"id\":\"$bob\"}")" "$(person cyd "{\"id\":\"$cyd\"}")")")}" \
    "{\"identityProviders\":$(list "$(donor graft kin '{"displayName":"Kin","config":{"guiOrder":"2","pkceEnabled":"true","pkceMethod":"S256"}}')" \
        "$(donor graft aunt '{"config":{"clientId":"asks","guiOrder":"1","clientAuthMethod":"client_secret_basic","loginHint":"true","passMaxAge":"true","uiLocales":"true","forwardParameters":"foo,acr_values","prompt":"login","acceptsPromptNoneForwardFromClient":"true"}}')" \
        "$(donor graft hidden '{"hideOnLogin":true}')" "$(donor graft off '{"enabled":false}')" "$(donor graft tie '{"linkOnly":true}')" "$(donor graft mute '{"hideOnLogin":true,"config":{"acceptsPromptNoneForwardFromClient":"true"}}')" \
        "$(donor graft picky '{"config":{"filteredByClaim":"true","claimFilterName":"email","claimFilterValue":"nobody@.*"}}')")}")")"; then
    # The button on the login page.
    go a1 "${want[@]}"
    tap a1 /broker/kin/login
    follow a1
    fill a1 username=ann password=pw
    follow a1
    state ann
    ties ann
    # The same answer once more.
    redo a1
    go a2 "${buy[@]}"
    # Once more, because the client wants a new proof.
    go a3 "${want[@]}" kc_idp_hint=kin prompt=login
    follow a3
    follow a3
    fill a3 password=pw
    follow a3
    state ann
    # A user who may not log in, and one with something to do first.
    go b1 "${want[@]}" kc_idp_hint=kin
    follow b1
    follow b1
    fill b1 username=bob password=pw
    follow b1
    go c1 "${want[@]}" kc_idp_hint=kin
    follow c1
    follow c1
    fill c1 username=cyd password=pw
    follow c1
    follow c1
    fill c1 password-new=pw2 password-confirm=pw2
    # What goes along to the provider, and a user who says no there.
    go d1 "${want[@]}" kc_idp_hint=aunt login_hint=ann max_age=100 ui_locales=de foo=bar acr_values=1
    follow d1
    follow d1
    fill d1 username=ann password=pw
    follow d1
    vote d1 cancel=
    follow d1
    reload d1
    # Without a page.
    go e1 "${want[@]}" kc_idp_hint=kin prompt=none
    go e1 "${want[@]}" kc_idp_hint=mute prompt=none
    follow e1
    follow e1
    follow e1
    # Names that lead nowhere.
    for name in none off tie hidden; do go "f1" "${want[@]}" "kc_idp_hint=$name"; done
    follow f1
    go f2 "${want[@]}" kc_idp_hint=tie
    follow f2
    # What a provider can answer.
    for error in access_denied login_required interaction_required temporarily_unavailable server_error; do
        go "g1" "${want[@]}" kc_idp_hint=kin
        follow g1
        answer g1 "error=$error"
    done
    go g2 "${want[@]}" kc_idp_hint=kin
    follow g2
    answer g2 error=temporarily_unavailable error_description=authentication_expired
    go g3 "${want[@]}" kc_idp_hint=kin
    follow g3
    answer g3 code=wrong
    go g4 "${want[@]}" kc_idp_hint=kin
    follow g4
    answer g4 foo=bar
    # Addresses without a login.
    get h1 broker/kin/endpoint
    get h1 broker/kin/endpoint state=x code=y
    get h1 broker/kin/endpoint state=x.y.z code=y
    get h1 broker/kin/endpoint error=access_denied
    get h1 broker/none/endpoint state=x code=y
    get h1 broker/off/endpoint state=x code=y
    get h1 broker/kin/login
    get h1 broker/kin/login client_id=app tab_id=x session_code=y
    get h1 broker/none/login client_id=app tab_id=x session_code=y
    # A claim that the provider has to have.
    go i1 "${want[@]}" kc_idp_hint=picky
    follow i1
    follow i1
    fill i1 username=ann password=pw
    follow i1
    # An administrator turns the provider off in the middle.
    go j1 "${want[@]}" kc_idp_hint=kin
    follow j1
    follow j1
    change provider kin '{"enabled":false}'
    fill j1 username=ann password=pw
    follow j1
    change provider kin '{"enabled":true,"config":{"issuer":"http://localhost:8080/realms/other"}}'
    go j2 "${want[@]}" kc_idp_hint=kin
    follow j2
    follow j2
    follow j2
    finish
fi

# A first login with the flow of a new realm.
if begin guest "$(realm_of "[$app]" "$(list "$(person dee)" "$(person eve)" "$(person fay)" "$(person gil)" "$(person hal "$(known $ann other kin)")")" "$(plus "$mailed" \
    "{\"peer\":$(peer guest "$(list "$(person bea)" "$(person cyn '{"email":null,"lastName":null}')" "$(person dee)" "$(person eve '{"email":"eve@example.net"}')" "$(person fay)" "$(person gil)" "$(person hal)" "$(person ivy '{"emailVerified":true}')" "$(person jan)")")}" \
    "{\"identityProviders\":$(list "$(donor guest kin '{"displayName":"Kin"}')" "$(donor guest sure '{"trustEmail":true}')")}")")"; then
    # Somebody new.
    go a1 "${want[@]}" kc_idp_hint=kin
    follow a1
    follow a1
    fill a1 username=bea password=pw
    follow a1
    follow a1
    follow a1
    look bea
    ties bea
    state bea
    # The same person in another browser.
    go b1 "${want[@]}" kc_idp_hint=kin
    follow b1
    follow b1
    fill b1 username=bea password=pw
    follow b1
    state bea
    # Somebody whose data are not complete.
    go c1 "${want[@]}" kc_idp_hint=kin
    follow c1
    follow c1
    fill c1 username=cyn password=pw
    follow c1
    follow c1
    reload c1
    fill c1 username=cyn email=wrong firstName=A lastName=
    fill c1 username=cyril email=cyn@example.org firstName=A lastName=C
    follow c1
    look cyril
    ties cyril
    # An address that somebody has. The user looks at the profile again, then agrees and opens the mail.
    go d1 "${want[@]}" kc_idp_hint=kin
    follow d1
    follow d1
    fill d1 username=dee password=pw
    follow d1
    follow d1
    reload d1
    fill d1 submitAction=updateProfile
    fill d1 username=dee email=dee@example.org firstName=A lastName=B
    fill d1 submitAction=other
    follow d1
    go d2 "${want[@]}" kc_idp_hint=kin
    follow d2
    follow d2
    follow d2
    follow d2
    fill d2 submitAction=linkAccount
    letter dee
    reload d2
    tap d2 login-actions/first-broker-login
    letter dee-again
    open d2 dee
    follow d2
    follow d2
    look dee
    ties dee
    open d2 dee
    open d2 dee-again
    # The mail is opened in another browser.
    go e1 "${want[@]}" kc_idp_hint=kin
    follow e1
    follow e1
    fill e1 username=fay password=pw
    follow e1
    follow e1
    fill e1 submitAction=linkAccount
    letter fay
    open f1 fay
    tap f1 login-actions/action-token
    ties fay
    reload e1
    follow e1
    follow e1
    ties fay
    # A name that somebody has, with another address.
    go g1 "${want[@]}" kc_idp_hint=kin
    follow g1
    follow g1
    fill g1 username=eve password=pw
    follow g1
    follow g1
    fill g1 submitAction=updateProfile
    fill g1 username=eva email=eve@example.net firstName=A lastName=B
    follow g1
    look eva
    look eve
    # Somebody whose address the provider calls verified, although the realm does not take its word.
    go h1 "${want[@]}" kc_idp_hint=kin
    follow h1
    follow h1
    fill h1 username=ivy password=pw
    follow h1
    follow h1
    look ivy
    # The word of the provider counts for the address.
    go i1 "${want[@]}" kc_idp_hint=sure
    follow i1
    follow i1
    fill i1 username=jan password=pw
    follow i1
    follow i1
    follow i1
    look jan
    finish
fi

# Flows of an administrator for the first login and the one after it, and the password of the account that is there.
if begin kinship "$(realm_of "[$app]" "$(list "$(person dee)" "$(person eve)" "$(person fay)" "$(person gil "$(known $ann other fast)")" "$(person hal "$(with "$password" "$device")")" "$(person kim)")" "$(plus \
    "{\"peer\":$(peer kinship "$(list "$(person bea)" "$(person dee)" "$(person eve)" "$(person fay "$sworn")" "$(person gil "$sworn")" "$(person hal "$sworn")" "$(person ivy)" "$(person kim)")")}" \
    '{"flows":[{"alias":"auto","steps":[{"step":"idp-detect-existing-broker-user"},{"step":"idp-auto-link"}]},
        {"alias":"swap","steps":[{"step":"idp-detect-existing-broker-user"},{"step":"idp-confirm-override-link"},{"step":"idp-auto-link"}]},
        {"alias":"check","steps":[{"step":"idp-review-profile","config":{"alias":"always","update.profile.on.first.login":"on"}},{"step":"idp-create-user-if-unique","config":{"alias":"renew","require.password.update.after.registration":true}}]},
        {"alias":"code","steps":[{"step":"auth-otp-form"}]}]}' \
    "{\"identityProviders\":$(list "$(donor kinship kin)" "$(donor kinship plain '{"firstBrokerLoginFlowAlias":"check"}')" "$(donor kinship fast '{"firstBrokerLoginFlowAlias":"auto"}')" \
        "$(donor kinship late '{"firstBrokerLoginFlowAlias":"auto","postBrokerLoginFlowAlias":"code"}')")}")")"; then
    # Without a mail server, the password proves whose account it is.
    go a1 "${want[@]}" kc_idp_hint=kin
    follow a1
    follow a1
    fill a1 username=dee password=pw
    follow a1
    follow a1
    fill a1 submitAction=linkAccount
    fill a1 password=pw
    fill a1 username=dee password=x
    reload a1
    fill a1 username=dee password=pw
    follow a1
    ties dee
    state dee
    # The administrator has the data checked each time, and wants a password.
    go b1 "${want[@]}" kc_idp_hint=plain
    follow b1
    follow b1
    fill b1 username=bea password=pw
    follow b1
    follow b1
    fill b1 username=bea email=bea@example.net firstName=Bea lastName=B
    follow b1
    follow b1
    look bea
    # An account that is there, in a flow that creates one or stops.
    go c1 "${want[@]}" kc_idp_hint=plain
    follow c1
    follow c1
    fill c1 username=eve password=pw
    follow c1
    follow c1
    fill c1 username=eve email=eve@example.org firstName=A lastName=B
    # A link without a question, and nobody to link.
    go d1 "${want[@]}" kc_idp_hint=fast
    follow d1
    follow d1
    fill d1 username=fay password=pw
    follow d1
    follow d1
    follow d1
    ties fay
    go e1 "${want[@]}" kc_idp_hint=fast
    follow e1
    follow e1
    fill e1 username=ivy password=pw
    follow e1
    follow e1
    # The provider does not say that the address belongs to the user.
    go k1 "${want[@]}" kc_idp_hint=fast
    follow k1
    follow k1
    fill k1 username=kim password=pw
    follow k1
    follow k1
    ties kim
    # The user has another account at this provider already.
    go f1 "${want[@]}" kc_idp_hint=fast
    follow f1
    follow f1
    fill f1 username=gil password=pw
    follow f1
    follow f1
    follow f1
    ties gil
    # The same, and the user may swap it.
    change provider fast '{"firstBrokerLoginFlowAlias":"swap"}'
    go g1 "${want[@]}" kc_idp_hint=fast
    follow g1
    follow g1
    fill g1 username=gil password=pw
    follow g1
    follow g1
    reload g1
    fill g1 submitAction=confirmOverride
    follow g1
    ties gil
    # One more step after the login.
    go h1 "${want[@]}" kc_idp_hint=late
    follow h1
    follow h1
    fill h1 username=hal password=pw
    follow h1
    follow h1
    follow h1
    follow h1
    fill h1 otp=000000
    fill h1 otp=@code0
    follow h1
    ties hal
    state hal
    finish
fi

# gene ALIAS NAME TYPE KEY=VALUE... A mapper of a provider.
gene() {
    local alias=$1 name=$2 type=$3
    shift 3
    jq --null-input --compact-output --arg alias "$alias" --arg name "$name" --arg type "$type" '{name: $name, identityProviderAlias: $alias, identityProviderMapper: $type,
        config: ($ARGS.positional | map(capture("^(?<key>[^=]*)=(?<value>.*)$")) | from_entries)}' --args "$@"
}
open_profile='{"attributes":[{"name":"username","permissions":{"view":["admin","user"],"edit":["admin","user"]}},{"name":"email","permissions":{"view":["admin","user"],"edit":["admin","user"]}},{"name":"firstName","permissions":{"view":["admin","user"],"edit":["admin","user"]}},{"name":"lastName","permissions":{"view":["admin","user"],"edit":["admin","user"]}}],"unmanagedAttributePolicy":"ENABLED"}'
blue='claims=[{"key":"department","value":"blue"}]'

# What the mappers make of a new user, of one who comes back with other claims, and of one who was there before.
if begin heirloom "$(realm_of "[$app]" "$(list \
        "$(person ann "{\"realmRoles\":[\"silver\",\"bronze\",\"copper\",\"base\"],\"groups\":[\"/north\"],\"attributes\":{\"department\":[\"none\"],\"old\":[\"none\"]},\"federatedIdentities\":[{\"identityProvider\":\"kin\",\"userId\":\"$ann\",\"userName\":\"ann\"},{\"identityProvider\":\"past\",\"userId\":\"$ann\",\"userName\":\"ann\"}]}")")" "$(plus \
    "{\"profile\":$open_profile,\"roles\":{\"realm\":[{\"name\":\"gold\"},{\"name\":\"silver\"},{\"name\":\"bronze\"},{\"name\":\"copper\"},{\"name\":\"base\"},{\"name\":\"tin\"}]},\"groups\":[{\"name\":\"north\"},{\"name\":\"south\"}]}" \
    "{\"peer\":$(peer heirloom "$(list "$(person ann "{\"id\":\"$ann\",\"attributes\":{\"department\":[\"red\"]}}")" "$(person bea '{"realmRoles":["smith"],"attributes":{"department":["blue"]}}')" "$(person dan '{"realmRoles":["smith"]}')")" \
        "{\"profile\":$open_profile,\"roles\":{\"realm\":[{\"name\":\"smith\"}]},\"clients\":[{\"clientId\":\"hemlock\",\"secret\":\"s3cret\",\"redirectUris\":[\"http://localhost:8080/realms/heirloom/broker/*\"],\"protocolMappers\":[{\"name\":\"department\",\"protocol\":\"openid-connect\",\"protocolMapper\":\"oidc-usermodel-attribute-mapper\",\"config\":{\"user.attribute\":\"department\",\"claim.name\":\"department\",\"jsonType.label\":\"String\",\"id.token.claim\":\"true\",\"access.token.claim\":\"true\",\"userinfo.token.claim\":\"true\"}}]}]}")}" \
    "{\"identityProviders\":$(list "$(donor heirloom kin '{"providerId":"keycloak-oidc"}')" "$(donor heirloom past '{"config":{"syncMode":"LEGACY"}}')")}" \
    "{\"identityProviderMappers\":$(list \
        "$(gene kin a-attribute oidc-user-attribute-idp-mapper syncMode=FORCE claim=department user.attribute=department)" \
        "$(gene kin b-first oidc-user-attribute-idp-mapper syncMode=INHERIT claim=department user.attribute=first)" \
        "$(gene kin c-old oidc-user-attribute-idp-mapper syncMode=LEGACY claim=department user.attribute=old)" \
        "$(gene kin d-fixed hardcoded-attribute-idp-mapper syncMode=FORCE attribute=origin attribute.value=kin)" \
        "$(gene kin e-role oidc-role-idp-mapper syncMode=FORCE claim=department claim.value=blue role=silver)" \
        "$(gene kin f-any oidc-advanced-role-idp-mapper syncMode=IMPORT are.claim.values.regex=true 'claims=[{"key":"department","value":"b.*"}]' role=gold)" \
        "$(gene kin g-past oidc-advanced-role-idp-mapper syncMode=LEGACY "$blue" role=bronze)" \
        "$(gene kin h-smith keycloak-oidc-role-to-role-idp-mapper syncMode=FORCE external.role=smith role=copper)" \
        "$(gene kin i-group oidc-advanced-group-idp-mapper syncMode=FORCE "$blue" group=/north)" \
        "$(gene kin j-group oidc-hardcoded-group-idp-mapper syncMode=INHERIT group=/south)" \
        "$(gene kin k-base oidc-hardcoded-role-idp-mapper syncMode=FORCE role=tin)" \
        "$(gene kin l-power oidc-hardcoded-role-idp-mapper syncMode=FORCE role=realm-management.manage-users)" \
        "$(gene kin m-name oidc-username-idp-mapper syncMode=FORCE 'template=${ALIAS}.${CLAIM.preferred_username | uppercase}' target=LOCAL)" \
        "$(gene past a-attribute oidc-user-attribute-idp-mapper syncMode=INHERIT claim=department user.attribute=late)" \
        "$(gene past b-role oidc-role-idp-mapper syncMode=INHERIT claim=department claim.value=blue role=base)" \
        "$(gene past c-role oidc-hardcoded-role-idp-mapper syncMode=INHERIT role=gold)" \
        "$(gene past d-name oidc-username-idp-mapper syncMode=INHERIT 'template=past-${CLAIM.sub}' target=LOCAL)")}")")"; then
    # Somebody new with everything.
    go a1 "${want[@]}" kc_idp_hint=kin
    follow a1
    follow a1
    fill a1 username=bea password=pw
    follow a1
    follow a1
    follow a1
    look kin.bea
    ties kin.bea
    # The same person with another claim.
    change peer bea '{"attributes":{"department":["red"]}}'
    go b1 "${want[@]}" kc_idp_hint=kin
    follow b1
    follow b1
    fill b1 username=bea password=pw
    follow b1
    look kin.bea
    ties kin.bea
    # Somebody without the claim.
    go c1 "${want[@]}" kc_idp_hint=kin
    follow c1
    follow c1
    fill c1 username=dan password=pw
    follow c1
    follow c1
    follow c1
    look kin.dan
    ties kin.dan
    # A user who was there before the mappers, at the provider with old ones first.
    go d1 "${want[@]}" kc_idp_hint=past
    follow d1
    follow d1
    fill d1 username=ann password=pw
    follow d1
    look ann
    ties ann
    go e1 "${want[@]}" kc_idp_hint=kin
    follow e1
    follow e1
    fill e1 username=ann password=pw
    follow e1
    look kin.ann
    ties kin.ann
    finish
fi

# A logout that goes on to the provider: with the browser for `front`, and from server to server for `back`.
if begin severance "$(realm_of "[$app]" "$(list "$(person ann "{\"federatedIdentities\":[{\"identityProvider\":\"front\",\"userId\":\"$ann\",\"userName\":\"ann\"},{\"identityProvider\":\"back\",\"userId\":\"$ann\",\"userName\":\"ann\"}]}")")" "$(plus \
    "{\"peer\":$(peer severance "$(list "$(person ann "{\"id\":\"$ann\"}")")" '{"clients":[{"clientId":"hemlock","secret":"s3cret","redirectUris":["http://localhost:8080/realms/severance/broker/*"],"attributes":{"post.logout.redirect.uris":"+"}}]}')}" \
    "{\"identityProviders\":$(list "$(donor severance front)" "$(donor severance back '{"config":{"backchannelSupported":"true"}}')")}")")"; then
    leaving=(protocol/openid-connect/logout client_id=app post_logout_redirect_uri=http://app.example/cb state=s9)
    go a1 "${want[@]}" kc_idp_hint=front
    follow a1
    follow a1
    fill a1 username=ann password=pw
    follow a1
    state ann
    get a1 "${leaving[@]}"
    vote a1 confirmLogout=Yes
    follow a1
    follow a1
    state ann
    # Nobody is known here or there now.
    go a2 "${want[@]}" kc_idp_hint=front
    follow a2
    follow a2
    go b1 "${want[@]}" kc_idp_hint=back
    follow b1
    follow b1
    fill b1 username=ann password=pw
    follow b1
    get b1 "${leaving[@]}"
    vote b1 confirmLogout=Yes
    state ann
    go b2 "${want[@]}" kc_idp_hint=back
    follow b2
    follow b2
    # Addresses without a logout.
    get c1 broker/front/endpoint/logout_response
    get c1 broker/front/endpoint/logout_response state=x
    get c1 broker/none/endpoint/logout_response state=x
    get c1 broker/front/link client_id=app nonce=n hash=h
    finish
fi
