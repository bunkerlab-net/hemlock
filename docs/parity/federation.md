# Identity brokering and user federation

Two ways to use users from elsewhere. An identity provider sends the user to another login server. A user storage provider reads users from a directory. All ids and keys are in realm JSON.

## Identity providers


| ID | Provider id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-IDP-01 | `oidc` | Any OpenID Connect provider | `services/src/main/java/org/keycloak/broker/oidc/OIDCIdentityProviderFactory.java` | default | graft | done |
| FED-IDP-02 | `keycloak-oidc` | Another Keycloak; also reads roles from the access token and accepts `k_logout` | `services/src/main/java/org/keycloak/broker/oidc/KeycloakOIDCIdentityProviderFactory.java` | default | graft | done |
| FED-IDP-03 | `oauth2` | An OAuth 2.0 server with a user info endpoint and configurable claim names | `services/src/main/java/org/keycloak/broker/oauth/OAuth2IdentityProviderFactory.java` | default | graft | done |
| FED-IDP-04 | `saml` | A SAML 2.0 identity provider | `services/src/main/java/org/keycloak/broker/saml/SAMLIdentityProviderFactory.java` | default | graft | done |
| FED-IDP-05 | `oid4vp` | One SD-JWT credential with an ES256 key binding. `scripts/wallet-browser.sh` covers the first broker login, a returning user and an email collision. | `services/src/main/java/org/keycloak/broker/oid4vp/OID4VPIdentityProviderFactory.java` | experimental | graft | done |
| FED-IDP-06 | `kubernetes` | Trust for Kubernetes service account tokens as client assertions; not a login | `services/src/main/java/org/keycloak/broker/kubernetes/KubernetesIdentityProviderFactory.java` | default | graft | done |
| FED-IDP-07 | `spiffe` | Trust for SPIFFE JWT-SVIDs as client assertions; not a login | `services/src/main/java/org/keycloak/broker/spiffe/SpiffeIdentityProviderFactory.java` | preview | graft | done |
| FED-IDP-08 | `jwt-authorization-grant` | Trust for assertions in the JWT bearer grant; not a login | `services/src/main/java/org/keycloak/broker/jwtauthorizationgrant/JWTAuthorizationGrantIdentityProviderFactory.java` | default | graft | done |
| FED-IDP-09 | `default-trust` | Supplies trust material when `oid4vc-vci`, `oid4vc-vp` or `client-auth-abca` is on. See the `credential issuer` comparison and `serum/src/broker_tests.blood`. | `services/src/main/java/org/keycloak/broker/trust/DefaultTrustIdentityProviderFactory.java` | preview | graft | done |

## Social providers


| ID | Provider id | Does | Special options | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| FED-SOC-01 | `facebook` | Facebook | `fetchedFields` | `services/src/main/java/org/keycloak/social/facebook/FacebookIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-02 | `paypal` | PayPal | `sandbox` | `services/src/main/java/org/keycloak/social/paypal/PayPalIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-03 | `github` | GitHub and GitHub Enterprise | `baseUrl`, `apiUrl`, `githubJsonFormat` | `services/src/main/java/org/keycloak/social/github/GitHubIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-04 | `google` | Google | `prompt`, `hostedDomain`, `userIp`, `offlineAccess` | `services/src/main/java/org/keycloak/social/google/GoogleIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-05 | `linkedin-openid-connect` | LinkedIn through OpenID Connect |  | `services/src/main/java/org/keycloak/social/linkedin/LinkedInOIDCIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-06 | `stackoverflow` | Stack Overflow | `key` | `services/src/main/java/org/keycloak/social/stackoverflow/StackoverflowIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-07 | `twitter` | Twitter with OAuth 1.0a |  | `services/src/main/java/org/keycloak/social/twitter/TwitterIdentityProviderFactory.java` | deprecated | graft | done |
| FED-SOC-08 | `microsoft` | Microsoft Entra ID and personal accounts | `prompt`, `tenantId` | `services/src/main/java/org/keycloak/social/microsoft/MicrosoftIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-09 | `openshift-v4` | OpenShift 4 | `baseUrl` | `services/src/main/java/org/keycloak/social/openshift/OpenshiftV4IdentityProviderFactory.java` | default | graft | done |
| FED-SOC-10 | `gitlab` | GitLab |  | `services/src/main/java/org/keycloak/social/gitlab/GitLabIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-11 | `bitbucket` | Bitbucket |  | `services/src/main/java/org/keycloak/social/bitbucket/BitbucketIdentityProviderFactory.java` | default | graft | done |
| FED-SOC-12 | `instagram` | Instagram. A link with the id of its older API (`ig_id`) moves to the new id at the next login |  | `services/src/main/java/org/keycloak/social/instagram/InstagramIdentityProviderFactory.java` | deprecated | graft | done |

## Settings and behaviour


| ID | Settings | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-CFG-01 | `alias`, `displayName`, `enabled`, `guiOrder`, `hideOnLogin`, `showInAccountConsole` | Appearance | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | default | graft | done |
| FED-CFG-02 | `firstBrokerLoginFlowAlias`, `postBrokerLoginFlowAlias` | Flows after the external login | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | default | graft | done |
| FED-CFG-03 | `syncMode` | `IMPORT` once, `LEGACY`, or `FORCE` at each login; a mapper can override it | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | default | graft | done |
| FED-CFG-04 | `storeToken`, `addReadTokenRoleOnCreate`, `storeTokenInSession` | Keep the external tokens | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | default | graft | done |
| FED-CFG-05 | `trustEmail`, `linkOnly`, `authenticateByDefault` | Account linking rules | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | default | graft | done |
| FED-CFG-06 | `doNotStoreUsers` | Transient users: no user record. Needs the feature `transient-users` | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | experimental | graft | done |
| FED-CFG-07 | `filteredByClaim`, `claimFilterName`, `claimFilterValue` | Refuse users without a claim value | `server-spi/src/main/java/org/keycloak/models/IdentityProviderModel.java` | default | graft | done |
| FED-CFG-08 | `loginHint`, `passMaxAge`, `uiLocales`, `forwardParameters`, `prompt`, `acr_values` | Values passed to the external server | `services/src/main/java/org/keycloak/broker/oidc/OAuth2IdentityProviderConfig.java` | default | graft | done |
| FED-CFG-09 | `clientAuthMethod`, `clientId`, `clientSecret`, `clientAssertionSigningAlg`, `clientAssertionAudience`, `jwtX509HeadersEnabled` | Client authentication at the external server, by secret, HMAC JWT or signed JWT | `services/src/main/java/org/keycloak/broker/oidc/OAuth2IdentityProviderConfig.java` | default | graft | done |
| FED-CFG-10 | `pkceEnabled`, `pkceMethod` | PKCE as a client | `services/src/main/java/org/keycloak/broker/oidc/OAuth2IdentityProviderConfig.java` | default | graft | done |
| FED-CFG-11 | `authorizationUrl`, `tokenUrl`, `userInfoUrl`, `tokenIntrospectionUrl`, `logoutUrl`, `issuer`, `defaultScope` | External endpoints; can be imported from discovery | `services/src/main/java/org/keycloak/broker/oidc/OIDCIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-12 | `validateSignature`, `useJwksUrl`, `jwksUrl`, `publicKeySignatureVerifier` | Check of external tokens, with a key cache | `services/src/main/java/org/keycloak/broker/oidc/OIDCIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-13 | `disableNonce`, `disableUserInfo`, `disableTypeClaimCheck`, `isAccessTokenJWT`, `allowClientIdAsAudience`, `allowedClockSkew` | Tolerance for servers that differ | `services/src/main/java/org/keycloak/broker/oidc/OIDCIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-14 | `backchannelSupported`, `sendIdTokenOnLogout`, `sendClientIdOnLogout` | Logout at the external server | `services/src/main/java/org/keycloak/broker/oidc/OIDCIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-15 | `supportsClientAssertions`, `supportsClientAssertionReuse`, `fedClientAssertionMaxExp` | Accept this issuer's JWTs as client authentication | `services/src/main/java/org/keycloak/broker/oidc/OIDCIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-16 | `jwtAuthorizationGrant*` | Accept this issuer's JWTs in the JWT bearer grant | `services/src/main/java/org/keycloak/broker/jwtauthorizationgrant/JWTAuthorizationGrantConfig.java` | default | graft | done |
| FED-CFG-17 | SAML: `entityId`, `idpEntityId`, `singleSignOnServiceUrl`, `singleLogoutServiceUrl`, `artifactResolutionServiceUrl` | SAML endpoints; can be imported from metadata | `services/src/main/java/org/keycloak/broker/saml/SAMLIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-18 | SAML: `postBindingAuthnRequest`, `postBindingResponse`, `postBindingLogout`, `artifactBindingResponse` | Bindings | `services/src/main/java/org/keycloak/broker/saml/SAMLIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-19 | SAML: `wantAuthnRequestsSigned`, `wantAssertionsSigned`, `wantAssertionsEncrypted`, `validateSignature`, `signatureAlgorithm`, `encryptionAlgorithm`, `xmlSigKeyInfoKeyNameTransformer`, `signSpMetadata` | Signatures and encryption | `services/src/main/java/org/keycloak/broker/saml/SAMLIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-20 | SAML: `nameIDPolicyFormat`, `principalType`, `principalAttribute`, `allowCreate`, `forceAuthn`, `authnContextClassRefs`, `authnContextDeclRefs`, `authnContextComparisonType`, `attributeConsumingServiceIndex`, `attributeConsumingServiceName` | Request content and user identity | `services/src/main/java/org/keycloak/broker/saml/SAMLIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-21 | SAML: `useMetadataDescriptorUrl`, `metadataDescriptorUrl`, `descriptorCacheSeconds`, `proxyRestrictionValidation`, `oneTimeUseMaxAgeSeconds` | Keys from metadata and extra checks | `services/src/main/java/org/keycloak/broker/saml/SAMLIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-22 | OID4VP: `dcqlQuery`, `responseMode`, `walletScheme`, `principalAttribute`, `trustMaterialIdps`, `trustedIssuerJwks` | The `wallet presentation` comparison uses both response modes, inline keys and a trust provider. The console preserves the query and key set as JSON text. | `services/src/main/java/org/keycloak/broker/oid4vp/OID4VPIdentityProviderConfig.java` | experimental | graft | done |
| FED-CFG-23 | Kubernetes: `issuer`, `issuerDiscoveryUrl` | Cluster issuer | `services/src/main/java/org/keycloak/broker/kubernetes/KubernetesIdentityProviderConfig.java` | default | graft | done |
| FED-CFG-24 | SPIFFE: `trustDomain`, `bundleEndpoint` | Trust domain | `services/src/main/java/org/keycloak/broker/spiffe/SpiffeIdentityProviderConfig.java` | preview | graft | done |
| FED-CFG-25 | Trust material: `useX509`, `trustedCertificates`, `requiredExtendedKeyUsages`, JWKS URL or public key | The `credential issuer` comparison checks local and remote keys and certificate chains. `vein/src/presentation_trust_tests.blood` checks the issuer and required extended key usage. | `services/src/main/java/org/keycloak/broker/trust/DefaultTrustIdentityProviderConfig.java` | preview | graft | done |


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-BRK-01 | First login | Create or link the local user through the first broker login flow | `services/src/main/java/org/keycloak/services/resources/IdentityBrokerService.java` | default | graft | done |
| FED-BRK-02 | Account linking | From the account console, by `kc_action=idp_link:<alias>`, or by the legacy link endpoint | `services/src/main/java/org/keycloak/broker/provider/IdpLinkAction.java` | default | graft | done |
| FED-BRK-03 | Token retrieval | Read the stored external token (HTTP-BROKER-06 and HTTP-BROKER-07) | `services/src/main/java/org/keycloak/services/resources/IdentityBrokerService.java` | default | graft | done |
| FED-BRK-04 | Organization providers | A provider can belong to an organization with email domains and automatic membership | `services/src/main/java/org/keycloak/organization/authentication/authenticators/broker/IdpOrganizationAuthenticatorFactory.java` | default | graft | done |
| FED-BRK-05 | Configuration import and export | Import from OIDC discovery or SAML metadata; export SP metadata | `services/src/main/java/org/keycloak/services/resources/admin/IdentityProvidersResource.java` | default | serum | done |
| FED-BRK-06 | Vault values | `${vault.name}` in secrets | `services/src/main/java/org/keycloak/broker/oidc/OAuth2IdentityProviderConfig.java` | default | graft | done |

## Identity provider mappers


| ID | Mapper id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-MAP-01 | `oidc-hardcoded-group-idp-mapper` | Fixed group; works for every provider | `services/src/main/java/org/keycloak/broker/provider/HardcodedGroupMapper.java` | default | graft | done |
| FED-MAP-02 | `oidc-hardcoded-role-idp-mapper` | Fixed role; works for every provider | `services/src/main/java/org/keycloak/broker/provider/HardcodedRoleMapper.java` | default | graft | done |
| FED-MAP-03 | `hardcoded-attribute-idp-mapper` | Fixed user attribute; works for every provider | `services/src/main/java/org/keycloak/broker/provider/HardcodedAttributeMapper.java` | default | graft | done |
| FED-MAP-04 | `hardcoded-user-session-attribute-idp-mapper` | Fixed session note; works for every provider | `services/src/main/java/org/keycloak/broker/provider/HardcodedUserSessionAttributeMapper.java` | default | graft | done |
| FED-MAP-05 | `oidc-role-idp-mapper` | Role if a claim has a value | `services/src/main/java/org/keycloak/broker/oidc/mappers/ClaimToRoleMapper.java` | default | graft | done |
| FED-MAP-06 | `oidc-advanced-role-idp-mapper` | Role if several claims match, with regular expressions | `services/src/main/java/org/keycloak/broker/oidc/mappers/AdvancedClaimToRoleMapper.java` | default | graft | done |
| FED-MAP-07 | `oidc-advanced-group-idp-mapper` | Group if several claims match, with regular expressions | `services/src/main/java/org/keycloak/broker/oidc/mappers/AdvancedClaimToGroupMapper.java` | default | graft | done |
| FED-MAP-08 | `oidc-user-session-note-idp-mapper` | Claims to session notes | `services/src/main/java/org/keycloak/broker/oidc/mappers/ClaimToUserSessionNoteMapper.java` | default | graft | done |
| FED-MAP-09 | `keycloak-oidc-role-to-role-idp-mapper` | Role of the external Keycloak to a local role | `services/src/main/java/org/keycloak/broker/oidc/mappers/ExternalKeycloakRoleToRoleMapper.java` | default | graft | done |
| FED-MAP-10 | `oidc-user-attribute-idp-mapper` | Claim to a user attribute | `services/src/main/java/org/keycloak/broker/oidc/mappers/UserAttributeMapper.java` | default | graft | done |
| FED-MAP-11 | `oidc-username-idp-mapper` | User name or broker id from a template such as `${ALIAS}.${CLAIM.sub}` | `services/src/main/java/org/keycloak/broker/oidc/mappers/UsernameTemplateMapper.java` | default | graft | done |
| FED-MAP-12 | `oid4vp-sd-jwt-user-attribute-idp-mapper` | SD-JWT claim to a user attribute. With `FORCE`, the mapped claim updates an existing user's profile. Tests cover nested paths, escaped dots and disclosed array elements. | `services/src/main/java/org/keycloak/broker/oid4vp/mappers/OID4VPSdJwtUserAttributeMapper.java` | experimental | graft | done |
| FED-MAP-13 | `oid4vp-sd-jwt-user-session-attribute-idp-mapper` | SD-JWT claim to a session note. A user session note protocol mapper can include the disclosed email in the access token. | `services/src/main/java/org/keycloak/broker/oid4vp/mappers/OID4VPSdJwtUserSessionAttributeMapper.java` | experimental | graft | done |
| FED-MAP-14 | `saml-role-idp-mapper` | Role if an attribute has a value | `services/src/main/java/org/keycloak/broker/saml/mappers/AttributeToRoleMapper.java` | default | graft | done |
| FED-MAP-15 | `saml-advanced-role-idp-mapper` | Role if several attributes match | `services/src/main/java/org/keycloak/broker/saml/mappers/AdvancedAttributeToRoleMapper.java` | default | graft | done |
| FED-MAP-16 | `saml-advanced-group-idp-mapper` | Group if several attributes match | `services/src/main/java/org/keycloak/broker/saml/mappers/AdvancedAttributeToGroupMapper.java` | default | graft | done |
| FED-MAP-17 | `saml-user-attribute-idp-mapper` | SAML attribute to a user attribute | `services/src/main/java/org/keycloak/broker/saml/mappers/UserAttributeMapper.java` | default | graft | done |
| FED-MAP-18 | `saml-xpath-attribute-idp-mapper` | Part of a SAML attribute, by XPath, to a user attribute | `services/src/main/java/org/keycloak/broker/saml/mappers/XPathAttributeMapper.java` | default | graft | done |
| FED-MAP-19 | `saml-username-idp-mapper` | User name from a template | `services/src/main/java/org/keycloak/broker/saml/mappers/UsernameTemplateMapper.java` | default | graft | done |
| FED-MAP-20 | `facebook-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/facebook/FacebookUserAttributeMapper.java` | default | graft | done |
| FED-MAP-21 | `github-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/github/GitHubUserAttributeMapper.java` | default | graft | done |
| FED-MAP-22 | `paypal-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/paypal/PayPalUserAttributeMapper.java` | default | graft | done |
| FED-MAP-23 | `google-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/google/GoogleUserAttributeMapper.java` | default | graft | done |
| FED-MAP-24 | `linkedin-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/linkedin/LinkedInUserAttributeMapper.java` | default | graft | done |
| FED-MAP-25 | `stackoverflow-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/stackoverflow/StackoverflowUserAttributeMapper.java` | default | graft | done |
| FED-MAP-26 | `microsoft-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/microsoft/MicrosoftUserAttributeMapper.java` | default | graft | done |
| FED-MAP-27 | `instagram-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/instagram/InstagramUserAttributeMapper.java` | deprecated | graft | done |
| FED-MAP-28 | `openshift-v4-user-attribute-mapper` | Profile field to a user attribute | `services/src/main/java/org/keycloak/social/openshift/OpenshiftV4AttributeMapper.java` | default | graft | done |

## User storage providers


| ID | Provider id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-UST-01 | `ldap` | LDAP v3 directories, Active Directory included | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | graft | done |
| FED-UST-02 | `kerberos` | Kerberos tickets without a directory | `federation/kerberos/src/main/java/org/keycloak/federation/kerberos/KerberosFederationProviderFactory.java` | default | graft | done |
| FED-UST-03 | `sssd` | Users of the host's SSSD, over D-Bus and PAM | `federation/sssd/src/main/java/org/keycloak/federation/sssd/SSSDFederationProviderFactory.java` | default | graft | n/a |
| FED-UST-04 | `ipatuura` | Users of FreeIPA, Active Directory or LDAP behind an IPA-Tuura bridge: settings, search, creation, changes, removal, passwords and Kerberos tickets. Compared with Keycloak in the scenarios `bridge settings`, `bridge users`, `bridge writes` and `bridge tickets`, both against a bridge of our own. Nobody has tried it with a real one. | `federation/ipatuura/src/main/java/org/keycloak/ipatuura_user_spi/IpatuuraUserStorageProviderFactory.java` | experimental | graft | done |


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-STOR-01 | Several providers | Local users first, then the providers by priority; the id of a user that is not imported starts with `f:` | `model/storage-private/src/main/java/org/keycloak/storage/UserStorageManager.java` | default | graft | done |
| FED-STOR-02 | Import mode | `importEnabled` copies users into the database; without it, users are read each time and extra data goes to federated storage | `model/storage/src/main/java/org/keycloak/storage/UserStorageProviderModel.java` | default | graft | done |
| FED-STOR-03 | Sync | Full and changed-user sync by period or on request; `removeInvalidUsersEnabled` deletes users that are gone | `model/storage-private/src/main/java/org/keycloak/storage/UserStorageSyncTask.java` | default | graft | done |
| FED-STOR-04 | Cache policy | `DEFAULT`, `EVICT_DAILY`, `EVICT_WEEKLY`, `MAX_LIFESPAN`, `NO_CACHE` | `model/storage/src/main/java/org/keycloak/storage/CacheableStorageProviderModel.java` | default | graft | done |
| FED-STOR-05 | Java user storage SPI | Custom providers in JAR files, see [conflicts.md](conflicts.md) | `model/storage/src/main/java/org/keycloak/storage/UserStorageProviderFactory.java` | default | graft | n/a |

## LDAP


| ID | Feature | Settings | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-LDAP-01 | Connection | `connectionUrl`, `startTls`, `useTruststoreSpi`, `connectionTimeout`, `readTimeout`, `connectionPooling`, `referral`. `follow` uses only listed endpoints, preserves TLS and stops after eight referrals. See `trocar/src/bank_tests.blood`. | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | trocar | done |
| FED-LDAP-02 | Bind | `authType` `simple` or `none`, `bindDn`, `bindCredential` with vault values | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | trocar | done |
| FED-LDAP-03 | Vendor defaults | `vendor`: `ad`, `rhds`, `tivoli`, `edirectory`, `other` | `server-spi-private/src/main/java/org/keycloak/models/LDAPConstants.java` | default | trocar | done |
| FED-LDAP-04 | User search | `usersDn`, `relativeCreateDn`, `searchScope`, `userObjectClasses`, `customUserSearchFilter`, `usernameLDAPAttribute`, `rdnLDAPAttribute`, `uuidLDAPAttribute` | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | graft | done |
| FED-LDAP-05 | Paging | `pagination` with the simple paged results control; `maxConditions` limits a filter | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | trocar | done |
| FED-LDAP-06 | Edit mode | `READ_ONLY`, `WRITABLE`, `UNSYNCED` | `model/storage/src/main/java/org/keycloak/storage/UserStorageProvider.java` | default | graft | done |
| FED-LDAP-07 | New users | `syncRegistrations` creates them in the directory | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProvider.java` | default | graft | done |
| FED-LDAP-08 | Password check | LDAP bind; `validatePasswordPolicy` applies the realm policy to changes | `federation/ldap/src/main/java/org/keycloak/storage/ldap/idm/store/ldap/LDAPIdentityStore.java` | default | graft | done |
| FED-LDAP-09 | Password change | `usePasswordModifyExtendedOp`, or `unicodePwd` for Active Directory | `federation/ldap/src/main/java/org/keycloak/storage/ldap/idm/store/ldap/LDAPOperationManager.java` | default | graft | done |
| FED-LDAP-10 | Password policy control | `enableLdapPasswordPolicy` reads "must change password" from the directory | `federation/ldap/src/main/java/org/keycloak/storage/ldap/idm/store/ldap/LDAPIdentityStore.java` | default | graft | done |
| FED-LDAP-11 | Sync | `batchSizeForSync`; changed users by `createTimestamp` and `modifyTimestamp` | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | graft | done |
| FED-LDAP-12 | Trust | `trustEmail` marks the email address as verified | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java` | default | graft | done |
| FED-LDAP-13 | Test calls | Connection, bind and server capability tests (HTTP-IDP-25 to HTTP-IDP-27) | `federation/ldap/src/main/java/org/keycloak/services/managers/LDAPServerCapabilitiesManager.java` | default | graft | done |
| FED-LDAP-14 | Kerberos with LDAP | `allowKerberosAuthentication` and the Kerberos settings below | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProvider.java` | default | graft | done |
| FED-LDAP-15 | Metrics | LDAP request duration by operation, outcome and error class. No user data in labels. | `federation/ldap/src/main/java/org/keycloak/storage/ldap/idm/store/ldap/LDAPContextManager.java` | experimental | trocar | done |


| ID | LDAP mapper id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-LMAP-01 | `user-attribute-ldap-mapper` | LDAP attribute to a user attribute; default value, read-only, binary with base64 or UUID | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/UserAttributeLDAPStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-02 | `full-name-ldap-mapper` | One attribute to first and last name | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/FullNameLDAPStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-03 | `group-ldap-mapper` | LDAP groups to groups, with hierarchy, modes `READ_ONLY`, `LDAP_ONLY`, `IMPORT`, and sync both ways | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/membership/group/GroupLDAPStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-04 | `role-ldap-mapper` | LDAP groups to realm or client roles | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/membership/role/RoleLDAPStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-05 | `hardcoded-ldap-role-mapper` | Fixed role for all LDAP users | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/HardcodedLDAPRoleStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-06 | `hardcoded-ldap-group-mapper` | Fixed group for all LDAP users | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/HardcodedLDAPGroupStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-07 | `hardcoded-attribute-mapper` | Fixed user attribute | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/HardcodedAttributeMapperFactory.java` | default | graft | done |
| FED-LMAP-08 | `hardcoded-ldap-attribute-mapper` | Fixed LDAP attribute for new users; `${RANDOM}` gives a random value | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/HardcodedLDAPAttributeMapperFactory.java` | default | graft | done |
| FED-LMAP-09 | `certificate-ldap-mapper` | LDAP certificate to a user attribute, DER or PEM | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/CertificateLDAPStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-10 | `kerberos-principal-attribute-mapper` | Keeps the Kerberos principal of the user current | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/KerberosPrincipalAttributeMapperFactory.java` | default | graft | done |
| FED-LMAP-11 | `msad-user-account-control-mapper` | Active Directory account state: disabled, password expired, password policy hints | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/msad/MSADUserAccountControlStorageMapperFactory.java` | default | graft | done |
| FED-LMAP-12 | `msad-lds-user-account-control-mapper` | The same for Active Directory LDS | `federation/ldap/src/main/java/org/keycloak/storage/ldap/mappers/msadlds/MSADLDSUserAccountControlStorageMapperFactory.java` | default | graft | done |

## Kerberos


| ID | Feature | Settings | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| FED-KRB-01 | SPNEGO login | `Negotiate` header, service ticket checked with a key table | `federation/kerberos/src/main/java/org/keycloak/federation/kerberos/impl/SPNEGOAuthenticator.java` | default | valve | done |
| FED-KRB-02 | Realm settings | `kerberosRealm`, `allowedKerberosRealms`, `serverPrincipal`, `keyTab`, `krbPrincipalAttribute`, `debug` | `common/src/main/java/org/keycloak/common/constants/KerberosConstants.java` | default | valve | done |
| FED-KRB-03 | Password login | `allowPasswordAuthentication`, `useKerberosForPasswordAuthentication` | `federation/kerberos/src/main/java/org/keycloak/federation/kerberos/impl/KerberosUsernamePasswordAuthenticator.java` | default | valve | done |
| FED-KRB-04 | Credential delegation | The ticket goes into the session note `gss_delegation_credential` for a protocol mapper. `valve` makes the value, and the login keeps it | `federation/kerberos/src/main/java/org/keycloak/federation/kerberos/KerberosFederationProvider.java` | default | valve | done |
| FED-KRB-05 | Profile at first login | `updateProfileFirstLogin` | `federation/kerberos/src/main/java/org/keycloak/federation/kerberos/KerberosFederationProviderFactory.java` | default | graft | done |

## Count

```sh
S=services/src/main/resources/META-INF/services
grep -cE '^org\.keycloak' $S/org.keycloak.broker.provider.IdentityProviderFactory \
  $S/org.keycloak.broker.social.SocialIdentityProviderFactory \
  $S/org.keycloak.broker.provider.IdentityProviderMapper
grep -hE '^org\.keycloak' \
  federation/ldap/src/main/resources/META-INF/services/org.keycloak.storage.ldap.mappers.LDAPStorageMapperFactory | wc -l
find federation -path '*/src/main/*' -name org.keycloak.storage.UserStorageProviderFactory | wc -l
```

They print 9, 12, 28, 12 and 4. The rows are FED-IDP 9, FED-SOC 12, FED-MAP 28, FED-LMAP 12 and FED-UST 4. The settings rows group the configuration keys of the classes that they name.
