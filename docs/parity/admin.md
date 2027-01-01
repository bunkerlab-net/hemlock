# Administration

Realm data and the rules around it. The REST endpoints are in [http-endpoints.md](http-endpoints.md). Default values are in [defaults.md](defaults.md).

## Realm settings

Every field of `RealmRepresentation` is in one of these rows. The same JSON is the realm export format.

| ID | Fields | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-REALM-01 | `id`, `realm`, `displayName`, `displayNameHtml`, `enabled`, `notBefore`, `keycloakVersion`, `attributes` | Identity and free attributes | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-02 | `accessTokenLifespan`, `accessTokenLifespanForImplicitFlow`, `ssoSessionIdleTimeout`, `ssoSessionMaxLifespan`, `ssoSessionIdleTimeoutRememberMe`, `ssoSessionMaxLifespanRememberMe` | Token and session limits | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-03 | `offlineSessionIdleTimeout`, `offlineSessionMaxLifespanEnabled`, `offlineSessionMaxLifespan`, `clientSessionIdleTimeout`, `clientSessionMaxLifespan`, `clientOfflineSessionIdleTimeout`, `clientOfflineSessionMaxLifespan` | Offline and client session limits | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-04 | `accessCodeLifespan`, `accessCodeLifespanUserAction`, `accessCodeLifespanLogin`, `actionTokenGeneratedByAdminLifespan`, `actionTokenGeneratedByUserLifespan` | Code, login and action token limits | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-05 | `oauth2DeviceCodeLifespan`, `oauth2DevicePollingInterval` | Device flow | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | vein | done |
| ADM-REALM-06 | `revokeRefreshToken`, `refreshTokenMaxReuse`, `defaultSignatureAlgorithm` | Refresh token rotation and signature default | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | vein | done |
| ADM-REALM-07 | `sslRequired` | `none`, `external` or `all` | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | heart | done |
| ADM-REALM-08 | `registrationAllowed`, `registrationEmailAsUsername`, `rememberMe`, `verifyEmail`, `loginWithEmailAllowed`, `duplicateEmailsAllowed`, `resetPasswordAllowed`, `editUsernameAllowed` | Login page switches | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | antigen | done |
| ADM-REALM-09 | `bruteForceProtected`, `permanentLockout`, `maxTemporaryLockouts`, `bruteForceStrategy`, `maxFailureWaitSeconds`, `minimumQuickLoginWaitSeconds`, `waitIncrementSeconds`, `quickLoginCheckMilliSeconds`, `maxDeltaTimeSeconds`, `failureFactor`, `maxSecondaryAuthFailures` | Brute force protection | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | antigen | done |
| ADM-REALM-10 | `passwordPolicy`, `otpPolicyType`, `otpPolicyAlgorithm`, `otpPolicyInitialCounter`, `otpPolicyDigits`, `otpPolicyLookAheadWindow`, `otpPolicyPeriod`, `otpPolicyCodeReusable`, `otpSupportedApplications` | Password and OTP policy | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | antigen | done |
| ADM-REALM-11 | `webAuthnPolicyRpEntityName`, `webAuthnPolicySignatureAlgorithms`, `webAuthnPolicyRpId`, `webAuthnPolicyAttestationConveyancePreference`, `webAuthnPolicyAuthenticatorAttachment`, `webAuthnPolicyRequireResidentKey`, `webAuthnPolicyResidentKey`, `webAuthnPolicyUserVerificationRequirement`, `webAuthnPolicyCreateTimeout`, `webAuthnPolicyAvoidSameAuthenticatorRegister`, `webAuthnPolicyAcceptableAaguids`, `webAuthnPolicyExtraOrigins` | WebAuthn policy | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | antigen | done |
| ADM-REALM-12 | `webAuthnPolicyPasswordless*` with the same twelve suffixes, `webAuthnPolicyPasswordlessPasskeysEnabled`, `webAuthnPolicyPasswordlessMediation` | Passkey policy | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | antigen | done |
| ADM-REALM-13 | `browserFlow`, `registrationFlow`, `directGrantFlow`, `resetCredentialsFlow`, `clientAuthenticationFlow`, `dockerAuthenticationFlow`, `firstBrokerLoginFlow`, `authenticationFlows`, `authenticatorConfig`, `requiredActions` | Flows and bindings | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | antigen | done |
| ADM-REALM-14 | `browserSecurityHeaders` | Security headers | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | heart | done |
| ADM-REALM-15 | `smtpServer` | Mail server: `host`, `port`, `from`, `fromDisplayName`, `replyTo`, `replyToDisplayName`, `envelopeFrom`, `ssl`, `starttls`, `auth`, `authType` (`basic`, `token`), `user`, `password`, token URL and client for OAuth 2.0, `timeout`, `connectionTimeout`, `writeTimeout`, `allowutf8`, `debug` | `services/src/main/java/org/keycloak/email/DefaultEmailSenderProvider.java` | default | syringe | done |
| ADM-REALM-16 | `loginTheme`, `accountTheme`, `adminTheme`, `emailTheme` | Themes | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | skin | done |
| ADM-REALM-17 | `internationalizationEnabled`, `supportedLocales`, `defaultLocale`, `localizationTexts` | Languages and text changes | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | skin | done |
| ADM-REALM-18 | `eventsEnabled`, `eventsExpiration`, `eventsListeners`, `enabledEventTypes`, `adminEventsEnabled`, `adminEventsDetailsEnabled` | Events | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-19 | `roles`, `defaultRole`, `groups`, `defaultGroups`, `users`, `federatedUsers`, `organizations` | Users and what they belong to | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-20 | `clients`, `clientScopes`, `defaultDefaultClientScopes`, `defaultOptionalClientScopes`, `protocolMappers`, `scopeMappings`, `clientScopeMappings` | Clients | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-21 | `clientProfiles`, `clientPolicies` | Client policies | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | vein | done |
| ADM-REALM-22 | `identityProviders`, `identityProviderMappers`, `userFederationProviders`, `userFederationMappers`, `components` | Brokers, federation, key providers | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | graft | done |
| ADM-REALM-23 | `organizationsEnabled`, `verifiableCredentialsEnabled`, `scimApiEnabled`, `adminPermissionsEnabled`, `adminPermissionsClient`, `userManagedAccessAllowed` | Switches for optional parts | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | default | plasma | done |
| ADM-REALM-24 | `userCacheEnabled`, `realmCacheEnabled` | Cache switches of old exports. A file or an update that has one of them is refused, like one with any unknown field | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java` | deprecated | plasma | done |
| ADM-REALM-25 | `privateKey`, `publicKey`, `certificate`, `codeSecret`, `passwordCredentialGrantAllowed`, `requiredCredentials`, `defaultRoles`, `social`, `updateProfileOnInitialSocialLogin`, `socialProviders`, `applicationScopeMappings`, `applications`, `oauthClients`, `clientTemplates` | Fields of old exports. The import converts all but `publicKey`, `codeSecret`, `passwordCredentialGrantAllowed` and `updateProfileOnInitialSocialLogin`, which it ignores. An update of a realm reads `requiredCredentials`, checks the key and the certificate, and ignores the rest. A partial import ignores all of them | `core/src/main/java/org/keycloak/representations/idm/RealmRepresentation.java`, `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | deprecated | serum | done |
| ADM-REALM-26 | Attributes with a meaning | `frontendUrl`, `darkMode`, `acr.loa.map`, `acr.uri.map`, `shortVerificationUri`, `parRequestUriLifespan`, `cibaBackchannelTokenDeliveryMode`, `cibaExpiresIn`, `cibaInterval`, `cibaAuthRequestedUserHint`, `allowedProtocolMapperTypesForClientAdministrators`, `client-policies.profiles`, `client-policies.policies` | `server-spi-private/src/main/java/org/keycloak/models/Constants.java` | default | plasma | done |

## Clients, users, groups and roles

| ID | Object | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-MODEL-01 | Client | Every field of `ClientRepresentation`: URLs, switches for flows, secret, attributes, flow overrides, scopes, mappers, authorization settings | `core/src/main/java/org/keycloak/representations/idm/ClientRepresentation.java` | default | plasma | done |
| ADM-MODEL-02 | Client secret rotation | Old secret stays valid for a time; driven by the `secret-rotation` executor | `services/src/main/java/org/keycloak/protocol/oidc/OIDCClientSecretConfigWrapper.java` | default | vein | done |
| ADM-MODEL-03 | Service account | User `service-account-{clientId}` for a client | `services/src/main/java/org/keycloak/services/managers/ClientManager.java` | default | plasma | done |
| ADM-MODEL-04 | Client types | Named client templates with fixed values; built in: `sla`, `oidc`, `service-account`, `saml`. Realm types live in the `client-types` realm attribute. | `services/src/main/java/org/keycloak/services/clienttype/DefaultClientTypeManagerFactory.java`, `services/src/main/java/org/keycloak/services/clienttype/impl/DefaultClientTypeProviderFactory.java` | experimental | serum | done |
| ADM-MODEL-05 | Client validation | Checks redirect URIs, URLs, algorithms and pairwise settings on each change | `services/src/main/java/org/keycloak/validation/DefaultClientValidationProviderFactory.java` | default | vein | done |
| ADM-MODEL-06 | User | Every field of `UserRepresentation` and its attributes | `core/src/main/java/org/keycloak/representations/idm/UserRepresentation.java` | default | plasma | done |
| ADM-MODEL-07 | User profile | JSON configuration of attributes: display name, validators, permissions, `required`, `selector`, groups, `multivalued`, `defaultValue`, annotations for the form; unmanaged attribute policy | `services/src/main/java/org/keycloak/userprofile/DeclarativeUserProfileProviderFactory.java` | default | phenotype | done |
| ADM-MODEL-08 | User search | `search` with `*`, exact match, `q=key:value`, dates, identity provider links, paging | `services/src/main/java/org/keycloak/services/resources/admin/UsersResource.java` | default | phenotype | done |
| ADM-MODEL-09 | Group | Tree with attributes, roles, description; path lookup with escaped slashes | `core/src/main/java/org/keycloak/representations/idm/GroupRepresentation.java` | default | plasma | done |
| ADM-MODEL-10 | Role | Realm and client roles, composites, attributes | `core/src/main/java/org/keycloak/representations/idm/RoleRepresentation.java` | default | plasma | done |
| ADM-MODEL-11 | Consent | Granted client scopes for each user and client | `core/src/main/java/org/keycloak/representations/idm/UserConsentRepresentation.java` | default | marrow | done |
| ADM-MODEL-12 | Localization | Text changes for each realm, theme type and locale | `services/src/main/java/org/keycloak/services/resources/admin/RealmLocalizationResource.java` | default | skin | done |
| ADM-MODEL-13 | Impersonation | Start a session as another user; notes `IMPERSONATOR_ID` and `IMPERSONATOR_USERNAME` | `services/src/main/java/org/keycloak/services/resources/admin/UserResource.java` | default | serum | done |

## User profile validators

| ID | Validator id | Checks | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-VAL-01 | `length` | Least and greatest length, with trimming | `server-spi-private/src/main/java/org/keycloak/validate/validators/LengthValidator.java` | default | phenotype | done |
| ADM-VAL-02 | `integer` | Whole number in a range | `server-spi-private/src/main/java/org/keycloak/validate/validators/IntegerValidator.java` | default | phenotype | done |
| ADM-VAL-03 | `double` | Number in a range | `server-spi-private/src/main/java/org/keycloak/validate/validators/DoubleValidator.java` | default | phenotype | done |
| ADM-VAL-04 | `uri` | URI with allowed schemes | `server-spi-private/src/main/java/org/keycloak/validate/validators/UriValidator.java` | default | phenotype | done |
| ADM-VAL-05 | `pattern` | Regular expression | `server-spi-private/src/main/java/org/keycloak/validate/validators/PatternValidator.java` | default | phenotype | done |
| ADM-VAL-06 | `email` | Email address | `server-spi-private/src/main/java/org/keycloak/validate/validators/EmailValidator.java` | default | phenotype | done |
| ADM-VAL-07 | `local-date` | Date in the locale's format | `server-spi-private/src/main/java/org/keycloak/validate/validators/LocalDateValidator.java` | default | phenotype | done |
| ADM-VAL-08 | `iso-date` | ISO 8601 date | `server-spi-private/src/main/java/org/keycloak/validate/validators/IsoDateValidator.java` | default | phenotype | done |
| ADM-VAL-09 | `options` | One of a list | `server-spi-private/src/main/java/org/keycloak/validate/validators/OptionsValidator.java` | default | phenotype | done |
| ADM-VAL-10 | `multivalued` | Number of values | `services/src/main/java/org/keycloak/userprofile/validator/MultiValueValidator.java` | default | phenotype | done |
| ADM-VAL-11 | `person-name-prohibited-characters` | No markup characters in names | `services/src/main/java/org/keycloak/userprofile/validator/PersonNameProhibitedCharactersValidator.java` | default | phenotype | done |
| ADM-VAL-12 | `username-prohibited-characters` | No markup or space characters in user names | `services/src/main/java/org/keycloak/userprofile/validator/UsernameProhibitedCharactersValidator.java` | default | phenotype | done |
| ADM-VAL-13 | `up-username-not-idn-homograph` | No mixed alphabets in user names | `services/src/main/java/org/keycloak/userprofile/validator/UsernameIDNHomographValidator.java` | default | phenotype | done |
| ADM-VAL-14 | `not-empty`, `not-blank` | Internal: a value is present | `server-spi-private/src/main/java/org/keycloak/validate/validators/NotEmptyValidator.java`, `server-spi-private/src/main/java/org/keycloak/validate/validators/NotBlankValidator.java` | default | phenotype | done |
| ADM-VAL-15 | `up-*` for uniqueness | Internal: duplicate user name, duplicate email, email used as user name, registration checks | `services/src/main/java/org/keycloak/userprofile/validator/DuplicateUsernameValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/DuplicateEmailValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/EmailExistsAsUsernameValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/RegistrationUsernameExistsValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/RegistrationEmailAsUsernameEmailValueValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/RegistrationEmailAsUsernameUsernameValueValidator.java` | default | phenotype | done |
| ADM-VAL-16 | `up-*` for change rules | Internal: read-only and immutable attributes, user name changes | `services/src/main/java/org/keycloak/userprofile/validator/ReadOnlyAttributeUnchangedValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/ImmutableAttributeValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/UsernameMutationValidator.java` | default | phenotype | done |
| ADM-VAL-17 | `up-*` for presence | Internal: required attributes and user name | `services/src/main/java/org/keycloak/userprofile/validator/AttributeRequiredByMetadataValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/BlankAttributeValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/UsernameHasValueValidator.java`, `services/src/main/java/org/keycloak/userprofile/validator/BrokeringFederatedUsernameHasValueValidator.java` | default | phenotype | done |
| ADM-VAL-18 | `organization-member-validator` | Email domain of an organization member | `services/src/main/java/org/keycloak/organization/validator/OrganizationMemberValidator.java` | default | phenotype | done |

## Client policies

A profile is a list of executors. A policy applies profiles to clients that meet all its conditions. Global profiles come with the server; realm ones are in the realm attributes.

| ID | Condition | True if | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-COND-01 | `any-client` | Always | `services/src/main/java/org/keycloak/services/clientpolicy/condition/AnyClientConditionFactory.java` | default | vein | done |
| ADM-COND-02 | `client-access-type` | The client is `confidential`, `public` or `bearer-only` | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientAccessTypeConditionFactory.java` | default | vein | done |
| ADM-COND-03 | `client-attributes` | The client has the given attributes | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientAttributesConditionFactory.java` | default | vein | done |
| ADM-COND-04 | `client-id-uri` | The client id is a URL with an allowed scheme and domain | `services/src/main/java/org/keycloak/protocol/oauth2/cimd/clientpolicy/condition/ClientIdUriSchemeConditionFactory.java` | experimental | vein | done |
| ADM-COND-05 | `client-roles` | The client has one of the roles | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientRolesConditionFactory.java` | default | vein | done |
| ADM-COND-06 | `client-scopes` | One of the scopes is requested or assigned | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientScopesConditionFactory.java` | default | vein | done |
| ADM-COND-07 | `client-type` | The client's protocol matches | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientProtocolConditionFactory.java` | default | vein | done |
| ADM-COND-08 | `client-updater-context` | The change came through the admin API, anonymous registration, an initial access token or a registration token | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientUpdaterContextConditionFactory.java` | default | vein | done |
| ADM-COND-09 | `client-updater-source-groups` | The caller is in one of the groups | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientUpdaterSourceGroupsConditionFactory.java` | default | vein | done |
| ADM-COND-10 | `client-updater-source-host` | The caller comes from a trusted host | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientUpdaterSourceHostsConditionFactory.java` | default | vein | done |
| ADM-COND-11 | `client-updater-source-roles` | The caller has one of the roles | `services/src/main/java/org/keycloak/services/clientpolicy/condition/ClientUpdaterSourceRolesConditionFactory.java` | default | vein | done |
| ADM-COND-12 | `acr-condition` | The given `acr` is requested | `services/src/main/java/org/keycloak/services/clientpolicy/condition/AcrConditionFactory.java` | default | vein | done |
| ADM-COND-13 | `grant-type` | The grant type matches | `services/src/main/java/org/keycloak/services/clientpolicy/condition/GrantTypeConditionFactory.java` | default | vein | done |
| ADM-COND-14 | `identity-provider-alias` | The assertion or token comes from the given provider | `services/src/main/java/org/keycloak/services/clientpolicy/condition/IdentityProviderConditionFactory.java` | default | vein | done |

| ID | Executor | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-EXEC-01 | `secure-response-type` | Only secure response types, optionally with a detached signature ID token | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureResponseTypeExecutorFactory.java` | default | vein | done |
| ADM-EXEC-02 | `secure-request-object` | Signed request objects with `exp`, `nbf` and all parameters | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureRequestObjectExecutorFactory.java` | default | vein | done |
| ADM-EXEC-03 | `secure-client-authenticator` | Only listed client authenticators | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureClientAuthenticatorExecutorFactory.java` | default | vein | done |
| ADM-EXEC-04 | `pkce-enforcer` | PKCE with `S256` | `services/src/main/java/org/keycloak/services/clientpolicy/executor/PKCEEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-05 | `secure-session` | `nonce` or `state` is needed | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureSessionEnforceExecutorFactory.java` | default | vein | done |
| ADM-EXEC-06 | `secure-signature-algorithm` | Only `PS*` and `ES*` token signatures | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureSigningAlgorithmExecutorFactory.java` | default | vein | done |
| ADM-EXEC-07 | `secure-signature-algorithm-signed-jwt` | Only `PS*` and `ES*` client assertions | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureSigningAlgorithmForSignedJwtExecutorFactory.java` | default | vein | done |
| ADM-EXEC-08 | `secure-client-uris` | HTTPS only and no wildcards | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureClientUrisExecutorFactory.java` | default | vein | done |
| ADM-EXEC-09 | `secure-client-uris-pattern` | Client URIs must match patterns | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureClientUrisPatternExecutorFactory.java` | default | vein | done |
| ADM-EXEC-10 | `secure-client-node-hostname` | Cluster node names must match patterns | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureClientNodeExecutorFactory.java` | default | vein | done |
| ADM-EXEC-11 | `secure-redirect-uris-enforcer` | Strict redirect URI rules of OAuth 2.1 | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureRedirectUrisEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-12 | `holder-of-key-enforcer` | Certificate-bound tokens | `services/src/main/java/org/keycloak/services/clientpolicy/executor/HolderOfKeyEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-13 | `dpop-bind-enforcer` | DPoP-bound tokens | `services/src/main/java/org/keycloak/services/clientpolicy/executor/DPoPBindEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-14 | `confidential-client` | Only confidential clients; refuses public and bearer-only ones | `services/src/main/java/org/keycloak/services/clientpolicy/executor/ConfidentialClientAcceptExecutorFactory.java` | default | vein | done |
| ADM-EXEC-15 | `consent-required` | Consent is on | `services/src/main/java/org/keycloak/services/clientpolicy/executor/ConsentRequiredExecutorFactory.java` | default | vein | done |
| ADM-EXEC-16 | `full-scope-disabled` | Full scope is off | `services/src/main/java/org/keycloak/services/clientpolicy/executor/FullScopeDisabledExecutorFactory.java` | default | vein | done |
| ADM-EXEC-17 | `secure-ciba-session` | CIBA needs `binding_message` | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/clientpolicy/executor/SecureCibaSessionEnforceExecutorFactory.java` | default | vein | done |
| ADM-EXEC-18 | `secure-ciba-signed-authn-req` | CIBA needs a signed request | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/clientpolicy/executor/SecureCibaSignedAuthenticationRequestExecutorFactory.java` | default | vein | done |
| ADM-EXEC-19 | `secure-ciba-req-sig-algorithm` | Only `PS*` and `ES*` for CIBA requests | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/clientpolicy/executor/SecureCibaAuthenticationRequestSigningAlgorithmExecutorFactory.java` | default | vein | done |
| ADM-EXEC-20 | `oid4vci-policy-executor` | Rules for credential offers | `services/src/main/java/org/keycloak/protocol/oid4vc/clientpolicy/CredentialClientPolicyExecutorFactory.java` | preview | capillary | done |
| ADM-EXEC-21 | `secure-logout` | No front-channel logout and HTTPS logout URLs | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureLogoutExecutorFactory.java` | default | vein | done |
| ADM-EXEC-22 | `reject-ropc-grant` | No password grant | `services/src/main/java/org/keycloak/services/clientpolicy/executor/RejectResourceOwnerPasswordCredentialsGrantExecutorFactory.java` | default | vein | done |
| ADM-EXEC-23 | `reject-implicit-grant` | No implicit or hybrid flow | `services/src/main/java/org/keycloak/services/clientpolicy/executor/RejectImplicitGrantExecutorFactory.java` | default | vein | done |
| ADM-EXEC-24 | `reject-request` | Refuse everything | `services/src/main/java/org/keycloak/services/clientpolicy/executor/RejectRequestExecutorFactory.java` | default | vein | done |
| ADM-EXEC-25 | `secret-rotation` | Client secret lifetime and rotation | `services/src/main/java/org/keycloak/services/clientpolicy/executor/ClientSecretRotationExecutorFactory.java` | default | vein | done |
| ADM-EXEC-26 | `intent-client-bind-checker` | Ask an external service if an open banking intent belongs to the client | `services/src/main/java/org/keycloak/services/clientpolicy/executor/IntentClientBindCheckExecutorFactory.java` | default | vein | done |
| ADM-EXEC-27 | `suppress-refresh-token-rotation` | Keep the same refresh token | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SuppressRefreshTokenRotationExecutorFactory.java` | default | vein | done |
| ADM-EXEC-28 | `registration-access-token-rotation-disabled` | Keep the same registration access token | `services/src/main/java/org/keycloak/services/clientpolicy/executor/RegistrationAccessTokenRotationDisabledExecutorFactory.java` | default | vein | done |
| ADM-EXEC-29 | `secure-par-content` | The request must match what PAR received | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureParContentsExecutorFactory.java` | default | vein | done |
| ADM-EXEC-30 | `use-lightweight-access-token` | Lightweight access tokens | `services/src/main/java/org/keycloak/services/clientpolicy/executor/UseLightweightAccessTokenExecutorFactory.java` | default | vein | done |
| ADM-EXEC-31 | `saml-secure-client-uris` | SAML: HTTPS only | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SamlSecureClientUrisExecutorFactory.java` | default | vein | done |
| ADM-EXEC-32 | `saml-avoid-redirect` | SAML: no redirect binding for responses | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SamlAvoidRedirectBindingExecutorFactory.java` | default | vein | done |
| ADM-EXEC-33 | `saml-signature-enforcer` | SAML: signatures are on | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SamlSignatureEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-34 | `auth-flow-enforcer` | Choose the login flow and level | `services/src/main/java/org/keycloak/services/clientpolicy/executor/AuthenticationFlowSelectorExecutorFactory.java` | default | vein | done |
| ADM-EXEC-35 | `secure-client-authentication-assertion` | Only the issuer as the audience of client assertions | `services/src/main/java/org/keycloak/services/clientpolicy/executor/SecureClientAuthenticationAssertionExecutorFactory.java` | default | vein | done |
| ADM-EXEC-36 | `downscope-assertion-grant-enforcer` | No extra scopes in exchange and JWT grants | `services/src/main/java/org/keycloak/services/clientpolicy/executor/DownscopeAssertionGrantEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-37 | `jwt-claim-enforcer` | A claim of an assertion must match a pattern | `services/src/main/java/org/keycloak/services/clientpolicy/executor/JWTClaimEnforcerExecutorFactory.java` | default | vein | done |
| ADM-EXEC-38 | `tls-client-auth-ca-subject-dn` | Only certificates of a given CA | `services/src/main/java/org/keycloak/services/clientpolicy/executor/TlsClientAuthCASubjectDNExecutorFactory.java` | default | vein | done |
| ADM-EXEC-39 | `allowed-protocol-mappers` | Only listed mapper types | `services/src/main/java/org/keycloak/services/clientpolicy/executor/AllowedProtocolMappersExecutorFactory.java` | default | vein | done |
| ADM-EXEC-40 | `may-act` | Refuse subject tokens with `may_act` | `services/src/main/java/org/keycloak/services/clientpolicy/executor/RejectMayActClaimExecutorFactory.java` | preview | vein | done |
| ADM-EXEC-41 | `client-id-metadata-document` | Rules for client id metadata documents | `services/src/main/java/org/keycloak/protocol/oauth2/cimd/clientpolicy/executor/ClientIdMetadataDocumentExecutorFactory.java` | experimental | vein | done |

| ID | Global profile | For | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-PROF-01 | `fapi-1-baseline` | FAPI 1 baseline | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-02 | `fapi-1-advanced` | FAPI 1 advanced | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-03 | `fapi-ciba` | FAPI CIBA | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-04 | `fapi-2-security-profile` | FAPI 2 with certificate-bound tokens | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-05 | `fapi-2-message-signing` | FAPI 2 message signing | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-06 | `oauth-2-1-for-confidential-client` | OAuth 2.1 | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-07 | `oauth-2-1-for-public-client` | OAuth 2.1 | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-08 | `fapi-2-dpop-security-profile` | FAPI 2 with DPoP | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-09 | `fapi-2-dpop-message-signing` | FAPI 2 message signing with DPoP | `services/src/main/resources/keycloak-default-client-profiles.json` | default | vein | done |
| ADM-PROF-10 | `saml-security-profile` | SAML | `services/src/main/resources/keycloak-default-client-profiles.json` | default | artery | done |

## Authorization services

| ID | Policy type | Grants if | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-POL-01 | `role` | The user has the roles; each can be required; optional fetch of roles | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/role/RolePolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-02 | `user` | The user is listed | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/user/UserPolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-03 | `group` | The user is in the group, optionally in its children; from a claim or the realm | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/group/GroupPolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-04 | `client` | The client is listed | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/client/ClientPolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-05 | `client-scope` | The token has the scopes | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/clientscope/ClientScopePolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-06 | `time` | The time is in a range, with repeating day, month, year, hour and minute | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/time/TimePolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-07 | `regex` | A claim matches a regular expression | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/regex/RegexPolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-08 | `aggregate` | Other policies agree | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/aggregated/AggregatePolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-09 | `js` | A script from a JAR file says so. Hemlock refuses it by name; see [decisions.md](decisions.md) | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/js/JSPolicyProviderFactory.java` | preview | lymph | done |
| ADM-POL-10 | `uma` | The owner granted access | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/permission/UMAPolicyProviderFactory.java` | default | vein | done |
| ADM-POL-11 | `resource` | Permission on resources or a resource type | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/permission/ResourcePolicyProviderFactory.java` | default | lymph | done |
| ADM-POL-12 | `scope` | Permission on scopes | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/permission/ScopePolicyProviderFactory.java` | default | lymph | done |

| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-AUTHZ-01 | Resource server | `policyEnforcementMode` `ENFORCING`, `PERMISSIVE`, `DISABLED`; `decisionStrategy`; `allowRemoteResourceManagement` | `core/src/main/java/org/keycloak/representations/idm/authorization/ResourceServerRepresentation.java` | default | lymph | done |
| ADM-AUTHZ-02 | Resources | Name, type, URIs, scopes, owner, attributes, `ownerManagedAccess` | `core/src/main/java/org/keycloak/representations/idm/authorization/ResourceRepresentation.java` | default | lymph | done |
| ADM-AUTHZ-03 | Decision strategies | `UNANIMOUS`, `AFFIRMATIVE`, `CONSENSUS`; `logic` `POSITIVE` or `NEGATIVE` | `core/src/main/java/org/keycloak/representations/idm/authorization/DecisionStrategy.java` | default | lymph | done |
| ADM-AUTHZ-04 | Entitlement request | UMA grant without a ticket: `permission`, `audience`, `response_include_resource_name`, `response_permissions_limit`, `claim_token`, `permission_resource_format`, `permission_resource_matching_uri` | `services/src/main/java/org/keycloak/protocol/oidc/grants/PermissionGrantType.java` | default | vein | done |
| ADM-AUTHZ-05 | UMA tickets | Permission tickets, `submit_request`, approval by the owner in the account API | `services/src/main/java/org/keycloak/authorization/protection/permission/PermissionTicketService.java` | default | vein | done |
| ADM-AUTHZ-06 | Requesting party token | Upgrade with an existing `rpt`; `authorization.permissions` claim | `services/src/main/java/org/keycloak/authorization/authorization/AuthorizationTokenService.java` | default | vein | done |
| ADM-AUTHZ-07 | Policy evaluation tool | Explains the result for a chosen identity | `services/src/main/java/org/keycloak/authorization/admin/PolicyEvaluationService.java` | default | lymph | done |
| ADM-AUTHZ-08 | Import and export | The whole resource server as JSON | `services/src/main/java/org/keycloak/authorization/admin/ResourceServerService.java` | default | lymph | done |

`scripts/admin-rights-browser.sh` sets up authorization in the console, compares the evaluation with a granted and a refused UMA ticket, then exports and imports the settings.

## Fine-grained admin permissions

Version 2 is on per realm with `adminPermissionsEnabled`. It uses the internal client `admin-permissions`. All role checks run first; a permission can only add rights.
`scripts/admin-rights-browser.sh` checks that a grant on one group lets an administrator edit its members but not members of a second group, both in the console and through the API.
A permission for one object takes precedence over permissions for its type on the same scope. A group can also give rights over its members, including members of child groups. The permission for a user takes precedence over one through a group.

The six version 1 switches for users, clients and groups return `501` by default. Realm files keep policies on `realm-management` without treating them as version 2 grants.

| ID | Resource type | Scopes | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-FGAP-01 | `Clients` | `view`, `manage`, `map-roles`, `map-roles-client-scope`, `map-roles-composite` | `server-spi-private/src/main/java/org/keycloak/authorization/fgap/AdminPermissionsSchema.java` | default | lymph | done |
| ADM-FGAP-02 | `Groups` | `view`, `manage`, `manage-membership`, `manage-membership-of-members`, `manage-members`, `view-members`, `impersonate-members`, `delegate-members` | `server-spi-private/src/main/java/org/keycloak/authorization/fgap/AdminPermissionsSchema.java` | default | lymph | done |
| ADM-FGAP-03 | `Roles` | `map-role`, `map-role-client-scope`, `map-role-composite` | `server-spi-private/src/main/java/org/keycloak/authorization/fgap/AdminPermissionsSchema.java` | default | lymph | done |
| ADM-FGAP-04 | `Users` | `view`, `manage`, `impersonate`, `delegate`, `map-roles`, `manage-group-membership`, `reset-password` | `server-spi-private/src/main/java/org/keycloak/authorization/fgap/AdminPermissionsSchema.java` | default | lymph | done |
| ADM-FGAP-05 | `Organizations` | `view`, `manage` | `server-spi-private/src/main/java/org/keycloak/authorization/fgap/AdminPermissionsSchema.java` | default | lymph | done |
| ADM-FGAP-06 | Version 1 | Permissions for single clients, groups, roles, users and identity providers, stored in `realm-management` | `services/src/main/java/org/keycloak/services/resources/admin/fgap/MgmtPermissions.java` | deprecated | lymph | done |

## Events

| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-EVT-01 | User event types | 132 values of `EventType`: 66 names, each also with an `_ERROR` form | `server-spi-private/src/main/java/org/keycloak/events/EventType.java` | default | plasma | done |
| ADM-EVT-02 | Not saved by default | `REFRESH_TOKEN`, `INTROSPECT_TOKEN`, `USER_INFO_REQUEST`, `CLIENT_INFO`, `PUSHED_AUTHORIZATION_REQUEST` and others with `saveByDefault` false | `server-spi-private/src/main/java/org/keycloak/events/EventType.java` | default | plasma | done |
| ADM-EVT-03 | Deprecated types | `UPDATE_PASSWORD`, `UPDATE_TOTP`, `REMOVE_TOTP` are sent next to `UPDATE_CREDENTIAL` and `REMOVE_CREDENTIAL`; `VALIDATE_ACCESS_TOKEN` | `server-spi-private/src/main/java/org/keycloak/events/EventType.java` | deprecated | plasma | done |
| ADM-EVT-04 | Error values | 91 strings in `error` | `server-spi-private/src/main/java/org/keycloak/events/Errors.java` | default | plasma | done |
| ADM-EVT-05 | Detail keys | 103 names for keys and values in `details` | `server-spi-private/src/main/java/org/keycloak/events/Details.java` | default | plasma | done |
| ADM-EVT-06 | Admin events | Operation `CREATE`, `UPDATE`, `DELETE`, `ACTION`; resource type and path; optional body without secrets | `services/src/main/java/org/keycloak/services/resources/admin/AdminEventBuilder.java` | default | plasma | done |
| ADM-EVT-07 | Admin resource types | 40 values of `ResourceType` | `server-spi-private/src/main/java/org/keycloak/events/admin/ResourceType.java` | default | plasma | done |
| ADM-EVT-08 | Event store | Tables with search and expiry | `model/jpa/src/main/java/org/keycloak/events/jpa/JpaEventStoreProviderFactory.java` | default | marrow | done |
| ADM-EVT-09 | Listener `jboss-logging` | Writes events to the log | `services/src/main/java/org/keycloak/events/log/JBossLoggingEventListenerProviderFactory.java` | default | pulse | done |
| ADM-EVT-10 | Listener `email` | Mails the user after a failed login or a credential change | `services/src/main/java/org/keycloak/events/email/EmailEventListenerProviderFactory.java` | default | skin | done |
| ADM-EVT-11 | Listener `micrometer-user-event-metrics` | Counts events, `keycloak_user_events_total` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/services/metrics/events/MicrometerUserEventMetricsEventListenerProviderFactory.java` | default | pulse | done |
| ADM-EVT-12 | Listener `workflow-event-listener` | Starts workflows; always on | `services/src/main/java/org/keycloak/models/workflow/WorkflowsEventListenerFactory.java` | default | plasma | done |
| ADM-EVT-13 | Listener `ssf-events` | Sends security events in the transaction that changes the user. `SSF stream ownership and private subject changes survive requests` covers logout and subscriber selection. | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/event/SsfTransmitterEventListenerFactory.java` | experimental | hilum | done |

## Organizations

| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-ORG-01 | Organization | Name, alias (fixed after creation), description, redirect URL, attributes, enabled | `model/jpa/src/main/java/org/keycloak/organization/jpa/JpaOrganizationProviderFactory.java` | default | plasma | done |
| ADM-ORG-02 | Domains | Email domains with a `verified` mark; wildcard domains | `core/src/main/java/org/keycloak/representations/idm/OrganizationDomainRepresentation.java` | default | plasma | done |
| ADM-ORG-03 | Members | `MANAGED` members live and die with the organization, `UNMANAGED` members do not | `core/src/main/java/org/keycloak/representations/idm/MembershipType.java` | default | plasma | done |
| ADM-ORG-04 | Invitations | Email link to register or to join; state and expiry are stored | `services/src/main/java/org/keycloak/authentication/actiontoken/inviteorg/InviteOrgActionTokenHandler.java` | default | antigen | done |
| ADM-ORG-05 | Identity providers | Linked providers with domain, automatic redirect and membership settings | `services/src/main/java/org/keycloak/organization/admin/resource/OrganizationIdentityProvidersResource.java` | default | graft | done |
| ADM-ORG-06 | Groups | Groups inside an organization with role mappings | `services/src/main/java/org/keycloak/organization/admin/resource/OrganizationGroupsResource.java` | default | plasma | done |
| ADM-ORG-07 | Identity-first login | User name first, then the provider or the password | `services/src/main/java/org/keycloak/organization/authentication/authenticators/browser/OrganizationAuthenticatorFactory.java` | default | antigen | done |
| ADM-ORG-08 | Tokens | Scope `organization`, `organization:<alias>`, `organization:*` | `services/src/main/java/org/keycloak/organization/protocol/mappers/oidc/OrganizationMembershipMapper.java` | default | vein | done |

## Workflows

| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-WF-01 | Definition | JSON or YAML: `name`, `on`, `if`, `schedule`, `concurrency`, `steps` with `uses`, `with`, `after`, `priority` | `model/jpa/src/main/java/org/keycloak/models/workflow/DefaultWorkflowProviderFactory.java` | default | plasma | done |
| ADM-WF-02 | State | Next step and time for each resource | `model/jpa/src/main/java/org/keycloak/models/workflow/JpaWorkflowStateProviderFactory.java` | default | marrow | done |
| ADM-WF-03 | Runner | A scheduled task runs due steps in batches | `services/src/main/java/org/keycloak/models/workflow/WorkflowRunnerScheduledTask.java` | default | plasma | done |

| ID | Event | Starts when | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-WFEVT-01 | `user-authenticated` | A user logs in, optionally at a given client | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserAuthenticatedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-02 | `user-created` | A user is created | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserCreatedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-03 | `user-federated-identity-added` | An identity provider link is added | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserFedIdentityAddedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-04 | `user-federated-identity-removed` | An identity provider link is removed | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserFedIdentityRemovedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-05 | `user-group-membership-added` | A user joins a group | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserGroupMembershipAddedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-06 | `user-group-membership-removed` | A user leaves a group | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserGroupMembershipRemovedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-07 | `user-role-granted` | A role is granted | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserRoleGrantedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-08 | `user-role-revoked` | A role is revoked | `model/jpa/src/main/java/org/keycloak/models/workflow/events/UserRoleRevokedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-09 | `client-authenticated` | A client authenticates | `model/jpa/src/main/java/org/keycloak/models/workflow/events/ClientAuthenticatedWorkflowEventFactory.java` | default | plasma | done |
| ADM-WFEVT-10 | `client-created` | A client is created | `model/jpa/src/main/java/org/keycloak/models/workflow/events/ClientCreatedWorkflowEventFactory.java` | default | plasma | done |

| ID | Condition | True if | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-WFCOND-01 | `is-member-of` | The user is in a group | `model/jpa/src/main/java/org/keycloak/models/workflow/conditions/GroupMembershipWorkflowConditionFactory.java` | default | plasma | done |
| ADM-WFCOND-02 | `has-identity-provider-link` | The user is linked to a provider | `model/jpa/src/main/java/org/keycloak/models/workflow/conditions/IdentityProviderWorkflowConditionFactory.java` | default | plasma | done |
| ADM-WFCOND-03 | `has-user-attribute` | The user has an attribute value | `model/jpa/src/main/java/org/keycloak/models/workflow/conditions/UserAttributeWorkflowConditionFactory.java` | default | plasma | done |
| ADM-WFCOND-04 | `has-role` | The user has a role | `model/jpa/src/main/java/org/keycloak/models/workflow/conditions/RoleWorkflowConditionFactory.java` | default | plasma | done |

| ID | Step | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-WFSTEP-01 | `restart` | Start the workflow again | `model/jpa/src/main/java/org/keycloak/models/workflow/RestartWorkflowStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-02 | `notify-user` | Send an email from a template | `services/src/main/java/org/keycloak/models/workflow/NotifyUserStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-03 | `invite-user` | Send an email with an action link | `services/src/main/java/org/keycloak/models/workflow/InviteUserStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-04 | `disable-user` | Disable the user | `services/src/main/java/org/keycloak/models/workflow/DisableUserStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-05 | `delete-user` | Delete the user | `services/src/main/java/org/keycloak/models/workflow/DeleteUserStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-06 | `unlink-user` | Remove identity provider links | `services/src/main/java/org/keycloak/models/workflow/UnlinkUserStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-07 | `set-user-attribute` | Set attributes | `services/src/main/java/org/keycloak/models/workflow/SetUserAttributeStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-08 | `remove-user-attribute` | Remove attributes | `services/src/main/java/org/keycloak/models/workflow/RemoveUserAttributeStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-09 | `add-required-action` | Add a required action | `services/src/main/java/org/keycloak/models/workflow/AddRequiredActionStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-10 | `remove-required-action` | Remove a required action | `services/src/main/java/org/keycloak/models/workflow/RemoveRequiredActionStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-11 | `grant-role` | Grant roles | `services/src/main/java/org/keycloak/models/workflow/GrantRoleStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-12 | `revoke-role` | Revoke roles | `services/src/main/java/org/keycloak/models/workflow/RevokeRoleStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-13 | `join-group` | Add to groups | `services/src/main/java/org/keycloak/models/workflow/JoinGroupStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-14 | `leave-group` | Remove from groups | `services/src/main/java/org/keycloak/models/workflow/LeaveGroupStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-15 | `disable-client` | Disable the client | `services/src/main/java/org/keycloak/models/workflow/client/DisableClientStepProviderFactory.java` | default | plasma | done |
| ADM-WFSTEP-16 | `delete-client` | Delete the client | `services/src/main/java/org/keycloak/models/workflow/client/DeleteClientStepProviderFactory.java` | default | plasma | done |

## Import and export

| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| ADM-IMP-01 | Realm import by API | `POST /admin/realms` with a full representation | `services/src/main/java/org/keycloak/services/managers/RealmManager.java` | default | serum | done |
| ADM-IMP-02 | Import at start | `--import-realm` reads files and skips realms that exist | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/ImportRealmMixin.java` | default | serum | done |
| ADM-IMP-03 | Offline import | Directory or single file; realm files and `{realm}-users-N.json`; override or skip | `model/storage-services/src/main/java/org/keycloak/exportimport/dir/DirImportProviderFactory.java`, `model/storage-services/src/main/java/org/keycloak/exportimport/singlefile/SingleFileImportProviderFactory.java` | default | serum | done |
| ADM-IMP-04 | Offline export | Directory or single file; four ways to split users | `model/storage-services/src/main/java/org/keycloak/exportimport/dir/DirExportProviderFactory.java`, `model/storage-services/src/main/java/org/keycloak/exportimport/singlefile/SingleFileExportProviderFactory.java` | default | serum | done |
| ADM-IMP-05 | Placeholders | `${ENV_VAR:default}` in import files | `services/src/main/java/org/keycloak/exportimport/ExportImportManager.java` | default | serum | done |
| ADM-IMP-06 | Partial import | Clients, roles, identity providers and their mappers, groups and users into a realm, with `FAIL`, `SKIP` or `OVERWRITE` | `services/src/main/java/org/keycloak/partialimport/PartialImportManager.java` | default | serum | done |
| ADM-IMP-07 | Partial export | Realm settings with optional clients and groups; secrets are masked as `**********` | `services/src/main/java/org/keycloak/services/resources/admin/RealmAdminResource.java` | default | serum | done |
| ADM-IMP-08 | Old exports | Import accepts files of older Keycloak versions and migrates them | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultExportImportManager.java` | default | serum | done |
| ADM-IMP-09 | Realm data migration | Changes to existing realms at an upgrade, one class for each version | `services/src/main/java/org/keycloak/services/migration/DefaultMigrationProviderFactory.java` | default | marrow | done |

## Count

Run these commands in the root of the Keycloak source tree. `sf` finds the service files that are not for tests:

```sh
sf() { find . -path "*META-INF/services/$1" -not -path '*/test*' -not -path '*/target/*' | xargs grep -hvE '^ *(#|$)' | sort -u | wc -l; }
```

| What | Command | Keycloak | Rows |
|---|---|---|---|
| Policy conditions | `sf org.keycloak.services.clientpolicy.condition.ClientPolicyConditionProviderFactory` | 14 | 14 (ADM-COND) |
| Policy executors | `sf org.keycloak.services.clientpolicy.executor.ClientPolicyExecutorProviderFactory` | 41 | 41 (ADM-EXEC) |
| Global profiles | `grep -c '"executors"' services/src/main/resources/keycloak-default-client-profiles.json` | 10 | 10 (ADM-PROF) |
| Authorization policy types | `sf org.keycloak.authorization.policy.provider.PolicyProviderFactory` | 12 | 12 (ADM-POL) |
| Workflow steps | `sf org.keycloak.models.workflow.WorkflowStepProviderFactory` | 16 | 16 (ADM-WFSTEP) |
| Workflow conditions | `sf org.keycloak.models.workflow.WorkflowConditionProviderFactory` | 4 | 4 (ADM-WFCOND) |
| Workflow events | `sf org.keycloak.models.workflow.WorkflowEventProviderFactory` | 10 | 10 (ADM-WFEVT) |
| Event listeners | `sf org.keycloak.events.EventListenerProviderFactory` | 5 | 5 rows named "Listener" in ADM-EVT |
| Validators | `sf org.keycloak.validate.ValidatorFactory` | 29 | 18 (ADM-VAL); 14 have their own row, 15 internal ones share 4 rows |
| Realm fields | fields of `RealmRepresentation.java` | 156 | 26 (ADM-REALM); each field name is in a row, and the 12 passwordless fields share one pattern |
