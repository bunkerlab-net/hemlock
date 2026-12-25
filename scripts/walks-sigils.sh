# shellcheck shell=bash disable=SC2154,SC2046
# The walks through the registration of security keys and passkeys. `scripts/record-logins.sh` reads this file, and has
# the functions.

# A user who has to register a key.
ask_key='{"requiredActions":["webauthn-register"]}'
if begin enroll "$(realm_of "[$app]" "[$(person ann "$ask_key"),$(person bo "$(with "$password" "$(fob webauthn bo-blue Blue usb)")"),$(person cy '{"requiredActions":["webauthn-register-passwordless","webauthn-register"]}'),$(person dee "$ask_key")]" '{"webAuthnPolicyAvoidSameAuthenticatorRegister":true}')"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    for said in "NotAllowedError: The operation either timed out or was not allowed." "InvalidStateError: x" "SecurityError: x" "WebAuthnUnsupportedBrowser" "Error: x"; do
        enroll a1 ann-blue "error=$said"
        fill a1 isSetRetry=retry authenticationExecution=
    done
    for wrong in origin=http://evil.example host=evil.example flags=44 type=webauthn.get challenge=nonsense clientDataJSON=; do
        enroll a1 ann-blue "$wrong"
        fill a1 isSetRetry=retry authenticationExecution=
    done
    enroll a1 ann-blue authenticatorLabel=Blue
    look ann
    state ann
    # The same form again.
    again a1
    # Two actions, one after the other.
    go c1 "${want[@]}"
    fill c1 username=cy password=pw
    follow c1
    enroll c1 cy-one
    enroll c1 cy-two
    look cy
    # What a client asks for.
    go b1 "${want[@]}" kc_action=webauthn-register
    fill b1 username=bo password=pw
    follow b1
    fill b1 cancel-aia=true
    go b1 "${want[@]}" kc_action=webauthn-register
    follow b1
    enroll b1 bo-red "error=NotAllowedError: x"
    fill b1 cancel-aia=true
    go b1 "${want[@]}" kc_action=webauthn-register
    follow b1
    enroll b1 bo-red authenticatorLabel=Blue
    fill b1 isSetRetry=retry authenticationExecution=
    enroll b1 bo-red authenticatorLabel=Red logout-sessions=on
    look bo
    go b1 "${want[@]}" kc_action=webauthn-register:skip_if_exists
    go b1 "${want[@]}" kc_action=webauthn-register-passwordless:skip_if_exists
    follow b1
    enroll b1 bo-pass
    look bo
    finish
fi

picky='{"webAuthnPolicyAcceptableAaguids":["11111111-1111-1111-1111-111111111111"],"webAuthnPolicyPasswordlessAuthenticatorAttachment":"platform"}'
if begin picky "$(realm_of "[$app]" "[$(person ann "$ask_key"),$(person bo '{"requiredActions":["webauthn-register-passwordless"]}')]" "$picky")"; then
    go a1 "${want[@]}"
    fill a1 username=ann password=pw
    follow a1
    enroll a1 ann-blue
    fill a1 isSetRetry=retry authenticationExecution=
    enroll a1 ann-blue aaguid=11111111111111111111111111111111
    go b1 "${want[@]}"
    fill b1 username=bo password=pw
    follow b1
    enroll b1 bo-pass
    fill b1 isSetRetry=retry authenticationExecution=
    enroll b1 bo-pass authenticatorAttachment=
    fill b1 isSetRetry=retry authenticationExecution=
    enroll b1 bo-pass authenticatorAttachment=platform
    finish
fi

lost='{"flows":[{"alias":"needs-key","steps":[{"step":"auth-username-password-form"},{"step":"webauthn-authenticator"}]}]}'
if begin first-key "$(realm_of '[{"clientId":"needs","publicClient":true,"redirectUris":["http://app.example/*"],"flow":"needs-key"}]' "[$(person ann)]" "$lost")"; then
    go a1 $(door needs)
    fill a1 username=ann password=pw
    follow a1
    enroll a1 ann-blue
    look ann
    go b1 $(door needs)
    fill b1 username=ann password=pw
    present b1 ann-blue
    finish
fi
