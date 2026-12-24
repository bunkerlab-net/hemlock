# Authentication

Authenticators, form actions, required actions, flows, credentials and password policies. Provider ids and configuration keys are part of the realm JSON, so they keep their exact spelling.

## Flow engine


| ID | Feature | Does | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|
| AUTH-ENG-01 | Flow types | `basic-flow` holds authenticators and subflows, `form-flow` holds form actions, `client-flow` holds client authenticators | `services/src/main/java/org/keycloak/authentication/AuthenticationProcessor.java` | default | antigen | missing |
| AUTH-ENG-02 | Requirements | `REQUIRED`, `ALTERNATIVE`, `CONDITIONAL` (subflows only) and `DISABLED`; alternatives are ignored next to a required execution | `services/src/main/java/org/keycloak/authentication/DefaultAuthenticationFlow.java` | default | antigen | missing |
| AUTH-ENG-03 | Priorities | Executions run in ascending `priority`; the admin API raises and lowers them | `services/src/main/java/org/keycloak/authentication/DefaultAuthenticationFlow.java` | default | antigen | missing |
| AUTH-ENG-04 | Try another way | The user can choose among the alternative credentials that they have | `services/src/main/java/org/keycloak/authentication/AuthenticationSelectionResolver.java` | default | antigen | missing |
| AUTH-ENG-05 | Flow bindings | Realm bindings for browser, registration, direct grant, reset credentials, client authentication, docker and first broker login; clients can override browser and direct grant | `server-spi-private/src/main/java/org/keycloak/models/utils/AuthenticationFlowResolver.java` | default | antigen | missing |
| AUTH-ENG-06 | Restart and expiry | An expired login restarts from the `KC_RESTART` cookie; a stale page answers with "page has expired" | `services/src/main/java/org/keycloak/services/util/AuthenticationFlowURLHelper.java`, `services/src/main/java/org/keycloak/protocol/RestartLoginCookie.java` | default | antigen | missing |
| AUTH-ENG-07 | Several browser tabs | One root authentication session holds one session for each tab, found by `tab_id`; when one tab logs in, the others continue | `services/src/main/java/org/keycloak/services/managers/AuthenticationSessionManager.java` | default | antigen | missing |
| AUTH-ENG-08 | Level of authentication | `acr_values`, `claims` and the client default select the level; the reached level goes into `acr` | `services/src/main/java/org/keycloak/authentication/authenticators/util/AcrStore.java` | default | antigen | missing |
| AUTH-ENG-09 | Application-initiated actions | `kc_action` runs a required action for a logged-in user, and `kc_action_status` reports `success`, `cancelled` or `error` | `services/src/main/java/org/keycloak/services/managers/AuthenticationManager.java` | default | antigen | missing |
| AUTH-ENG-10 | Re-authentication | `prompt=login`, `max_age` and the action age limit force a new credential | `services/src/main/java/org/keycloak/services/managers/AuthenticationManager.java` | default | antigen | missing |
| AUTH-ENG-11 | Remember me | A persistent identity cookie and longer session lifespans | `services/src/main/java/org/keycloak/services/managers/AuthenticationManager.java` | default | antigen | missing |
| AUTH-ENG-12 | Brute force protection | Temporary, permanent, or permanent after temporary lockouts, by user; `linear` or `multiple` wait strategy | `services/src/main/java/org/keycloak/services/managers/DefaultBruteForceProtector.java` | default | antigen | missing |
| AUTH-ENG-13 | Action tokens | Signed, single-use, expiring links in emails, bound to an authentication session where one exists | `services/src/main/java/org/keycloak/authentication/actiontoken/ActionTokenHandler.java` | default | antigen | missing |

## Authenticators


| ID | Provider id | Does | Configuration | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|---|
| AUTH-EXE-01 | `auth-cookie` | Accept the SSO cookie |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/CookieAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-02 | `auth-username-password-form` | User name and password page; with passkeys on, also offers a passkey |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/UsernamePasswordFormFactory.java` | default | antigen | missing |
| AUTH-EXE-03 | `auth-username-form` | User name page |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/UsernameFormFactory.java` | default | antigen | missing |
| AUTH-EXE-04 | `auth-password-form` | Password page |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/PasswordFormFactory.java` | default | antigen | missing |
| AUTH-EXE-05 | `auth-otp-form` | One-time code page for TOTP and HOTP |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/OTPFormAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-06 | `auth-spnego` | Kerberos ticket through `Negotiate` |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/SpnegoAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-07 | `identity-provider-redirector` | Redirect to the provider in `kc_idp_hint` or to a default | `defaultProvider` | `services/src/main/java/org/keycloak/authentication/authenticators/browser/IdentityProviderAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-08 | `conditional-sub-flow-executed` | Condition: another subflow was or was not run | `flow_to_check`, `check_result` | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalSubFlowExecutedAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-09 | `conditional-client-scope` | Condition: a client scope is requested | `client_scope`, `negate` | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalClientScopeAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-10 | `conditional-user-role` | Condition: the user has a role | `condUserRole`, `negate` | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalRoleAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-11 | `conditional-user-configured` | Condition: the user has set up the other executions of this flow |  | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalUserConfiguredAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-12 | `conditional-level-of-authentication` | Condition: a level is requested and not yet reached | `loa-condition-level`, `loa-max-age` (36000) | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalLoaAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-13 | `conditional-user-attribute` | Condition: a user attribute has a value | `attribute_name`, `attribute_expected_value`, `include_group_attributes`, `not`, `regex` | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalUserAttributeValueFactory.java` | default | antigen | missing |
| AUTH-EXE-14 | `conditional-credential` | Condition: a credential type was or was not used in this login | `credentials`, `included` | `services/src/main/java/org/keycloak/authentication/authenticators/conditional/ConditionalCredentialAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-15 | `direct-grant-validate-otp` | Check the `totp` form field |  | `services/src/main/java/org/keycloak/authentication/authenticators/directgrant/ValidateOTP.java` | default | antigen | missing |
| AUTH-EXE-16 | `direct-grant-validate-password` | Check the `password` form field |  | `services/src/main/java/org/keycloak/authentication/authenticators/directgrant/ValidatePassword.java` | default | antigen | missing |
| AUTH-EXE-17 | `direct-grant-validate-username` | Check the `username` form field |  | `services/src/main/java/org/keycloak/authentication/authenticators/directgrant/ValidateUsername.java` | default | antigen | missing |
| AUTH-EXE-18 | `reset-credentials-choose-user` | Ask for a user name or email |  | `services/src/main/java/org/keycloak/authentication/authenticators/resetcred/ResetCredentialChooseUser.java` | default | antigen | missing |
| AUTH-EXE-19 | `reset-credential-email` | Send the reset email and wait | `force-login` (`only-federated`), `emailResendCooldownSeconds` | `services/src/main/java/org/keycloak/authentication/authenticators/resetcred/ResetCredentialEmail.java` | default | antigen | missing |
| AUTH-EXE-20 | `reset-otp` | Remove OTP devices and require a new one | `action_on_otp_reset_flag`: `Remove none`, `Remove one`, `Remove all` | `services/src/main/java/org/keycloak/authentication/authenticators/resetcred/ResetOTP.java` | default | antigen | missing |
| AUTH-EXE-21 | `reset-password` | Require a new password |  | `services/src/main/java/org/keycloak/authentication/authenticators/resetcred/ResetPassword.java` | default | antigen | missing |
| AUTH-EXE-22 | `idp-review-profile` | First broker login: review the profile | `update.profile.on.first.login`: `on`, `off`, `missing` | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpReviewProfileAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-23 | `idp-create-user-if-unique` | First broker login: create the user if email and user name are free | `require.password.update.after.registration` | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpCreateUserIfUniqueAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-24 | `idp-detect-existing-broker-user` | First broker login: continue only if the user exists |  | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpDetectExistingBrokerUserAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-25 | `idp-confirm-link` | First broker login: ask before linking |  | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpConfirmLinkAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-26 | `idp-confirm-override-link` | First broker login: ask before replacing a link |  | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpConfirmOverrideLinkAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-27 | `idp-email-verification` | First broker login: prove the existing account by email |  | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpEmailVerificationAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-28 | `idp-username-password-form` | First broker login: prove the existing account by password |  | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpUsernamePasswordFormFactory.java` | default | graft | missing |
| AUTH-EXE-29 | `idp-auto-link` | First broker login: link without a check |  | `services/src/main/java/org/keycloak/authentication/authenticators/broker/IdpAutoLinkAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-30 | `idp-add-organization-member` | First broker login: add the user to the provider's organization |  | `services/src/main/java/org/keycloak/organization/authentication/authenticators/broker/IdpOrganizationAuthenticatorFactory.java` | default | graft | missing |
| AUTH-EXE-31 | `auth-conditional-otp-form` | One-time code page under conditions | `otpControlAttribute`, `skipOtpRole`, `forceOtpRole`, `noOtpRequiredForHeaderPattern`, `forceOtpForHeaderPattern`, `defaultOtpOutcome` (`skip`, `force`) | `services/src/main/java/org/keycloak/authentication/authenticators/browser/ConditionalOtpFormAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-32 | `http-basic-authenticator` | User name and password from the `Authorization: Basic` header |  | `services/src/main/java/org/keycloak/protocol/saml/profile/ecp/authenticator/HttpBasicAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-33 | `auth-x509-client-username-form` | Client certificate with a confirmation page | `x509-cert-auth.*`: mapping source, user mapper, CRL, CRLDP, OCSP, key usage, policy, revalidation | `services/src/main/java/org/keycloak/authentication/authenticators/x509/X509ClientCertificateAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-34 | `direct-grant-auth-x509-username` | Client certificate in the direct grant | as above | `services/src/main/java/org/keycloak/authentication/authenticators/x509/ValidateX509CertificateUsernameFactory.java` | default | antigen | missing |
| AUTH-EXE-35 | `docker-http-basic-authenticator` | Basic authentication with Docker error bodies |  | `services/src/main/java/org/keycloak/protocol/docker/DockerAuthenticatorFactory.java` | disabled | capillary | missing |
| AUTH-EXE-36 | `webauthn-authenticator` | Security key as a second factor |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/WebAuthnAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-37 | `webauthn-authenticator-passwordless` | Security key or passkey as the only factor |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/WebAuthnPasswordlessAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-38 | `deny-access-authenticator` | Always deny | `denyErrorMessage` | `services/src/main/java/org/keycloak/authentication/authenticators/access/DenyAccessAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-39 | `allow-access-authenticator` | Always succeed |  | `services/src/main/java/org/keycloak/authentication/authenticators/access/AllowAccessAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-40 | `user-session-limits` | Limit the user's sessions | `userRealmLimit`, `userClientLimit`, `behavior` (`Deny new session`, `Terminate oldest session`), `errorMessage` | `services/src/main/java/org/keycloak/authentication/authenticators/sessionlimits/UserSessionLimitsAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-41 | `auth-recovery-authn-code-form` | Recovery code page |  | `services/src/main/java/org/keycloak/authentication/authenticators/browser/RecoveryAuthnCodesFormAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-42 | `organization` | Email first, then redirect to the organization's provider | `requiresUserMembership` | `services/src/main/java/org/keycloak/organization/authentication/authenticators/browser/OrganizationAuthenticatorFactory.java` | default | antigen | missing |
| AUTH-EXE-43 | `passkeys-authenticator` | Passkeys with browser autofill | feature `passkeys-conditional-ui-authenticator` | `services/src/main/java/org/keycloak/authentication/authenticators/browser/PasskeysConditionalUIAuthenticatorFactory.java` | deprecated | antigen | missing |

The client authenticators are in [oidc.md](oidc.md). Script authenticators from JAR files (`script-*`) are in [conflicts.md](conflicts.md).

## Registration form


| ID | Provider id | Does | Configuration | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|---|
| AUTH-FORM-01 | `registration-page-form` | The registration page, which runs the form actions below |  | `services/src/main/java/org/keycloak/authentication/forms/RegistrationPage.java` | default | antigen | missing |
| AUTH-FORM-02 | `registration-user-creation` | Validate the user profile and create the user; must be first |  | `services/src/main/java/org/keycloak/authentication/forms/RegistrationUserCreation.java` | default | antigen | missing |
| AUTH-FORM-03 | `registration-password-action` | Validate and store the password | `always_set_password_on_register_form` | `services/src/main/java/org/keycloak/authentication/forms/RegistrationPassword.java` | default | antigen | missing |
| AUTH-FORM-04 | `registration-recaptcha-action` | Google reCAPTCHA v2 and v3 | `site.key`, `secret.key`, `action`, `recaptcha.v3`, `useRecaptchaNet` | `services/src/main/java/org/keycloak/authentication/forms/RegistrationRecaptcha.java` | default | antigen | missing |
| AUTH-FORM-05 | `registration-recaptcha-enterprise` | Google reCAPTCHA Enterprise | `project.id`, `site.key`, `api.key`, `action`, `score.threshold`, `recaptcha.v3`, `useRecaptchaNet` | `services/src/main/java/org/keycloak/authentication/forms/RegistrationRecaptchaEnterprise.java` | default | antigen | missing |
| AUTH-FORM-06 | `registration-terms-and-conditions` | Ask to accept the terms |  | `services/src/main/java/org/keycloak/authentication/forms/RegistrationTermsAndConditions.java` | default | antigen | missing |

## Required actions

The defaults in a new realm are in [defaults.md](defaults.md). "AIA" means that a client can start the action with `kc_action`. Every action takes `max_auth_age`, 300 seconds by default.


| ID | Alias | Does | AIA | Configuration | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|---|---|
| AUTH-REQ-01 | `UPDATE_PASSWORD` | Set a new password | yes |  | `services/src/main/java/org/keycloak/authentication/requiredactions/UpdatePassword.java` | default | antigen | missing |
| AUTH-REQ-02 | `UPDATE_PROFILE` | Edit the profile | yes |  | `services/src/main/java/org/keycloak/authentication/requiredactions/UpdateProfile.java` | default | antigen | missing |
| AUTH-REQ-03 | `CONFIGURE_TOTP` | Set up an authenticator app, with a QR code or a text key | yes | `add-recovery-codes` | `services/src/main/java/org/keycloak/authentication/requiredactions/UpdateTotp.java` | default | antigen | missing |
| AUTH-REQ-04 | `VERIFY_EMAIL` | Confirm the email address through a link | yes | `emailResendCooldownSeconds` | `services/src/main/java/org/keycloak/authentication/requiredactions/VerifyEmail.java` | default | antigen | missing |
| AUTH-REQ-05 | `TERMS_AND_CONDITIONS` | Accept the terms; the time goes into the user attribute `terms_and_conditions` | no |  | `services/src/main/java/org/keycloak/authentication/requiredactions/TermsAndConditions.java` | default | antigen | missing |
| AUTH-REQ-06 | `webauthn-register` | Register a second-factor security key | yes |  | `services/src/main/java/org/keycloak/authentication/requiredactions/WebAuthnRegisterFactory.java` | default | antigen | missing |
| AUTH-REQ-07 | `webauthn-register-passwordless` | Register a passkey | yes |  | `services/src/main/java/org/keycloak/authentication/requiredactions/WebAuthnPasswordlessRegisterFactory.java` | default | antigen | missing |
| AUTH-REQ-08 | `update_user_locale` | Store the locale that the user chose; has no page | no |  | `services/src/main/java/org/keycloak/authentication/requiredactions/UpdateUserLocaleAction.java` | default | antigen | missing |
| AUTH-REQ-09 | `delete_account` | Delete the user's own account; needs client role `delete-account` | yes |  | `services/src/main/java/org/keycloak/authentication/requiredactions/DeleteAccount.java` | default | antigen | missing |
| AUTH-REQ-10 | `delete_credential` | Delete a credential, named as `delete_credential:<id>` | yes |  | `services/src/main/java/org/keycloak/authentication/requiredactions/DeleteCredentialAction.java` | default | antigen | missing |
| AUTH-REQ-11 | `VERIFY_PROFILE` | Ask for missing or invalid profile attributes | no |  | `services/src/main/java/org/keycloak/authentication/requiredactions/VerifyUserProfile.java` | default | antigen | missing |
| AUTH-REQ-12 | `CONFIGURE_RECOVERY_AUTHN_CODES` | Create recovery codes | yes | `warning_threshold` | `services/src/main/java/org/keycloak/authentication/requiredactions/RecoveryAuthnCodesAction.java` | default | antigen | missing |
| AUTH-REQ-13 | `UPDATE_EMAIL` | Change the email address and verify the new one | yes | `verifyEmail`, `emailResendCooldownSeconds` | `services/src/main/java/org/keycloak/authentication/requiredactions/UpdateEmail.java` | default | antigen | missing |
| AUTH-REQ-14 | `idp_link` | Link an identity provider, named as `idp_link:<alias>` | yes |  | `services/src/main/java/org/keycloak/broker/provider/IdpLinkAction.java` | default | graft | missing |
| AUTH-REQ-15 | `verifiable_credential_offer` | Show a credential offer for a wallet | yes |  | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/requiredactions/VerifiableCredentialOfferAction.java` | preview | capillary | missing |

## Action tokens

`typ` is the JWT type that `/login-actions/action-token` uses to choose a handler.


| ID | `typ` | Does | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|
| AUTH-TOK-01 | `reset-credentials` | Continue the reset credentials flow | `services/src/main/java/org/keycloak/authentication/actiontoken/resetcred/ResetCredentialsActionTokenHandler.java` | default | antigen | missing |
| AUTH-TOK-02 | `execute-actions` | Run the required actions that an administrator sent by email | `services/src/main/java/org/keycloak/authentication/actiontoken/execactions/ExecuteActionsActionTokenHandler.java` | default | antigen | missing |
| AUTH-TOK-03 | `verify-email` | Confirm an email address | `services/src/main/java/org/keycloak/authentication/actiontoken/verifyemail/VerifyEmailActionTokenHandler.java` | default | antigen | missing |
| AUTH-TOK-04 | `idp-verify-account-via-email` | Confirm the link to an identity provider | `services/src/main/java/org/keycloak/authentication/actiontoken/idpverifyemail/IdpVerifyAccountLinkActionTokenHandler.java` | default | graft | missing |
| AUTH-TOK-05 | `update-email` | Confirm a new email address | `services/src/main/java/org/keycloak/authentication/actiontoken/updateemail/UpdateEmailActionTokenHandler.java` | default | antigen | missing |
| AUTH-TOK-06 | `ORGIVT` | Accept an organization invitation | `services/src/main/java/org/keycloak/authentication/actiontoken/inviteorg/InviteOrgActionTokenHandler.java` | default | antigen | missing |
| AUTH-TOK-07 | `credential-offer` | Open a credential offer from an email | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/requiredactions/CredentialOfferActionTokenHandler.java` | preview | capillary | missing |

## Built-in flows

Flow aliases and execution order are exact. Priority is in parentheses. Entries marked with a feature exist only if the feature is on when the realm is created. In the master realm, the organization subflows are missing.


| ID | Alias | Type | Default executions | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|---|
| AUTH-FLOW-01 | `browser` | `basic-flow` | `auth-cookie` ALTERNATIVE (10)<br>`auth-spnego` DISABLED (20)<br>`identity-provider-redirector` ALTERNATIVE (25)<br>subflow `Organization` ALTERNATIVE (26), feature `organization`<br>subflow `forms` ALTERNATIVE (30) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-02 | `Organization` | `basic-flow` | subflow `Browser - Conditional Organization` CONDITIONAL (10) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-03 | `Browser - Conditional Organization` | `basic-flow` | `conditional-user-configured` REQUIRED (10)<br>`organization` ALTERNATIVE (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-04 | `forms` | `basic-flow` | `auth-username-password-form` REQUIRED (10)<br>subflow `Browser - Conditional 2FA` CONDITIONAL (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-05 | `Browser - Conditional 2FA` | `basic-flow` | `conditional-user-configured` REQUIRED (10)<br>`conditional-credential` REQUIRED (20), feature `passkeys`, config `browser-conditional-credential` with `credentials`=`webauthn-passwordless`<br>`auth-otp-form` ALTERNATIVE (30)<br>`webauthn-authenticator` DISABLED (40), feature `web-authn`<br>`auth-recovery-authn-code-form` DISABLED (50), feature `recovery-codes` | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-06 | `direct grant` | `basic-flow` | `direct-grant-validate-username` REQUIRED (10)<br>`direct-grant-validate-password` REQUIRED (20)<br>subflow `Direct Grant - Conditional OTP` CONDITIONAL (30) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-07 | `Direct Grant - Conditional OTP` | `basic-flow` | `conditional-user-configured` REQUIRED (10)<br>`direct-grant-validate-otp` REQUIRED (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-08 | `registration` | `basic-flow` | `registration-page-form` REQUIRED (10) with subflow `registration form` | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-09 | `registration form` | `form-flow` | `registration-user-creation` REQUIRED (20)<br>`registration-password-action` REQUIRED (50)<br>`registration-recaptcha-action` DISABLED (60)<br>`registration-terms-and-conditions` DISABLED (70) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-10 | `reset credentials` | `basic-flow` | `reset-credentials-choose-user` REQUIRED (10)<br>`reset-credential-email` REQUIRED (20)<br>`reset-password` REQUIRED (30)<br>subflow `Reset - Conditional OTP` CONDITIONAL (40) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-11 | `Reset - Conditional OTP` | `basic-flow` | `conditional-user-configured` REQUIRED (10)<br>`reset-otp` REQUIRED (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-12 | `clients` | `client-flow` | `attestation-based` ALTERNATIVE (5), feature `client-auth-abca`<br>`client-secret` ALTERNATIVE (10)<br>`client-jwt` ALTERNATIVE (20)<br>`client-secret-jwt` ALTERNATIVE (30)<br>`client-x509` ALTERNATIVE (40)<br>`federated-jwt` ALTERNATIVE (50), feature `client-auth-federated` | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | antigen | missing |
| AUTH-FLOW-13 | `first broker login` | `basic-flow` | `idp-review-profile` REQUIRED (10), config `review profile config` with `update.profile.on.first.login`=`missing`<br>subflow `User creation or linking` REQUIRED (20)<br>subflow `First Broker Login - Conditional Organization` CONDITIONAL (60), feature `organization` | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-14 | `User creation or linking` | `basic-flow` | `idp-create-user-if-unique` ALTERNATIVE (10), config `create unique user config` with `require.password.update.after.registration`=`false`<br>subflow `Handle Existing Account` ALTERNATIVE (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-15 | `Handle Existing Account` | `basic-flow` | `idp-confirm-link` REQUIRED (10)<br>subflow `Account verification options` REQUIRED (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-16 | `Account verification options` | `basic-flow` | `idp-email-verification` ALTERNATIVE (10)<br>subflow `Verify Existing Account by Re-authentication` ALTERNATIVE (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-17 | `Verify Existing Account by Re-authentication` | `basic-flow` | `idp-username-password-form` REQUIRED (10)<br>subflow `First broker login - Conditional 2FA` CONDITIONAL (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-18 | `First broker login - Conditional 2FA` | `basic-flow` | the same five executions as `Browser - Conditional 2FA`; the config alias is `first-broker-login-conditional-credential` | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-19 | `First Broker Login - Conditional Organization` | `basic-flow` | `conditional-user-configured` REQUIRED (10)<br>`idp-add-organization-member` REQUIRED (20) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | graft | missing |
| AUTH-FLOW-20 | `saml ecp` | `basic-flow` | `http-basic-authenticator` REQUIRED (10) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | artery | missing |
| AUTH-FLOW-21 | `docker auth` | `basic-flow` | `docker-http-basic-authenticator` REQUIRED (10) | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` | default | capillary | missing |

## Credential types

`type`, `secretData` and `credentialData` are part of user exports, so the JSON inside them must match Keycloak.


| ID | Type | Does | Provider | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|---|
| AUTH-CRED-01 | `password` | One password for each user, with history | `keycloak-password` | `services/src/main/java/org/keycloak/credential/PasswordCredentialProviderFactory.java` | default | antigen | missing |
| AUTH-CRED-02 | `otp` | TOTP or HOTP secret with digits, period, algorithm and counter; several per user | `keycloak-otp` | `services/src/main/java/org/keycloak/credential/OTPCredentialProviderFactory.java` | default | antigen | missing |
| AUTH-CRED-03 | `webauthn` | Security key: AAGUID, credential id, public key, counter, transports | `keycloak-webauthn` | `services/src/main/java/org/keycloak/credential/WebAuthnCredentialProviderFactory.java` | default | antigen | missing |
| AUTH-CRED-04 | `webauthn-passwordless` | Passkey, same data | `keycloak-webauthn-passwordless` | `services/src/main/java/org/keycloak/credential/WebAuthnPasswordlessCredentialProviderFactory.java` | default | antigen | missing |
| AUTH-CRED-05 | `recovery-authn-codes` | Hashed recovery codes and the next one to use | `keycloak-recovery-authn-codes` | `services/src/main/java/org/keycloak/credential/RecoveryAuthnCodesCredentialProviderFactory.java` | default | antigen | missing |


| ID | Application id | Does | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|
| AUTH-OTPAPP-01 | `freeotp` | Listed on the setup page if the OTP policy works with FreeOTP | `services/src/main/java/org/keycloak/authentication/otp/FreeOTPProvider.java` | default | antigen | missing |
| AUTH-OTPAPP-02 | `google` | Listed if the policy works with Google Authenticator | `services/src/main/java/org/keycloak/authentication/otp/GoogleAuthenticatorProvider.java` | default | antigen | missing |
| AUTH-OTPAPP-03 | `microsoft-authenticator` | Listed if the policy works with Microsoft Authenticator | `services/src/main/java/org/keycloak/authentication/otp/MicrosoftAuthenticatorOTPProvider.java` | default | antigen | missing |

## Password hashing


| ID | Algorithm | Parameters | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|
| AUTH-HASH-01 | `argon2` | Default outside FIPS: Argon2id 1.3, 7168 KB, 5 iterations, parallelism 1, 32 bytes, 16 byte salt | `crypto/default/src/main/java/org/keycloak/crypto/hash/Argon2PasswordHashProviderFactory.java` | default | clot | missing |
| AUTH-HASH-02 | `pbkdf2-sha512` | 210000 iterations | `server-spi-private/src/main/java/org/keycloak/credential/hash/Pbkdf2Sha512PasswordHashProviderFactory.java` | default | clot | missing |
| AUTH-HASH-03 | `pbkdf2-sha256` | 600000 iterations | `server-spi-private/src/main/java/org/keycloak/credential/hash/Pbkdf2Sha256PasswordHashProviderFactory.java` | default | clot | missing |
| AUTH-HASH-04 | `pbkdf2` | HMAC-SHA1, 1300000 iterations | `server-spi-private/src/main/java/org/keycloak/credential/hash/Pbkdf2PasswordHashProviderFactory.java` | deprecated | clot | missing |

A login with a hash that does not match the current policy stores a new hash.

## Password policies

The realm field `passwordPolicy` holds them as `id(value) and id(value)`. Several rows set a rule for the login, not for the password text.


| ID | Policy id | Does | Default value | Java source | Level | Crate | Status |
|---|---|---|---|---|---|---|---|
| AUTH-PWD-01 | `length` | Least length | `8` | `server-spi-private/src/main/java/org/keycloak/policy/LengthPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-02 | `maxLength` | Greatest length | `64` | `server-spi-private/src/main/java/org/keycloak/policy/MaximumLengthPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-03 | `digits` | Least number of digits | `1` | `server-spi-private/src/main/java/org/keycloak/policy/DigitsPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-04 | `lowerCase` | Least number of lowercase letters | `1` | `server-spi-private/src/main/java/org/keycloak/policy/LowerCasePasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-05 | `upperCase` | Least number of uppercase letters | `1` | `server-spi-private/src/main/java/org/keycloak/policy/UpperCasePasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-06 | `specialChars` | Least number of special characters | `1` | `server-spi-private/src/main/java/org/keycloak/policy/SpecialCharsPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-07 | `notUsername` | Must differ from the user name |  | `server-spi-private/src/main/java/org/keycloak/policy/NotUsernamePasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-08 | `notContainsUsername` | Must not contain the user name |  | `server-spi-private/src/main/java/org/keycloak/policy/NotContainsUsernamePasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-09 | `notEmail` | Must differ from the email address |  | `server-spi-private/src/main/java/org/keycloak/policy/NotEmailPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-10 | `regexPattern` | Must match a regular expression |  | `server-spi-private/src/main/java/org/keycloak/policy/RegexPatternsPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-11 | `passwordHistory` | Must differ from the last passwords | `3` | `server-spi-private/src/main/java/org/keycloak/policy/HistoryPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-12 | `passwordAge` | Must differ from passwords used in the last days | `30` | `server-spi-private/src/main/java/org/keycloak/policy/AgePasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-13 | `passwordBlacklist` | Must not be in a list file, checked with a Bloom filter | empty | `server-spi-private/src/main/java/org/keycloak/policy/DenylistPasswordPolicyProviderFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/policy/QuarkusDenylistPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-14 | `forceExpiredPasswordChange` | Days until the user must change the password | `365` | `server-spi-private/src/main/java/org/keycloak/policy/ForceExpiredPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-15 | `hashAlgorithm` | Hash algorithm | `argon2` | `server-spi-private/src/main/java/org/keycloak/policy/HashAlgorithmPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-16 | `hashIterations` | Hash iterations | `-1`, the algorithm's default | `server-spi-private/src/main/java/org/keycloak/policy/HashIterationsPasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-17 | `maxAuthAge` | Greatest age in seconds of the login for a password change | `300` | `server-spi-private/src/main/java/org/keycloak/policy/MaxAuthAgePasswordPolicyProviderFactory.java` | default | antigen | missing |
| AUTH-PWD-18 | `recoveryCodesWarningThreshold` | Warn when this many recovery codes are left | `4` | `server-spi-private/src/main/java/org/keycloak/policy/RecoveryCodesWarningThresholdPasswordPolicyProviderFactory.java` | default | antigen | missing |

## Count

Provider factories, from the Keycloak source tree:

```sh
for s in authentication.AuthenticatorFactory authentication.FormAuthenticatorFactory \
  authentication.FormActionFactory authentication.RequiredActionFactory \
  authentication.actiontoken.ActionTokenHandlerFactory \
  authentication.otp.OTPApplicationProviderFactory credential.CredentialProviderFactory \
  credential.hash.PasswordHashProviderFactory policy.PasswordPolicyProviderFactory; do
  n=$(find . -path "*/src/main/*META-INF/services/org.keycloak.$s" -not -path './test*' \
    -exec grep -hE "^org\.keycloak" {} + | wc -l)
  echo "$n $s"
done
```

| Factory | Source | Rows |
|---|---|---|
| `AuthenticatorFactory` | 43 | 43 (AUTH-EXE) |
| `FormAuthenticatorFactory`, `FormActionFactory` | 1 and 5 | 6 (AUTH-FORM) |
| `RequiredActionFactory` | 15 | 15 (AUTH-REQ) |
| `ActionTokenHandlerFactory` | 7 | 7 (AUTH-TOK) |
| `OTPApplicationProviderFactory` | 3 | 3 (AUTH-OTPAPP) |
| `CredentialProviderFactory` | 5 | 5 (AUTH-CRED) |
| `PasswordHashProviderFactory` | 4 | 4 (AUTH-HASH) |
| `PasswordPolicyProviderFactory` | 19 | 18 (AUTH-PWD) |

`QuarkusDenylistPasswordPolicyProviderFactory` only replaces the default list folder of `passwordBlacklist`, so both classes share one row.

Flows: `grep -cE 'addAuthenticationFlow\(' server-spi-private/src/main/java/org/keycloak/models/utils/DefaultAuthenticationFlows.java` prints 21, and AUTH-FLOW has 21 rows. The 13 rows of AUTH-ENG describe behaviour that has no factory to count.
