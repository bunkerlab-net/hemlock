# Pages, emails and themes

Everything Keycloak shows to people. Templates are FreeMarker files in `themes/src/main/resources/theme`; the login theme `keycloak.v2` replaces most files of `base`.

## Login pages

| ID | Template | Shows | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-LOGIN-01 | `template.ftl` | Page frame: logo, realm name, language menu, messages, "try another way" | `themes/src/main/resources/theme/base/login/template.ftl` | default | skin | done |
| PAGE-LOGIN-02 | `login.ftl` | User name and password, "remember me", identity providers | `themes/src/main/resources/theme/base/login/login.ftl` | default | skin | done |
| PAGE-LOGIN-03 | `login-username.ftl` | User name only | `themes/src/main/resources/theme/base/login/login-username.ftl` | default | skin | done |
| PAGE-LOGIN-04 | `login-password.ftl` | Password only | `themes/src/main/resources/theme/base/login/login-password.ftl` | default | skin | done |
| PAGE-LOGIN-05 | `login-otp.ftl` | OTP code with a choice of devices | `themes/src/main/resources/theme/base/login/login-otp.ftl` | default | skin | done |
| PAGE-LOGIN-06 | `login-recovery-authn-code-input.ftl` | One recovery code | `themes/src/main/resources/theme/base/login/login-recovery-authn-code-input.ftl` | default | skin | done |
| PAGE-LOGIN-07 | `login-recovery-authn-code-config.ftl` | New recovery codes, with print and download | `themes/src/main/resources/theme/base/login/login-recovery-authn-code-config.ftl` | default | skin | done |
| PAGE-LOGIN-08 | `login-config-totp.ftl` | QR code and secret for a new OTP device | `themes/src/main/resources/theme/base/login/login-config-totp.ftl` | default | skin | done |
| PAGE-LOGIN-09 | `login-reset-password.ftl` | Ask for the user name to reset the password | `themes/src/main/resources/theme/base/login/login-reset-password.ftl` | default | skin | done |
| PAGE-LOGIN-10 | `login-reset-otp.ftl` | Choose the OTP device to replace | `themes/src/main/resources/theme/base/login/login-reset-otp.ftl` | default | skin | done |
| PAGE-LOGIN-11 | `login-update-password.ftl` | New password, with "sign out from other devices" | `themes/src/main/resources/theme/base/login/login-update-password.ftl` | default | skin | done |
| PAGE-LOGIN-12 | `login-update-profile.ftl` | Profile form of the required action | `themes/src/main/resources/theme/base/login/login-update-profile.ftl` | default | skin | done |
| PAGE-LOGIN-13 | `idp-review-user-profile.ftl` | Profile form at the first broker login | `themes/src/main/resources/theme/base/login/idp-review-user-profile.ftl` | default | skin | done |
| PAGE-LOGIN-14 | `update-email.ftl` | New email address | `themes/src/main/resources/theme/base/login/update-email.ftl` | default | skin | done |
| PAGE-LOGIN-15 | `register.ftl` | Registration form | `themes/src/main/resources/theme/base/login/register.ftl` | default | skin | done |
| PAGE-LOGIN-16 | `terms.ftl` | Terms and conditions | `themes/src/main/resources/theme/base/login/terms.ftl` | default | skin | done |
| PAGE-LOGIN-17 | `login-verify-email.ftl` | Email was sent, with a link to send again | `themes/src/main/resources/theme/base/login/login-verify-email.ftl` | default | skin | done |
| PAGE-LOGIN-18 | `login-idp-link-confirm.ftl` | Account exists: review the profile or link | `themes/src/main/resources/theme/base/login/login-idp-link-confirm.ftl` | default | skin | done |
| PAGE-LOGIN-19 | `login-idp-link-confirm-override.ftl` | Replace the existing link | `themes/src/main/resources/theme/base/login/login-idp-link-confirm-override.ftl` | default | skin | done |
| PAGE-LOGIN-20 | `login-idp-link-email.ftl` | Email for the link was sent | `themes/src/main/resources/theme/base/login/login-idp-link-email.ftl` | default | skin | done |
| PAGE-LOGIN-21 | `link-idp-action.ftl` | Confirm a link to an identity provider | `themes/src/main/resources/theme/base/login/link-idp-action.ftl` | default | skin | done |
| PAGE-LOGIN-22 | `login-oauth-grant.ftl` | Consent page with scopes | `themes/src/main/resources/theme/base/login/login-oauth-grant.ftl` | default | skin | done |
| PAGE-LOGIN-23 | `login-oauth2-device-verify-user-code.ftl` | Enter the device code | `themes/src/main/resources/theme/base/login/login-oauth2-device-verify-user-code.ftl` | default | skin | done |
| PAGE-LOGIN-24 | `login-page-expired.ftl` | Restart or continue the login | `themes/src/main/resources/theme/base/login/login-page-expired.ftl` | default | skin | done |
| PAGE-LOGIN-25 | `select-authenticator.ftl` | Choose another authentication method | `themes/src/main/resources/theme/base/login/select-authenticator.ftl` | default | skin | done |
| PAGE-LOGIN-26 | `select-organization.ftl` | Choose an organization | `themes/src/main/resources/theme/base/login/select-organization.ftl` | default | skin | done |
| PAGE-LOGIN-27 | `login-x509-info.ftl` | Confirm the certificate identity | `themes/src/main/resources/theme/base/login/login-x509-info.ftl` | default | skin | done |
| PAGE-LOGIN-28 | `webauthn-authenticate.ftl` | Log in with a security key | `themes/src/main/resources/theme/base/login/webauthn-authenticate.ftl` | default | skin | done |
| PAGE-LOGIN-29 | `webauthn-register.ftl` | Register a security key | `themes/src/main/resources/theme/base/login/webauthn-register.ftl` | default | skin | done |
| PAGE-LOGIN-30 | `webauthn-error.ftl` | Security key failed | `themes/src/main/resources/theme/base/login/webauthn-error.ftl` | default | skin | done |
| PAGE-LOGIN-31 | `passkeys.ftl` | Shared part: passkey script for other pages | `themes/src/main/resources/theme/base/login/passkeys.ftl` | default | skin | done |
| PAGE-LOGIN-32 | `login-passkeys-conditional-authenticate.ftl` | Passkey login with autofill | `themes/src/main/resources/theme/base/login/login-passkeys-conditional-authenticate.ftl` | default | skin | done |
| PAGE-LOGIN-33 | `delete-credential.ftl` | Confirm that a credential is deleted | `themes/src/main/resources/theme/base/login/delete-credential.ftl` | default | skin | done |
| PAGE-LOGIN-34 | `delete-account-confirm.ftl` | Confirm that the account is deleted | `themes/src/main/resources/theme/base/login/delete-account-confirm.ftl` | default | skin | done |
| PAGE-LOGIN-35 | `logout-confirm.ftl` | Confirm logout | `themes/src/main/resources/theme/base/login/logout-confirm.ftl` | default | skin | done |
| PAGE-LOGIN-36 | `frontchannel-logout.ftl` | Loads the logout URL of each client in an iframe | `themes/src/main/resources/theme/base/login/frontchannel-logout.ftl` | default | skin | done |
| PAGE-LOGIN-37 | `info.ftl` | Message with a link to continue | `themes/src/main/resources/theme/base/login/info.ftl` | default | skin | done |
| PAGE-LOGIN-38 | `error.ftl` | Error with a link to the application | `themes/src/main/resources/theme/base/login/error.ftl` | default | skin | done |
| PAGE-LOGIN-39 | `code.ftl` | Shows the code for `urn:ietf:wg:oauth:2.0:oob` | `themes/src/main/resources/theme/base/login/code.ftl` | default | skin | done |
| PAGE-LOGIN-40 | `cli_splash.ftl` | Text page for command-line logins | `themes/src/main/resources/theme/base/login/cli_splash.ftl` | default | skin | done |
| PAGE-LOGIN-41 | `saml-post-form.ftl` | Form that posts a SAML message | `themes/src/main/resources/theme/base/login/saml-post-form.ftl` | default | skin | done |
| PAGE-LOGIN-42 | `login-oid4vp.ftl` | `scripts/wallet-browser.sh` decodes the QR code with ZBar and checks the wallet link without JavaScript, keyboard focus, accessible names and live expiry status, phone layout, 400% zoom, dark mode and right-to-left text. | `themes/src/main/resources/theme/keycloak.v2/login/login-oid4vp.ftl` | experimental | skin | done |
| PAGE-LOGIN-43 | `oid4vc-credential-offer.ftl` | QR code or link with a credential offer | `themes/src/main/resources/theme/keycloak.v2/login/oid4vc-credential-offer.ftl` | preview | skin | done |
| PAGE-LOGIN-44 | `qr-code.ftl` | Shared part: QR code | `themes/src/main/resources/theme/keycloak.v2/login/qr-code.ftl` | default | skin | done |
| PAGE-LOGIN-45 | `footer.ftl` | Shared part: footer | `themes/src/main/resources/theme/base/login/footer.ftl` | default | skin | n/a |
| PAGE-LOGIN-46 | `buttons.ftl` | Shared part: buttons | `themes/src/main/resources/theme/keycloak.v2/login/buttons.ftl` | default | skin | done |
| PAGE-LOGIN-47 | `divider.ftl` | Shared part: divider | `themes/src/main/resources/theme/keycloak.v2/login/divider.ftl` | default | skin | done |
| PAGE-LOGIN-48 | `field.ftl` | Shared part: input fields | `themes/src/main/resources/theme/keycloak.v2/login/field.ftl` | default | skin | done |
| PAGE-LOGIN-49 | `social-providers.ftl` | Shared part: identity provider list | `themes/src/main/resources/theme/keycloak.v2/login/social-providers.ftl` | default | skin | done |
| PAGE-LOGIN-50 | `password-commons.ftl` | Shared part: "sign out from other devices" | `themes/src/main/resources/theme/base/login/password-commons.ftl` | default | skin | done |
| PAGE-LOGIN-51 | `password-validation.ftl` | Shared part: live check of the password policy | `themes/src/main/resources/theme/keycloak.v2/login/password-validation.ftl` | default | skin | n/a |
| PAGE-LOGIN-52 | `register-commons.ftl` | Shared part: accept terms | `themes/src/main/resources/theme/base/login/register-commons.ftl` | default | skin | done |
| PAGE-LOGIN-53 | `user-profile-commons.ftl` | Shared part: attribute fields with input annotations | `themes/src/main/resources/theme/base/login/user-profile-commons.ftl` | default | skin | done |

## Other pages

| ID | Page | Shows | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-OTHER-01 | Welcome page | `/`: create the first admin from localhost, or a link to the console | `themes/src/main/resources/theme/keycloak/welcome/index.ftl` | default | skin | done |
| PAGE-OTHER-02 | Status iframe | `login-status-iframe.html`, checks the session cookie | `services/src/main/resources/org/keycloak/protocol/oidc/endpoints/login-status-iframe.ftl` | default | skin | done |
| PAGE-OTHER-03 | Third-party cookie check, step 1 | Asks for storage access and sets a test cookie | `services/src/main/resources/org/keycloak/protocol/oidc/endpoints/3p-cookies-step1.html` | default | skin | done |
| PAGE-OTHER-04 | Third-party cookie check, step 2 | Reports the result with `postMessage` | `services/src/main/resources/org/keycloak/protocol/oidc/endpoints/3p-cookies-step2.html` | default | skin | done |
| PAGE-OTHER-05 | `form_post` page | Form that posts the authorization response | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCRedirectUriBuilder.java` | default | skin | done |
| PAGE-OTHER-06 | API reference | Scalar at `/openapi/ui` on the management port. `heart/src/circulation_tests.blood` checks the page, CSP and local script. | `quarkus/config-api/src/main/java/org/keycloak/config/OpenApiOptions.java` | default | heart | done |

## Scripts in the pages

These files are JavaScript. [conflicts.md](conflicts.md) lists what can replace each one.

| ID | Script | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-JS-01 | `authChecker.js` | Notices a login in another tab and an expired session | `themes/src/main/resources/theme/base/login/resources/js/authChecker.js` | default | skin | n/a |
| PAGE-JS-02 | `common.js` | Message formats and small helpers | `themes/src/main/resources/theme/base/login/resources/js/common.js` | default | skin | n/a |
| PAGE-JS-03 | `kcMultivalued.js` | Adds and removes values of an attribute | `themes/src/main/resources/theme/base/login/resources/js/kcMultivalued.js` | default | skin | n/a |
| PAGE-JS-04 | `kcNumberFormat.js` | Formats numbers while the user types | `themes/src/main/resources/theme/base/login/resources/js/kcNumberFormat.js` | default | skin | n/a |
| PAGE-JS-05 | `kcNumberUnFormat.js` | Removes the format before the form is sent | `themes/src/main/resources/theme/base/login/resources/js/kcNumberUnFormat.js` | default | skin | n/a |
| PAGE-JS-06 | `menu-button-links.js` | Keyboard control of the language menu | `themes/src/main/resources/theme/base/login/resources/js/menu-button-links.js` | default | skin | n/a |
| PAGE-JS-07 | `passkeysConditionalAuth.js` | Passkey autofill | `themes/src/main/resources/theme/base/login/resources/js/passkeysConditionalAuth.js` | default | skin | done |
| PAGE-JS-08 | `passwordVisibility.js` | Shows and hides the password | `themes/src/main/resources/theme/base/login/resources/js/passwordVisibility.js` | default | skin | n/a |
| PAGE-JS-09 | `userProfile.js` | Runs the attribute scripts | `themes/src/main/resources/theme/base/login/resources/js/userProfile.js` | default | skin | n/a |
| PAGE-JS-10 | `webauthnAuthenticate.js` | Calls `navigator.credentials.get` | `themes/src/main/resources/theme/base/login/resources/js/webauthnAuthenticate.js` | default | skin | done |
| PAGE-JS-11 | `webauthnRegister.js` | Calls `navigator.credentials.create` | `themes/src/main/resources/theme/base/login/resources/js/webauthnRegister.js` | default | skin | done |
| PAGE-JS-12 | `password-policy.js` | Checks a new password against the policy | `themes/src/main/resources/theme/keycloak.v2/login/resources/js/password-policy.js` | default | skin | n/a |
| PAGE-JS-13 | `keycloak.v2` `userProfile.js` | Variant for the new theme | `themes/src/main/resources/theme/keycloak.v2/login/resources/js/userProfile.js` | default | skin | n/a |

## Emails

Each has an HTML and a text form and a subject message.

| ID | Template | Sent | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-MAIL-01 | `template.ftl` | HTML frame for the others | `themes/src/main/resources/theme/base/email/html/template.ftl` | default | skin | done |
| PAGE-MAIL-02 | `email-verification.ftl` | Link to verify the email address | `themes/src/main/resources/theme/base/email/html/email-verification.ftl` | default | skin | done |
| PAGE-MAIL-03 | `email-verification-with-code.ftl` | Code to verify the email address | `themes/src/main/resources/theme/base/email/html/email-verification-with-code.ftl` | default | skin | done |
| PAGE-MAIL-04 | `email-update-confirmation.ftl` | Link to confirm a new address | `themes/src/main/resources/theme/base/email/html/email-update-confirmation.ftl` | default | skin | done |
| PAGE-MAIL-05 | `password-reset.ftl` | Link to reset the password | `themes/src/main/resources/theme/base/email/html/password-reset.ftl` | default | skin | done |
| PAGE-MAIL-06 | `executeActions.ftl` | Link to required actions, sent by an administrator | `themes/src/main/resources/theme/base/email/html/executeActions.ftl` | default | skin | done |
| PAGE-MAIL-07 | `identity-provider-link.ftl` | Link to confirm an identity provider | `themes/src/main/resources/theme/base/email/html/identity-provider-link.ftl` | default | skin | done |
| PAGE-MAIL-08 | `org-invite.ftl` | Invitation to an organization | `themes/src/main/resources/theme/base/email/html/org-invite.ftl` | default | skin | done |
| PAGE-MAIL-09 | `email-test.ftl` | Test of the mail server settings | `themes/src/main/resources/theme/base/email/html/email-test.ftl` | default | skin | done |
| PAGE-MAIL-10 | `workflow-notification.ftl` | Message of a workflow step | `themes/src/main/resources/theme/base/email/html/workflow-notification.ftl` | default | skin | done |
| PAGE-MAIL-11 | `verifiable-credential-offer.ftl` | Link to a credential offer | `themes/src/main/resources/theme/base/email/html/verifiable-credential-offer.ftl` | preview | skin | done |
| PAGE-MAIL-12 | `event-login_error.ftl` | Failed login | `themes/src/main/resources/theme/base/email/html/event-login_error.ftl` | default | skin | done |
| PAGE-MAIL-13 | `event-update_password.ftl` | Password was changed | `themes/src/main/resources/theme/base/email/html/event-update_password.ftl` | default | skin | done |
| PAGE-MAIL-14 | `event-update_totp.ftl` | OTP device was added | `themes/src/main/resources/theme/base/email/html/event-update_totp.ftl` | default | skin | done |
| PAGE-MAIL-15 | `event-remove_totp.ftl` | OTP device was removed | `themes/src/main/resources/theme/base/email/html/event-remove_totp.ftl` | default | skin | done |
| PAGE-MAIL-16 | `event-update_credential.ftl` | Credential was changed | `themes/src/main/resources/theme/base/email/html/event-update_credential.ftl` | default | skin | done |
| PAGE-MAIL-17 | `event-remove_credential.ftl` | Credential was removed | `themes/src/main/resources/theme/base/email/html/event-remove_credential.ftl` | default | skin | done |
| PAGE-MAIL-18 | `event-user_disabled_by_permanent_lockout.ftl` | Account is locked | `themes/src/main/resources/theme/base/email/html/event-user_disabled_by_permanent_lockout.ftl` | default | skin | done |
| PAGE-MAIL-19 | `event-user_disabled_by_temporary_lockout.ftl` | Account is locked for a time | `themes/src/main/resources/theme/base/email/html/event-user_disabled_by_temporary_lockout.ftl` | default | skin | done |

## Themes and messages

| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-THEME-01 | Theme types | `login`, `account`, `admin`, `email`, `welcome`, `common` | `server-spi/src/main/java/org/keycloak/theme/Theme.java` | default | skin | done |
| PAGE-THEME-02 | Theme inheritance | `theme.properties` with `parent`, `import`, `styles`, `scripts`, `locales`, `darkMode`. There is one theme, see CONF-10 in [decisions.md](decisions.md) | `services/src/main/java/org/keycloak/theme/DefaultThemeManager.java` | default | skin | n/a |
| PAGE-THEME-03 | Custom themes | A folder or a JAR with FreeMarker templates. There is one theme, see CONF-10 in [decisions.md](decisions.md) | `services/src/main/java/org/keycloak/theme/FolderThemeProvider.java` | default | skin | n/a |
| PAGE-THEME-04 | Resource paths | `/resources/{version}/{theme type}/{theme}/{path}`, with gzip and long cache | `services/src/main/java/org/keycloak/services/resources/ThemeResource.java` | default | skin | done |
| PAGE-THEME-05 | Messages | English: 526 login, 73 email, 386 account and 123 admin keys in `base` | `themes/src/main/resources/theme/base/login/messages/messages_en.properties` | default | skin | done |
| PAGE-THEME-06 | Translations | 41 locales, from the community files | `themes/src/main/resources-community/theme/base/login/messages/messages_de.properties` | default | skin | done |
| PAGE-THEME-07 | Text direction | Right-to-left languages | `services/src/main/java/org/keycloak/theme/beans/LocaleBean.java` | default | skin | done |
| PAGE-THEME-08 | Welcome theme | Chosen by configuration, not by realm | `services/src/main/java/org/keycloak/services/resources/WelcomeResource.java` | default | skin | n/a |

## Account console

A React application in Keycloak. It uses the account REST API, rows HTTP-ACCT.

| ID | Page | Shows | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-ACCT-01 | Personal info | Edit profile, language, change email and delete account when enabled | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-02 | Signing in | Credentials and their labels in stored order. Set up, update and remove credentials. | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-03 | Device activity | Sessions with sign-out | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-04 | Linked accounts | Find, link and unlink identity providers | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-05 | Applications | Clients, consents and offline access | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-06 | Groups | Direct and inherited memberships | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-07 | Organizations | Search memberships by name or domain. `scripts/account-browser.sh` | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-08 | Resources | Share UMA resources, review requests and remove shares. `scripts/account-browser.sh` | `js/apps/account-ui/src/routes.tsx` | default | skin | done |
| PAGE-ACCT-09 | Verifiable credentials | Issue to a wallet, search the issued credentials and revoke a grant or a single credential. `scripts/admin-credentials-browser.sh` | `js/apps/account-ui/src/routes.tsx` | preview | skin | done |
| PAGE-ACCT-10 | Content | Extra modules in a customer theme's `content.json`. Hemlock has one theme. See CONF-10 in [decisions.md](decisions.md) | `js/apps/account-ui/src/root/Root.tsx` | default | skin | n/a |

## Admin console

A React application in Keycloak. It uses the admin REST API. One row for each `routes` file.

| ID | Area | Pages | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PAGE-ADMIN-00 | Frame | Sign in, navigation and realm selection | `js/apps/admin-ui/src` | default | skin | done |
| PAGE-ADMIN-01 | Dashboard | Server info, features and providers. `scripts/admin-orgs-browser.sh` | `js/apps/admin-ui/src/dashboard/routes.ts` | default | skin | done |
| PAGE-ADMIN-02 | Realms | Search, create, import and delete. `scripts/admin-orgs-browser.sh` | `js/apps/admin-ui/src/realm/routes.ts` | default | skin | done |
| PAGE-ADMIN-03 | Realm settings | Keys, user profile, unmanaged attributes, localization, client policies and theme selection. Custom themes and Quick Theme are out of scope: Hemlock supplies its own appearance. | `js/apps/admin-ui/src/realm-settings/routes.ts` | default | skin | done |
| PAGE-ADMIN-04 | Clients | List, create, import, settings, keys, credentials, roles, scopes, evaluation, sessions, service accounts, advanced settings, installation files and user and admin events | `js/apps/admin-ui/src/clients/routes.ts` | default | skin | done |
| PAGE-ADMIN-04A | Client authorization | Settings, resources, scopes, policies, permissions, evaluation, export and import. `scripts/admin-rights-browser.sh` checks the decisions with UMA tickets. | `js/apps/admin-ui/src/clients/routes.ts` | default | skin | done |
| PAGE-ADMIN-04B | Client registration | Initial access tokens and registration policies. `scripts/admin-orgs-browser.sh` | `js/apps/admin-ui/src/clients/routes.ts` | default | skin | done |
| PAGE-ADMIN-05 | Client scopes | List, create, settings, assigned type in settings and for one or more scopes in the list, mappers, role scope mappings and admin events | `js/apps/admin-ui/src/client-scopes/routes.ts` | default | skin | done |
| PAGE-ADMIN-06 | Realm roles | List, create, details, attributes, composite roles, users in role, default roles and admin events | `js/apps/admin-ui/src/realm-roles/routes.ts` | default | skin | done |
| PAGE-ADMIN-07 | Users | Search, create and delete | `js/apps/admin-ui/src/user/routes.ts` | default | skin | done |
| PAGE-ADMIN-07A | User details | Profile, attributes, credentials, roles, groups, consents, sessions, linked accounts, impersonation, organization membership and invitations, scheduled workflows and steps | `js/apps/admin-ui/src/user/routes.ts` | default | skin | done |
| PAGE-ADMIN-07B | User events | User and admin events for a user | `js/apps/admin-ui/src/user/routes.ts` | default | skin | done |
| PAGE-ADMIN-08 | Groups | Group tree, create, rename, move, attributes, members, role mapping, default groups and admin, membership and child group events | `js/apps/admin-ui/src/groups/routes.ts` | default | skin | done |
| PAGE-ADMIN-09 | Sessions | All sessions, revocation | `js/apps/admin-ui/src/sessions/routes.ts` | default | skin | done |
| PAGE-ADMIN-10 | Events | User and admin events | `js/apps/admin-ui/src/events/routes.ts` | default | skin | done |
| PAGE-ADMIN-11 | Authentication | Flow editor with diagram, required actions, policies | `js/apps/admin-ui/src/authentication/routes.ts` | default | skin | done |
| PAGE-ADMIN-12 | Identity providers | List, create for enabled types, mappers, order | `js/apps/admin-ui/src/identity-providers/routes.ts` | default | skin | done |
| PAGE-ADMIN-13 | User federation | LDAP and Kerberos. Hemlock does not load Java storage providers. | `js/apps/admin-ui/src/user-federation/routes.ts` | default | skin | done |
| PAGE-ADMIN-14 | Organizations | Settings, domains, attributes, members, invitations, providers, groups, admin events, membership and child group events. `scripts/admin-orgs-browser.sh` | `js/apps/admin-ui/src/organizations/routes.ts` | default | skin | done |
| PAGE-ADMIN-15 | Permissions | Fine-grained admin permissions, policies and evaluation. `scripts/admin-rights-browser.sh` gives an administrator access to members of one group. | `js/apps/admin-ui/src/permissions-configuration/routes.ts` | default | skin | done |
| PAGE-ADMIN-16 | Workflows | Search, create, edit, copy and delete workflows. `scripts/admin-orgs-browser.sh` | `js/apps/admin-ui/src/workflows/routes.ts` | default | skin | done |
| PAGE-ADMIN-17 | Extension pages | The `page-section` routes need a Java page provider, and Hemlock does not load Java extensions (CONF-09). | `js/apps/admin-ui/src/page/routes.tsx` | experimental | skin | n/a |
| PAGE-ADMIN-18 | Console addresses | Admin and account bookmarks, role checks, sign-in return and browser history. `scripts/admin-routes-browser.sh` walks both native route tables. `scripts/admin-signals-browser.sh` covers SSF receiver, stream, subjects, event search and emission. Excludes `page-section` and custom storage (Java extensions), Quick Theme and custom themes (Hemlock appearance), OID4VC, `default-trust`, `oid4vp` and version 1 permissions (off by default). The console tests cover a disabled `oid4vp` bookmark. | `js/apps/admin-ui/src/routes.tsx`, `js/apps/account-ui/src/routes.tsx` | default | skin | done |

## Count

Run these commands in the root of the Keycloak source tree, with `T=themes/src/main/resources/theme`.

| What | Command | Keycloak | Rows |
|---|---|---|---|
| Login templates | `ls $T/base/login/*.ftl $T/keycloak.v2/login/*.ftl \| xargs -n1 basename \| sort -u \| wc -l` | 53 | 53 (PAGE-LOGIN) |
| Email templates | `ls $T/base/email/html \| wc -l` | 19 | 19 (PAGE-MAIL) |
| Page scripts | `ls $T/*/login/resources/js/*.js \| wc -l` | 13 | 13 (PAGE-JS) |
| Admin console areas | `find js/apps/admin-ui/src -name 'routes.ts*' \| wc -l` | 18 | 18 (PAGE-ADMIN) |
| Locales | `ls themes/src/main/resources-community/theme/base/login/messages \| wc -l` | 40, and English in `base` | 1 row in PAGE-THEME |
