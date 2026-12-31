# Defaults

What a new realm and the master realm contain. Clients, tests and exports depend on these exact values. Realms made by the API, the console or an import get the same defaults for each field that the request leaves out. An import adds the default clients, scopes and flows only if the file does not have them.

## Realm fields

| ID | Field | New realm | Master realm, if different | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| DEF-REALM-01 | `accessTokenLifespan` | 300 | 60 | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java`, `services/src/main/java/org/keycloak/services/managers/ApplianceBootstrap.java` | default | stem | done |
| DEF-REALM-02 | `accessTokenLifespanForImplicitFlow` | 900 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-03 | `ssoSessionIdleTimeout` | 1800 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-04 | `ssoSessionMaxLifespan` | 36000 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-05 | `ssoSessionIdleTimeoutRememberMe`, `ssoSessionMaxLifespanRememberMe` | 0, which means the normal value |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-06 | `offlineSessionIdleTimeout` | 2592000 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-07 | `offlineSessionMaxLifespanEnabled`, `offlineSessionMaxLifespan` | `false`, 5184000 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-08 | `clientSessionIdleTimeout`, `clientSessionMaxLifespan`, `clientOfflineSessionIdleTimeout`, `clientOfflineSessionMaxLifespan` | 0, which means the realm value |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-09 | `accessCodeLifespan`, `accessCodeLifespanUserAction`, `accessCodeLifespanLogin` | 60, 300, 1800 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-10 | `actionTokenGeneratedByAdminLifespan`, `actionTokenGeneratedByUserLifespan` | 43200, 300 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-11 | `oauth2DeviceCodeLifespan`, `oauth2DevicePollingInterval` | 600, 5 | not set, which means the same | `server-spi/src/main/java/org/keycloak/models/OAuth2DeviceConfig.java` | default | stem | done |
| DEF-REALM-12 | `parRequestUriLifespan` | 60 |  | `server-spi/src/main/java/org/keycloak/models/ParConfig.java` | default | stem | done |
| DEF-REALM-13 | `cibaBackchannelTokenDeliveryMode`, `cibaExpiresIn`, `cibaInterval`, `cibaAuthRequestedUserHint` | `poll`, 120, 5, `login_hint` |  | `server-spi/src/main/java/org/keycloak/models/CibaConfig.java` | default | stem | done |
| DEF-REALM-14 | `defaultSignatureAlgorithm` | `RS256` |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-15 | `revokeRefreshToken`, `refreshTokenMaxReuse` | `false`, 0 |  | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | stem | done |
| DEF-REALM-16 | `sslRequired` | `external` |  | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-REALM-17 | `loginWithEmailAllowed` | `true` |  | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-REALM-18 | `registrationAllowed`, `registrationEmailAsUsername`, `rememberMe`, `verifyEmail`, `duplicateEmailsAllowed`, `resetPasswordAllowed`, `editUsernameAllowed` | `false` |  | `model/jpa/src/main/java/org/keycloak/models/jpa/entities/RealmEntity.java` | default | stem | done |
| DEF-REALM-19 | `bruteForceProtected`, `permanentLockout`, `maxTemporaryLockouts` | `false`, `false`, 0 |  | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-REALM-20 | `bruteForceStrategy`, `failureFactor`, `waitIncrementSeconds`, `maxFailureWaitSeconds` | `MULTIPLE`, 30, 60, 900 |  | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-REALM-21 | `quickLoginCheckMilliSeconds`, `minimumQuickLoginWaitSeconds`, `maxDeltaTimeSeconds`, `maxSecondaryAuthFailures` | 1000, 60, 43200, 0 |  | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-REALM-22 | `otpPolicyType`, `otpPolicyAlgorithm`, `otpPolicyInitialCounter`, `otpPolicyDigits`, `otpPolicyLookAheadWindow`, `otpPolicyPeriod`, `otpPolicyCodeReusable` | `totp`, `HmacSHA1`, 0, 6, 1, 30, `false` |  | `server-spi/src/main/java/org/keycloak/models/OTPPolicy.java` | default | stem | done |
| DEF-REALM-23 | `webAuthnPolicy*` and `webAuthnPolicyPasswordless*` | Entity name `keycloak`, algorithms `ES256` and `RS256`, timeout 0, all choices `not specified`; for the passwordless policy, resident key and user verification are `required` |  | `server-spi/src/main/java/org/keycloak/models/WebAuthnPolicy.java`, `server-spi-private/src/main/java/org/keycloak/models/WebAuthnPolicyPasswordlessDefaults.java`, `server-spi-private/src/main/java/org/keycloak/models/Constants.java` | default | stem | done |
| DEF-REALM-24 | `eventsListeners` | `jboss-logging` |  | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-REALM-25 | `eventsEnabled`, `adminEventsEnabled`, `adminEventsDetailsEnabled` | `false` |  | `model/jpa/src/main/java/org/keycloak/models/jpa/entities/RealmEntity.java` | default | stem | done |
| DEF-REALM-26 | `displayName`, `displayNameHtml` | empty | `Keycloak`, `<div class="kc-logo-text"><span>Keycloak</span></div>` | `services/src/main/java/org/keycloak/services/managers/ApplianceBootstrap.java` | default | stem | done |
| DEF-REALM-27 | `internationalizationEnabled`, `organizationsEnabled`, `adminPermissionsEnabled`, `scimApiEnabled`, `verifiableCredentialsEnabled` | `false` |  | `model/jpa/src/main/java/org/keycloak/models/jpa/entities/RealmEntity.java` | default | stem | done |
| DEF-REALM-28 | `passwordPolicy` | empty; `argon2` hashes |  | `model/jpa/src/main/java/org/keycloak/models/jpa/entities/RealmEntity.java` | default | stem | done |
| DEF-REALM-29 | User profile | see the user profile table | `email`, `firstName` and `lastName` are not required | `services/src/main/java/org/keycloak/services/managers/ApplianceBootstrap.java` | default | stem | done |

## Roles

| ID | Role | Where | Content | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| DEF-ROLE-01 | `default-roles-{realm}` | Realm role; every new user gets it | Composite of `offline_access`, `uma_authorization`, `account:view-profile`, `account:manage-account` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-ROLE-02 | `offline_access` | Realm role | Allows offline tokens | `server-spi-private/src/main/java/org/keycloak/models/utils/KeycloakModelUtils.java` | default | stem | done |
| DEF-ROLE-03 | `uma_authorization` | Realm role | Allows UMA | `server-spi-private/src/main/java/org/keycloak/models/utils/KeycloakModelUtils.java` | default | stem | done |
| DEF-ROLE-04 | `credential-offer-create` | Realm role, with feature `oid4vc-vci-rest-credential-offer` | Allows credential offers for others | `server-spi-private/src/main/java/org/keycloak/constants/OID4VCIConstants.java` | experimental | stem | done |
| DEF-ROLE-05 | `admin` | Realm role of the master realm | Composite of `create-realm` and all roles of every `{realm}-realm` client | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-ROLE-06 | `create-realm` | Realm role of the master realm | Allows new realms; the creator gets the roles of the new realm's management client | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-ROLE-07 | 20 admin roles | Client `realm-management` in each realm except master, and client `{realm}-realm` in master for each realm | `create-client`, `view-realm`, `view-users`, `view-clients`, `view-events`, `view-identity-providers`, `view-authorization`, `view-organizations`, `manage-realm`, `manage-users`, `manage-clients`, `manage-events`, `manage-identity-providers`, `manage-authorization`, `manage-organizations`, `query-users`, `query-clients`, `query-realms`, `query-groups`, `query-organizations` | `server-spi-private/src/main/java/org/keycloak/models/AdminRoles.java` | default | stem | done |
| DEF-ROLE-08 | `impersonation` | The same two clients | Allows impersonation | `server-spi-private/src/main/java/org/keycloak/models/ImpersonationConstants.java` | default | stem | done |
| DEF-ROLE-09 | `realm-admin` | Client `realm-management` | Composite of all roles of the client | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-ROLE-10 | Composite admin roles | The same two clients | `view-clients` has `query-clients`; `view-users` has `query-users` and `query-groups`; `view-organizations` has `query-organizations` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-ROLE-11 | Account roles | Client `account` | `view-profile`, `manage-account` (with `manage-account-links`), `view-applications`, `view-consent`, `manage-consent` (with `view-consent`), `view-groups`, `delete-account` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-ROLE-12 | Account roles for credentials | Client `account`, with feature `oid4vc-vci` | `view-verifiable-credentials`, `manage-verifiable-credentials` (with the first) | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | preview | stem | done |
| DEF-ROLE-13 | `read-token` | Client `broker` | Read stored external tokens | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |

Descriptions are message keys such as `${role_view-profile}`.

## Clients

| ID | Client | Settings | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| DEF-CLI-01 | `account` | Public; root `${authBaseUrl}`; base `/realms/{realm}/account/`; redirect `/realms/{realm}/account/*`; full scope off; `post.logout.redirect.uris`=`+` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-02 | `account-console` | Public; same URLs; PKCE `S256`; direct grant off; full scope off; scope mappings `account:manage-account` and `account:view-groups`; mapper `audience resolve` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-03 | `admin-cli` | Public; standard flow off; direct grant on; full scope on; lightweight access token on | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-04 | `broker` | Bearer only; full scope off; role `read-token` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-05 | `realm-management` | Bearer only; full scope off; not in master | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-06 | `security-admin-console` | Public; root `${authAdminUrl}`; base `/admin/{realm}/console/`; redirect `/admin/{realm}/console/*`; web origins `+`; PKCE `S256`; full scope on; lightweight access token on; mapper `locale` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-07 | `{realm}-realm` | In master, one for each realm; bearer only; name `{realm} Realm` | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | stem | done |
| DEF-CLI-08 | `admin-permissions` | Only after `adminPermissionsEnabled` is on | `server-spi-private/src/main/java/org/keycloak/authorization/fgap/AdminPermissionsSchema.java` | default | lymph | done |

`admin-cli` and `security-admin-console` also have the default scope `kc-admin-api`. Client names are message keys such as `${client_account}`.

A client without explicit values gets: enabled, protocol `openid-connect`, public, standard flow on, direct grant on, implicit flow off, front-channel logout off, `backchannel.logout.session.required`=`true`, `backchannel.logout.revoke.offline.tokens`=`false`. A redirect URI and web origin come from `rootUrl` if none are given.

## Client scopes

"Token" says if the scope name is in the `scope` claim. "Consent" says if the consent page shows it.

| ID | Scope | Assigned | Token | Consent | Mappers | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| DEF-SCOPE-01 | `profile` | default | yes | yes | `full name`, `family name`, `given name`, `middle name`, `nickname`, `username`, `profile`, `picture`, `website`, `gender`, `birthdate`, `zoneinfo`, `locale`, `updated at` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-02 | `email` | default | yes | yes | `email`, `email verified` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-03 | `address` | optional | yes | yes | `address` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-04 | `phone` | optional | yes | yes | `phone number`, `phone number verified` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-05 | `offline_access` | optional | yes | yes | none; scope mapping to role `offline_access` | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultClientScopes.java` | default | stem | done |
| DEF-SCOPE-06 | `roles` | default | no | yes | `realm roles`, `client roles`, `audience resolve` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-07 | `web-origins` | default | no | no | `allowed web origins` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-08 | `microprofile-jwt` | optional | yes | no | `upn`, `groups` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-09 | `acr` | default | no | no | `acr loa level` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-10 | `basic` | default | no | no | `auth_time`, `sub` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-11 | `service_account` | given to clients with a service account | no | no | `Client ID` (`client_id`), `Client Host` (`clientHost`), `Client IP Address` (`clientAddress`) | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-12 | `kc-admin-api` | given to the two admin clients | yes | no | `admin-api-audience` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-13 | `organization` | optional | yes | yes | `organization` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-14 | `delegation:user` | optional, with feature `token-exchange-delegation` | yes | yes | `may_act.sub` from the named user | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | preview | stem | done |
| DEF-SCOPE-15 | `delegation:client` | optional, with feature `token-exchange-delegation` | yes | yes | `may_act.sub`, `may_act.client_id`, audience | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | preview | stem | done |
| DEF-SCOPE-16 | `role_list` | default (SAML) |  | yes | `role list` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-17 | `saml_organization` | default (SAML) |  | no | `organization` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-18 | `AuthnContextClassRef` | default (SAML), with feature `step-up-authentication-saml` |  | no | `AuthnContextClassRef` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocolFactory.java` | default | stem | done |
| DEF-SCOPE-19 | `oid4vc_natural_person_jwt`, `oid4vc_natural_person_sd`, `oid4vc_natural_person_mdoc` | not assigned; `mdoc` only with feature `oid4vc-mdoc` |  | yes | `subject-id`, `email`, `first-name`, `last-name` | `services/src/main/java/org/keycloak/protocol/oid4vc/OID4VCLoginProtocolFactory.java` | preview | stem | done |
| DEF-SCOPE-20 | `ssf.read`, `ssf.manage` | optional for new clients, but not for the built-in ones; with feature `ssf`. They have no protocol. Comparison: `shared signals` | yes | no | none | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/SsfScopes.java` | experimental | stem | done |

## Mappers of the default scopes

"A", "I", "U" and "N" mean access token, ID token, UserInfo and introspection.

| ID | Mapper | Claim | Source | In | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|
| DEF-MAP-01 | `username` | `preferred_username` | user attribute `username` | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-02 | `full name` | `name` | first and last name | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-03 | `given name`, `family name` | `given_name`, `family_name` | `firstName`, `lastName` | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-04 | `middle name`, `nickname`, `profile`, `picture`, `website`, `gender`, `birthdate`, `zoneinfo`, `locale` | `middle_name` and the same names | attributes `middleName` and the same names | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-05 | `updated at` | `updated_at`, as `long` | attribute `updatedAt` | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-06 | `email`, `email verified` | `email`, `email_verified` (boolean) | `email`, property `emailVerified` | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-07 | `phone number`, `phone number verified` | `phone_number`, `phone_number_verified` (boolean) | attributes `phoneNumber`, `phoneNumberVerified` | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-08 | `address` | `address` | attributes `street`, `locality`, `region`, `postal_code`, `country`, `formatted` | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AddressMapper.java` | default | stem | done |
| DEF-MAP-09 | `realm roles` | `realm_access.roles` | realm roles | A, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-10 | `client roles` | `resource_access.${client_id}.roles` | client roles | A, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-11 | `audience resolve` | `aud` | clients of the roles in the token | A, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-12 | `allowed web origins` | `allowed-origins` | web origins of the client | A, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-13 | `upn` | `upn` | user name | A, I, U, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-14 | `groups` | `groups` | realm roles | A, I, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-15 | `acr loa level` | `acr` | reached level | A, I, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-16 | `auth_time` | `auth_time`, as `long` | session note `AUTH_TIME` | A, I, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-17 | `sub` | `sub` | user id | A, N | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | stem | done |
| DEF-MAP-18 | `docker-v2-allow-all-mapper` | none | allows what the client asks for; on each built-in client that has a protocol, with feature `docker` | none | `services/src/main/java/org/keycloak/protocol/docker/mapper/AllowAllDockerProtocolMapper.java` | disabled | stem | done |

## Flows and required actions

The flows are in [authentication.md](authentication.md), rows AUTH-FLOW. A new realm has all eight top-level flows, and each binding points to the flow of the same purpose.

| ID | Required action | Name | Enabled | Default action | Priority | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| DEF-REQ-01 | `TERMS_AND_CONDITIONS` | Terms and Conditions | no | no | 20 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-02 | `UPDATE_PROFILE` | Update Profile | yes | no | 40 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-03 | `VERIFY_EMAIL` | Verify Email | yes | no | 50 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-04 | `CONFIGURE_TOTP` | Configure OTP | yes | no | 54 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-05 | `UPDATE_PASSWORD` | Update Password | yes | no | 57 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-06 | `delete_account` | Delete Account | no | no | 60 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-07 | `UPDATE_EMAIL` | Update Email | no | no | 70 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-08 | `webauthn-register` | Webauthn Register | yes | no | 80 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-09 | `webauthn-register-passwordless` | Webauthn Register Passwordless | yes | no | 90 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-10 | `VERIFY_PROFILE` | Verify Profile | yes | no | 100 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-11 | `delete_credential` | Delete Credential | yes | no | 110 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-12 | `idp_link` | Linking Identity Provider | yes | no | 120 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-13 | `CONFIGURE_RECOVERY_AUTHN_CODES` | Recovery Authentication Codes | yes | no | 130 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |
| DEF-REQ-14 | `verifiable_credential_offer` | Verifiable Credential Offer, with feature `oid4vc-vci` | yes | no | 130 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | preview | stem | done |
| DEF-REQ-15 | `update_user_locale` | Update User Locale | yes | no | 1000 | `server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | default | stem | done |

## Key providers

The first four exist in a new realm, each with priority 100. The others are types that an administrator can add.

| ID | Provider id | In a new realm | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| DEF-KEY-01 | `rsa-generated` | yes, use `SIG`, `RS256`, 2048 bits | Generates an RSA signing key and certificate | `services/src/main/java/org/keycloak/keys/GeneratedRsaKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-02 | `rsa-enc-generated` | yes, use `ENC`, `RSA-OAEP` | Generates an RSA encryption key | `services/src/main/java/org/keycloak/keys/GeneratedRsaEncKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-03 | `hmac-generated` | yes, named `hmac-generated-hs512`, `HS512`, 128 bytes | Key for refresh and action tokens | `services/src/main/java/org/keycloak/keys/GeneratedHmacKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-04 | `aes-generated` | yes, 32 bytes | Key for internal encrypted values | `services/src/main/java/org/keycloak/keys/GeneratedAesKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-05 | `ecdsa-generated` | no | P-256, P-384 or P-521 signing key | `services/src/main/java/org/keycloak/keys/GeneratedEcdsaKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-06 | `ecdh-generated` | no | Key agreement key | `services/src/main/java/org/keycloak/keys/GeneratedEcdhKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-07 | `eddsa-generated` | no | Ed25519 or Ed448 key | `services/src/main/java/org/keycloak/keys/GeneratedEddsaKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-08 | `rsa` | no | Uploaded signing key in PEM | `services/src/main/java/org/keycloak/keys/ImportedRsaKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-09 | `rsa-enc` | no | Uploaded encryption key in PEM | `services/src/main/java/org/keycloak/keys/ImportedRsaEncKeyProviderFactory.java` | default | stem | done |
| DEF-KEY-10 | `java-keystore` | no | Key from a key store file on the server; n/a: see "Keys in a Java key store file" in [decisions.md](decisions.md) | `services/src/main/java/org/keycloak/keys/JavaKeystoreKeyProviderFactory.java` | default | clot | n/a |

Hemlock also has `mldsa-generated` for ML-DSA keys. Keycloak 26.8.4 does not: see [decisions.md](decisions.md).

## Client registration policies

| ID | Name | For | Settings | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| DEF-REGPOL-01 | `Trusted Hosts` | anonymous | both checks on, no hosts, so nobody can register | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-02 | `Consent Required` | anonymous |  | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-03 | `Full Scope Disabled` | anonymous and authenticated |  | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-04 | `Max Clients Limit` | anonymous | 200 | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-05 | `Default Roles Disabled` | anonymous and authenticated |  | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-06 | `Allowed Protocol Mapper Types` | anonymous and authenticated | `saml-user-attribute-mapper`, `oidc-usermodel-attribute-mapper`, `saml-user-property-mapper`, `oidc-usermodel-property-mapper`, `oidc-full-name-mapper`, `oidc-address-mapper`, `oidc-sha256-pairwise-sub-mapper`, `saml-role-list-mapper` | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-07 | `Allowed Client Scopes` | anonymous and authenticated | realm default scopes are allowed | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |
| DEF-REGPOL-08 | `Allowed Registration Web Origins` | anonymous and authenticated | empty | `services/src/main/java/org/keycloak/services/clientregistration/policy/DefaultClientRegistrationPolicies.java` | default | vein | done |

## User profile

`admin` and `user` can view and edit all four attributes. The group `user-metadata` exists and is empty.

| ID | Attribute | Required for | Validators | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| DEF-PROF-01 | `username` | built in | `length` 3 to 255, `username-prohibited-characters`, `up-username-not-idn-homograph` | `services/src/main/resources/org/keycloak/userprofile/config/keycloak-default-user-profile.json` | default | phenotype | done |
| DEF-PROF-02 | `email` | `user` | `email`, `length` up to 255 | `services/src/main/resources/org/keycloak/userprofile/config/keycloak-default-user-profile.json` | default | phenotype | done |
| DEF-PROF-03 | `firstName` | `user` | `length` up to 255, `person-name-prohibited-characters` | `services/src/main/resources/org/keycloak/userprofile/config/keycloak-default-user-profile.json` | default | phenotype | done |
| DEF-PROF-04 | `lastName` | `user` | `length` up to 255, `person-name-prohibited-characters` | `services/src/main/resources/org/keycloak/userprofile/config/keycloak-default-user-profile.json` | default | phenotype | done |

## Cookies

All cookies have the path `/realms/{realm}/`, except `WELCOME_STATE_CHECKER`. `Secure` is set if the request is HTTPS or from localhost. In an insecure context, `SameSite=None` becomes `SameSite=Lax`.

| ID | Cookie | SameSite | HttpOnly | Max age | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| DEF-COOKIE-01 | `AUTH_SESSION_ID` | None | yes | session | Signed id of the running login | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | antigen | done |
| DEF-COOKIE-02 | `KC_AUTH_SESSION_HASH` | None | no | 60 | Lets the login page notice another tab | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | antigen | done |
| DEF-COOKIE-03 | `KC_RESTART` | None | yes | session | Encrypted request, to restart an expired login | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java`, `services/src/main/java/org/keycloak/protocol/RestartLoginCookie.java` | default | antigen | done |
| DEF-COOKIE-04 | `KEYCLOAK_IDENTITY` | None | yes | session, or the session limit with "remember me" | Signed SSO token, type `Serialized-ID` | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | antigen | done |
| DEF-COOKIE-05 | `KEYCLOAK_SESSION` | None | no | as the identity cookie | Session hash for the status iframe | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | antigen | done |
| DEF-COOKIE-06 | `KEYCLOAK_REMEMBER_ME` | None | yes | 31536000 | User name for the login page | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | antigen | done |
| DEF-COOKIE-07 | `KEYCLOAK_LOCALE` | None | yes | session | Language choice | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | skin | done |
| DEF-COOKIE-08 | `KC_STATE_CHECKER` | Strict | yes | set by the caller | Protects pages without an authentication session | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | antigen | done |
| DEF-COOKIE-09 | `WELCOME_STATE_CHECKER` | Strict | yes | 300 | CSRF token of the welcome page | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | default | skin | done |
| DEF-COOKIE-10 | `AUTH_SESSION_ID_LEGACY`, `KEYCLOAK_IDENTITY_LEGACY`, `KEYCLOAK_SESSION_LEGACY` |  |  |  | Only deleted, never set | `server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | deprecated | antigen | missing |

## Security headers

`browserSecurityHeaders` in the realm holds these values, and an administrator can change them.

| ID | Header | Realm key | Default | On | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|
| DEF-HDR-01 | `Strict-Transport-Security` | `strictTransportSecurity` | `max-age=31536000; includeSubDomains` | all responses | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |
| DEF-HDR-02 | `X-Frame-Options` | `xFrameOptions` | `SAMEORIGIN` | HTML and REST | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |
| DEF-HDR-03 | `Content-Security-Policy` | `contentSecurityPolicy` | `frame-src 'self'; frame-ancestors 'self'; object-src 'none';` | HTML | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |
| DEF-HDR-04 | `Content-Security-Policy-Report-Only` | `contentSecurityPolicyReportOnly` | empty, so not sent | HTML | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |
| DEF-HDR-05 | `X-Content-Type-Options` | `xContentTypeOptions` | `nosniff` | all responses | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |
| DEF-HDR-06 | `X-Robots-Tag` | `xRobotsTag` | `none` | all responses | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |
| DEF-HDR-07 | `Referrer-Policy` | `referrerPolicy` | `no-referrer` | all responses | `server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | default | heart | done |

## Master realm bootstrap

| ID | Item | Value | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| DEF-BOOT-01 | Realm | Name `master`, created at the first start | `services/src/main/java/org/keycloak/services/managers/ApplianceBootstrap.java` | default | stem | done |
| DEF-BOOT-02 | Temporary admin user | `temp-admin` unless configured, attribute `is_temporary_admin`=`true`, realm role `admin` | `services/src/main/java/org/keycloak/services/managers/ApplianceBootstrap.java` | default | stem | done |
| DEF-BOOT-03 | Temporary admin service | Client `temp-admin` unless configured, service account with role `admin`, lightweight access token, scope `kc-admin-api` | `services/src/main/java/org/keycloak/services/managers/ApplianceBootstrap.java` | default | stem | done |

## Count

Run these commands in the root of the Keycloak source tree. `sf` finds the service files that are not for tests:

```sh
sf() { find . -path "*META-INF/services/$1" -not -path '*/test*' -not -path '*/target/*' | xargs grep -hvE '^ *(#|$)' | sort -u | wc -l; }
```

| What | Command | Keycloak | Rows |
|---|---|---|---|
| Required actions | `grep -cE '^ {8}[A-Z_]+\(' server-spi-private/src/main/java/org/keycloak/models/utils/DefaultRequiredActions.java` | 15 | 15 (DEF-REQ) |
| Key provider types | `sf org.keycloak.keys.KeyProviderFactory` | 10 | 10 (DEF-KEY) |
| Cookies | `grep -c 'public static final CookieType' server-spi-private/src/main/java/org/keycloak/cookie/CookieType.java` | 10: 9 cookies and 1 list of 3 old names | 10 (DEF-COOKIE) |
| Security headers | `grep -cE '^ +[A-Z_]+\("' server-spi-private/src/main/java/org/keycloak/models/BrowserSecurityHeaders.java` | 7 | 7 (DEF-HDR) |
| OIDC scopes | `grep -c 'addClientScope(' services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | see note | 15 openid-connect rows of DEF-SCOPE |

Note: that command counts the 14 scopes that this class creates. `offline_access` comes from `DefaultClientScopes`. The SAML, OID4VC and SSF code creates the other 5 rows.
