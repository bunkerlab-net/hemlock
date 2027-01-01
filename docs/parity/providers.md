# Other providers and services

Provider types that have no place in the other files: small protocols, storage, crypto, and the server's own services.

## OID4VC credential issuance

The endpoints are HTTP-VC, the grant is OIDC-GRANT-09 and the mappers are OIDC-VCMAP.

| ID | Part | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-VC-01 | Format `jwt_vc_json` | Signed JWT credential | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/credentialbuilder/JwtCredentialBuilderFactory.java`, `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/signing/JwtCredentialSignerFactory.java` | preview | capillary | done |
| PRV-VC-02 | Format `dc+sd-jwt` | SD-JWT credential with decoys and visible claims | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/credentialbuilder/SdJwtCredentialBuilderFactory.java`, `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/signing/SdJwtCredentialSignerFactory.java` | preview | capillary | done |
| PRV-VC-03 | Format `mso_mdoc` | ISO 18013-5 credential in CBOR with COSE signature. Realm key providers hold only the leaf certificate, not intermediates. | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/credentialbuilder/MdocCredentialBuilderFactory.java`, `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/signing/MdocCredentialSignerFactory.java` | experimental | capillary | done |
| PRV-VC-04 | Proof `jwt` | Key proof from the wallet | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/keybinding/JwtProofValidatorFactory.java` | preview | capillary | done |
| PRV-VC-05 | Proof `attestation` | Key attestation with trusted keys | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/keybinding/AttestationProofValidatorFactory.java` | preview | capillary | done |
| PRV-VC-06 | Nonce | Signed `c_nonce` without server state | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/keybinding/JwtCNonceHandlerFactory.java` | preview | capillary | done |
| PRV-VC-07 | Pre-authorized code | Signed code without server state | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/credentialoffer/preauth/JwtPreAuthCodeHandlerFactory.java` | experimental | capillary | done |
| PRV-VC-08 | Offers | Creation and storage of credential offers | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/credentialoffer/DefaultCredentialOfferProviderFactory.java`, `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/credentialoffer/DefaultCredentialOfferStorageFactory.java` | preview | capillary | done |

## Shared signals

The endpoints are HTTP-SSF.

| ID | Part | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-SSF-01 | Events | CAEP `session-revoked` and `credential-change`; RISC `account-disabled`, `account-enabled`, `account-purged`; stream `verification` and `stream-updated`. Compared signed payloads for push and poll. | `ssf/core/src/main/java/org/keycloak/ssf/event/DefaultSsfEventProviderFactory.java` | experimental | hilum | done |
| PRV-SSF-02 | Event tokens | Signed security event tokens with a subject format for each receiver | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/event/SecurityEventTokenEncoder.java`, `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/event/SsfUserSubjectFormats.java` | experimental | hilum | done |
| PRV-SSF-03 | Push delivery | RFC 8935, through an outbox table with retries | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/delivery/push/PushDeliveryService.java`, `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/outbox/SsfPushDeliveryHandler.java` | experimental | serum | done |
| PRV-SSF-04 | Poll delivery | RFC 8936 | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/delivery/poll/PollDeliveryService.java` | experimental | serum | done |
| PRV-SSF-05 | Push URL check | The URL must match `ssf.validPushUrls` of the client, use HTTPS, and not resolve to a private address | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/support/SsfPushUrlValidator.java` | experimental | serum | done |
| PRV-SSF-06 | Subjects | Which users a stream reports, with a grace time after removal | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/subject/SubjectManagementService.java`, `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/subject/DefaultSsfSubjectInclusionResolver.java` | experimental | hilum | done |
| PRV-SSF-07 | Admin endpoints | Stream and event administration. Compared all 19 routes, permissions and emitted events on SQLite and PostgreSQL. | `ssf/services/src/main/java/org/keycloak/ssf/services/admin/SsfAdminRealmResourceProviderFactory.java`, `ssf/services/src/main/java/org/keycloak/ssf/services/SsfRealmResourceProviderFactory.java` | experimental | serum | done |

## SCIM

The endpoints are HTTP-SCIM and the resource types are HTTP-SCIMTYPE.

| ID | Part | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-SCIM-01 | Filters | SCIM filter language as a database query | `scim/core/src/main/java/org/keycloak/scim/filter/FilterUtils.java`, `scim/model/src/main/java/org/keycloak/scim/model/filter/ScimJPAPredicateProvider.java` | default | capillary | done |
| PRV-SCIM-02 | Patch | `add`, `replace` and `remove` with paths | `scim/core/src/main/java/org/keycloak/scim/protocol/request/PatchRequest.java` | default | capillary | done |
| PRV-SCIM-03 | Schemas | Core user, enterprise user, group and an extension for user profile attributes | `scim/model/src/main/java/org/keycloak/scim/model/user/UserCoreModelSchema.java`, `scim/model/src/main/java/org/keycloak/scim/model/user/UserEnterpriseModelSchema.java`, `scim/model/src/main/java/org/keycloak/scim/model/user/UserExtensionModelSchema.java`, `scim/model/src/main/java/org/keycloak/scim/model/group/GroupCoreModelSchema.java` | default | capillary | done |
| PRV-SCIM-04 | Resource root | Mounts SCIM in the realm | `scim/services/src/main/java/org/keycloak/scim/services/ScimRealmResourceFactory.java` | default | capillary | done |

## Realm resource extensions

| ID | Provider | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-EXT-01 | Device endpoint | `/realms/{realm}/device` | `services/src/main/java/org/keycloak/protocol/oidc/grants/device/endpoints/DeviceEndpointFactory.java` | default | vein | done |
| PRV-EXT-02 | AuthZEN | `/realms/{realm}/authzen` | `authzen/services/src/main/java/org/keycloak/authorization/authzen/AuthZenRealmResourceProviderFactory.java` | experimental | vein | done |
| PRV-EXT-03 | Admin UI helpers. See `HTTP-UI` for each operation. | `/admin/realms/{realm}/ui-ext` | `rest/admin-ui-ext/src/main/java/org/keycloak/admin/ui/rest/AdminExtProvider.java` | default | serum | done |
| PRV-EXT-04 | Cache clearing | Four endpoints: realm, user, key and CRL cache | `model/storage-services/src/main/java/org/keycloak/services/resources/admin/ClearRealmCacheRealmAdminProvider.java`, `model/storage-services/src/main/java/org/keycloak/services/resources/admin/ClearUserCacheRealmAdminProvider.java`, `model/storage-services/src/main/java/org/keycloak/services/resources/admin/ClearKeysCacheRealmAdminProvider.java`, `model/storage-services/src/main/java/org/keycloak/services/resources/admin/ClearCrlCacheRealmAdminProvider.java` | default | serum | done |
| PRV-EXT-05 | Federation tools | Test the LDAP connection, read LDAP capabilities, synchronize | `federation/ldap/src/main/java/org/keycloak/services/resources/admin/TestLdapConnectionRealmAdminProvider.java`, `federation/ldap/src/main/java/org/keycloak/services/resources/admin/LdapServerCapabilitiesRealmAdminProvider.java`, `model/storage-services/src/main/java/org/keycloak/services/resources/admin/UserStorageProviderRealmAdminProvider.java` | default | serum | done |
| PRV-EXT-06 | Docker protocol | Login protocol `docker-v2` | `services/src/main/java/org/keycloak/protocol/docker/DockerAuthV2ProtocolFactory.java` | disabled | capillary | done |

## Script providers

These come from JAR files with `META-INF/keycloak-scripts.json`, so no service file lists them. They need the feature `scripts`. See [conflicts.md](conflicts.md), CONF-08.

| ID | Provider | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-SCRIPT-01 | Script authenticator, `script-{file}` | Hemlock does not run JavaScript during login (CONF-08). | `services/src/main/java/org/keycloak/authentication/authenticators/browser/DeployedScriptAuthenticatorFactory.java`, `services/src/main/java/org/keycloak/authentication/authenticators/browser/ScriptBasedAuthenticatorFactory.java` | preview | antigen | n/a |
| PRV-SCRIPT-02 | Script OIDC mapper, `script-{file}` | Hemlock does not run JavaScript to produce claims (CONF-08). | `services/src/main/java/org/keycloak/protocol/oidc/mappers/DeployedScriptOIDCProtocolMapper.java`, `services/src/main/java/org/keycloak/protocol/oidc/mappers/ScriptBasedOIDCProtocolMapper.java` | preview | vein | n/a |
| PRV-SCRIPT-03 | Script SAML mapper, `script-{file}` | Hemlock does not run JavaScript to produce attributes (CONF-08). | `services/src/main/java/org/keycloak/protocol/saml/mappers/DeployedScriptSAMLProtocolMapper.java`, `services/src/main/java/org/keycloak/protocol/saml/mappers/ScriptBasedMapper.java` | preview | artery | n/a |
| PRV-SCRIPT-04 | Script policy, `script-{file}` | Hemlock does not run JavaScript to decide access (CONF-08). | `authz/policy/common/src/main/java/org/keycloak/authorization/policy/provider/js/DeployedScriptPolicyFactory.java` | preview | lymph | n/a |

## Storage

All state goes in SQLite or PostgreSQL. Keycloak has 75 JPA entities; run `grep -rl '^@Entity' --include=*.java model/jpa/src/main` for the list.

| ID | Store | Holds | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-STORE-01 | Realms | Realm settings, attributes, default groups and scopes | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaRealmProviderFactory.java`, `model/jpa/src/main/java/org/keycloak/models/jpa/entities/RealmEntity.java` | default | marrow | done |
| PRV-STORE-02 | Clients | Clients, attributes, redirect URIs, scope mappings | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaClientProviderFactory.java` | default | marrow | done |
| PRV-STORE-03 | Client scopes | Scopes and their mappers | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaClientScopeProviderFactory.java` | default | marrow | done |
| PRV-STORE-04 | Roles | Roles and composites | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaRoleProviderFactory.java` | default | marrow | done |
| PRV-STORE-05 | Groups | Group tree and role mappings | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaGroupProviderFactory.java` | default | marrow | done |
| PRV-STORE-06 | Users | Users, attributes, credentials, consents, links | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaUserProviderFactory.java` | default | marrow | done |
| PRV-STORE-07 | Federated users | Local data of users from other sources | `model/jpa/src/main/java/org/keycloak/storage/jpa/JpaUserFederatedStorageProviderFactory.java` | default | marrow | done |
| PRV-STORE-08 | Identity providers | Providers and mappers | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaIdentityProviderStorageProviderFactory.java` | default | marrow | done |
| PRV-STORE-09 | Organizations | Organizations, domains, invitations | `model/jpa/src/main/java/org/keycloak/organization/jpa/JpaOrganizationProviderFactory.java` | default | marrow | done |
| PRV-STORE-10 | Authorization | Resource servers, resources, scopes, policies, tickets | `model/jpa/src/main/java/org/keycloak/authorization/jpa/store/JPAAuthorizationStoreFactory.java` | default | marrow | done |
| PRV-STORE-11 | User sessions | Online and offline sessions | `model/jpa/src/main/java/org/keycloak/models/jpa/session/JpaUserSessionPersisterProviderFactory.java` | default | marrow | done |
| PRV-STORE-12 | Authentication sessions | Running logins; Keycloak keeps them in Infinispan | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanAuthenticationSessionProviderFactory.java` | default | marrow | done |
| PRV-STORE-13 | Single-use objects | Codes, action tokens, PAR, `jti` values | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanSingleUseObjectProviderFactory.java` | default | marrow | done |
| PRV-STORE-14 | Revoked tokens | Revocations until the tokens expire | `model/jpa/src/main/java/org/keycloak/models/jpa/session/JpaRevokedTokensPersisterProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanRevokedTokenProviderFactory.java` | default | marrow | done |
| PRV-STORE-15 | Login failures | Brute force counters | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanUserLoginFailureProviderFactory.java` | default | marrow | done |
| PRV-STORE-16 | Server configuration | Key and value pairs for the whole server | `model/jpa/src/main/java/org/keycloak/storage/configuration/jpa/JpaServerConfigStorageProviderFactory.java` | default | marrow | n/a |
| PRV-STORE-17 | Deployment state | Seed for resource version tags | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaDeploymentStateProviderFactory.java` | default | marrow | n/a |
| PRV-STORE-18 | Cluster events | Replicas read shared state from the database, so no JGroups clusters need to send each other events. | `model/jpa/src/main/java/org/keycloak/cluster/jpa/JpaClusterEventStoreProvider.java` | experimental | marrow | n/a |
| PRV-STORE-19 | Schema changes | Creates and upgrades the schema | `model/jpa/src/main/java/org/keycloak/connections/jpa/updater/liquibase/LiquibaseJpaUpdaterProviderFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/storage/database/liquibase/QuarkusJpaUpdaterProviderFactory.java` | default | marrow | done |
| PRV-STORE-20 | Database lock | One replica at a time changes the schema | `model/jpa/src/main/java/org/keycloak/connections/jpa/updater/liquibase/lock/LiquibaseDBLockProviderFactory.java` | default | marrow | done |
| PRV-STORE-21 | Database errors | Turns constraint errors into model errors | `model/jpa/src/main/java/org/keycloak/connections/jpa/JpaExceptionConverter.java` | default | marrow | done |

## Caches and clusters

Replicas are stateless, so most of these need no equivalent. The rows show what a client could notice.

| ID | Provider | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-CACHE-01 | Realm, user, authorization and organization cache | Model caches with changes sent to all replicas | `model/infinispan/src/main/java/org/keycloak/models/cache/infinispan/InfinispanCacheRealmProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/cache/infinispan/InfinispanUserCacheProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/cache/infinispan/authorization/InfinispanCacheStoreFactoryProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/cache/infinispan/organization/InfinispanOrganizationProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/cache/infinispan/idp/InfinispanIdentityProviderStorageProviderFactory.java` | default | plasma | done |
| PRV-CACHE-02 | Public key cache | Keys from `jwks_uri`, with a minimum time between requests | `model/infinispan/src/main/java/org/keycloak/keys/infinispan/InfinispanPublicKeyStorageProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/keys/infinispan/InfinispanCachePublicKeyProviderFactory.java` | default | graft | done |
| PRV-CACHE-03 | CRL cache | Downloaded revocation lists | `model/infinispan/src/main/java/org/keycloak/crl/infinispan/InfinispanCrlStorageProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/crl/infinispan/InfinispanCacheCrlProviderFactory.java` | default | antigen | done |
| PRV-CACHE-04 | Local cache | Small caches in one replica | `services/src/main/java/org/keycloak/cache/DefaultLocalCacheProviderFactory.java` | default | heart | n/a |
| PRV-CACHE-05 | Default lookup cache | Finds identity providers by issuer | `services/src/main/java/org/keycloak/cache/DefaultAlternativeLookupProviderFactory.java` | default | graft | done |
| PRV-CACHE-06 | Cluster tasks | Runs a task once in the cluster and sends messages | `model/infinispan/src/main/java/org/keycloak/cluster/infinispan/InfinispanClusterProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/cluster/infinispan/remote/RemoteInfinispanClusterProviderFactory.java` | default | marrow | done |
| PRV-CACHE-07 | Load balancer check | `/lb-check` for multi-site; see HTTP-MGMT | `model/infinispan/src/main/java/org/keycloak/connections/infinispan/remote/RemoteLoadBalancerCheckProviderFactory.java` | default | heart | done |
| PRV-CACHE-08 | Sticky session | Route suffix in `AUTH_SESSION_ID` | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanStickySessionEncoderProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/remote/RemoteStickySessionEncoderProviderFactory.java` | default | antigen | n/a |
| PRV-CACHE-09 | n/a: Infinispan and JGroups setup | Cache servers and node certificates; no Infinispan in Hemlock | `model/infinispan/src/main/java/org/keycloak/connections/infinispan/DefaultInfinispanConnectionProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/jgroups/certificates/DefaultJGroupsCertificateProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/spi/infinispan/impl/remote/DisabledCacheRemoteConfigProviderFactory.java` | default | marrow | n/a |
| PRV-CACHE-10 | n/a: Switch-off variant of the session store | Only for the volatile session feature | `model/storage-private/src/main/java/org/keycloak/models/session/DisabledUserSessionPersisterProvider.java` | deprecated | marrow | n/a |

## Client certificates

Each provider reads the certificate of the client from another place. See [conflicts.md](conflicts.md).

| ID | Provider id | Reads | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-X509-01 | `quarkus` | TLS connection. Waiting for Blood: in 0.0.30 its TLS server never asks for a certificate, and `tls.ServerPeer` has none. Use a gateway and one of the providers below | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/integration/web/VertxClientCertificateLookupFactory.java` | default | heart | missing |
| PRV-X509-02 | `default` | TLS connection, older variant. Waiting for Blood like PRV-X509-01 | `services/src/main/java/org/keycloak/services/x509/DefaultClientCertificateLookupFactory.java` | default | heart | missing |
| PRV-X509-03 | `haproxy` | Certificate and chain headers; the configuration must give the names | `services/src/main/java/org/keycloak/services/x509/HaProxySslClientCertificateLookupFactory.java` | default | heart | done |
| PRV-X509-04 | `apache` | As `haproxy`, but with the PEM form that Apache sends | `services/src/main/java/org/keycloak/services/x509/ApacheProxySslClientCertificateLookupFactory.java` | default | heart | done |
| PRV-X509-05 | `nginx` | `ssl-client-cert`, URL-encoded PEM; builds the chain from the trust store | `services/src/main/java/org/keycloak/services/x509/NginxProxySslClientCertificateLookupFactory.java` | default | heart | done |
| PRV-X509-06 | `traefik` | `X-Forwarded-Tls-Client-Cert` | `services/src/main/java/org/keycloak/services/x509/TraefikProxySslClientCertificateLookupFactory.java` | default | heart | done |
| PRV-X509-07 | `envoy` | `X-Forwarded-Client-Cert`; this is the Istio format | `services/src/main/java/org/keycloak/services/x509/EnvoyProxySslClientCertificateLookupFactory.java` | default | heart | done |
| PRV-X509-08 | `rfc9440` | `Client-Cert` and `Client-Cert-Chain` | `services/src/main/java/org/keycloak/services/x509/Rfc9440ClientCertificateLookupFactory.java` | default | heart | done |

## Server services

| ID | Service | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| PRV-SRV-01 | Host name | Front-end, back-end and admin URLs | `services/src/main/java/org/keycloak/url/HostnameV2ProviderFactory.java` | default | heart | done |
| PRV-SRV-02 | Cookies | See DEF-COOKIE | `services/src/main/java/org/keycloak/cookie/DefaultCookieProviderFactory.java` | default | heart | done |
| PRV-SRV-03 | Security headers | See DEF-HDR | `services/src/main/java/org/keycloak/headers/DefaultSecurityHeadersProviderFactory.java` | default | heart | done |
| PRV-SRV-04 | HTTP client | Outbound requests with proxy, pool, limits and tracing | `services/src/main/java/org/keycloak/connections/httpclient/DefaultHttpClientFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/httpclient/VertxHttpClientFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/tracing/OTelHttpClientFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/tracing/OTelVertxHttpClientFactory.java` | default | cannula | done |
| PRV-SRV-05 | Trust store | Extra CA certificates and host name rules. The certificates work, see CFG-TRUST-01. CFG-TRUST-03 says which rules Blood does not have | `services/src/main/java/org/keycloak/truststore/FileTruststoreProviderFactory.java` | default | cannula | partial |
| PRV-SRV-06 | Vault `file` | `${vault.key}` from files | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/vault/FilesPlainTextVaultProviderFactory.java` | default | spleen | done |
| PRV-SRV-07 | Vault `keystore` | `${vault.key}` from a secret key in a PKCS12 or JCEKS file. See `heart/src/vault_tests.blood` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/vault/FilesKeystoreVaultProviderFactory.java` | default | heart | done |
| PRV-SRV-08 | Timer | Repeating tasks; n/a: an internal interface of Java, and each scheduled job of Hemlock has its own row | `services/src/main/java/org/keycloak/timer/basic/BasicTimerProviderFactory.java` | default | heart | n/a |
| PRV-SRV-09 | Executors | Thread pools with names; n/a: Hemlock uses Blood worker threads | `services/src/main/java/org/keycloak/executors/DefaultExecutorsProviderFactory.java` | default | heart | n/a |
| PRV-SRV-10 | Tracing | OpenTelemetry spans | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/tracing/OTelTracingProviderFactory.java`, `server-spi-private/src/main/java/org/keycloak/tracing/NoopTracingProviderFactory.java` | default | pulse | done |
| PRV-SRV-11 | Update check | `update-compatibility` metadata: version, features, database, caches. Hemlock has no caches to agree about, and compares the number of the database schema | `services/src/main/java/org/keycloak/compatibility/KeycloakCompatibilityMetadataProvider.java`, `services/src/main/java/org/keycloak/compatibility/FeatureCompatibilityMetadataProvider.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/configuration/compatibility/DatabaseCompatibilityMetadataProvider.java`, `model/infinispan/src/main/java/org/keycloak/infinispan/compatibility/CachingEmbeddedMetadataProvider.java`, `model/infinispan/src/main/java/org/keycloak/infinispan/compatibility/CachingRemoteMetadataProvider.java`, `model/infinispan/src/main/java/org/keycloak/jgroups/certificates/JGroupsCertificatesMetadataProvider.java` | default | scalpel | done |
| PRV-SRV-12 | Crypto | Algorithms, certificates and PEM | `core/src/main/java/org/keycloak/crypto/Algorithm.java`, `crypto/default/src/main/java/org/keycloak/crypto/def/DefaultCryptoProvider.java` | default | clot | done |
| PRV-SRV-13 | Crypto, FIPS | Hemlock does not use Bouncy Castle or offer FIPS mode (CONF-18). | `crypto/fips1402/src/main/java/org/keycloak/crypto/fips/FIPS1402Provider.java` | disabled | clot | n/a |
| PRV-SRV-14 | Password policy | Joins the policies in AUTH-POLICY | `server-spi-private/src/main/java/org/keycloak/policy/DefaultPasswordPolicyManagerProviderFactory.java` | default | antigen | done |
| PRV-SRV-15 | Client policy manager | Joins conditions and executors; global and realm policies | `services/src/main/java/org/keycloak/services/clientpolicy/DefaultClientPolicyManagerFactory.java` | default | vein | done |
| PRV-SRV-16 | Supplied configurations | Authenticator configurations that a Java extension supplies | `services/src/main/java/org/keycloak/deployment/DefaultDeployedConfigurationsProviderFactory.java` | default | antigen | n/a |
| PRV-SRV-17 | Realm manager | Realm creation for other providers | `services/src/main/java/org/keycloak/services/managers/RealmManagerProviderFactory.java` | default | plasma | done |
| PRV-SRV-18 | Component factory | Keeps component instances | `services/src/main/java/org/keycloak/services/DefaultComponentFactoryProviderFactory.java` | default | plasma | n/a |
| PRV-SRV-19 | Login pages | Templates, messages and theme choice; see PAGE rows | `services/src/main/java/org/keycloak/forms/login/freemarker/FreeMarkerLoginFormsProviderFactory.java`, `services/src/main/java/org/keycloak/theme/freemarker/DefaultFreeMarkerProviderFactory.java` | default | skin | done |
| PRV-SRV-20 | Email texts | See PAGE-MAIL | `services/src/main/java/org/keycloak/email/freemarker/FreeMarkerEmailTemplateProviderFactory.java` | default | skin | done |
| PRV-SRV-21 | Theme sources | Class path, folder and JAR. There is one theme, see CONF-10 in [decisions.md](decisions.md) | `services/src/main/java/org/keycloak/theme/JarThemeProviderFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/themes/QuarkusJarThemeProviderFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/themes/QuarkusFolderThemeProviderFactory.java` | default | skin | n/a |
| PRV-SRV-22 | Theme choice | Theme of the client, then of the realm, then the default. There is one theme, so `loginTheme` and `login_theme` are kept and change nothing | `services/src/main/java/org/keycloak/theme/DefaultThemeSelectorProviderFactory.java` | default | skin | n/a |
| PRV-SRV-23 | Locale | `ui_locales`, cookie, user attribute, `Accept-Language` | `services/src/main/java/org/keycloak/locale/DefaultLocaleSelectorProviderFactory.java`, `services/src/main/java/org/keycloak/locale/DefaultLocaleUpdaterProviderFactory.java` | default | skin | done |
| PRV-SRV-24 | Account resource | Serves the account console | `services/src/main/java/org/keycloak/services/resources/account/AccountConsoleFactory.java` | default | skin | done |
| PRV-SRV-25 | Admin API v2 checks | `serum/src/client_v2_validation.blood` checks flows, roles, authentication, managed fields, redirects, origins and SAML canonicalisation. See the `client admin v2` comparison. | `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ClientSecretNotBlankValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ConfidentialFlowsRequireAuthValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/RedirectFlowsRequireUrisValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ServerManagedFieldUnmodifiedValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ServiceAccountRolesRequireFlowValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ValidAuthMethodValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ValidCanonicalizationMethodValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ValidRedirectUrisValidator.java`, `rest/admin-v2/services/src/main/java/org/keycloak/representations/admin/v2/validators/ValidWebOriginValidator.java` | preview | serum | done |
| PRV-SRV-26 | Provider JAR loading | Loads Java extensions from `providers/` | `services/src/main/java/org/keycloak/provider/DefaultProviderLoaderFactory.java`, `services/src/main/java/org/keycloak/provider/FileSystemProviderLoaderFactory.java` | default | heart | n/a |
| PRV-SRV-27 | Authorization provider | Joins the policy types, the store and the evaluator | `services/src/main/java/org/keycloak/authorization/DefaultAuthorizationProviderFactory.java` | default | lymph | done |

## Extension points

Keycloak lets Java code replace or add providers for each of these. See [conflicts.md](conflicts.md).

| ID | Module | Count | Extension points | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| PRV-SPI-01 | `federation/ldap` | 1 | `LDAPStorageMapperSpi` | `federation/ldap/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-02 | `model/infinispan` | 5 | `InfinispanConnectionSpi`, `CacheRemoteConfigProviderSpi`, `JGroupsCertificateProviderSpi`, `CacheEmbeddedConfigProviderSpi`, `InfinispanTransactionSpi` | `model/infinispan/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-03 | `model/jpa` | 4 | `JpaConnectionSpi`, `JpaUpdaterSpi`, `LiquibaseConnectionSpi`, `JpaEntitySpi` | `model/jpa/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-04 | `model/storage-private` | 11 | `CacheUserProviderSpi`, `CacheRealmProviderSpi`, `CachePublicKeyProviderSpi`, `CacheCrlProviderSpi`, `DBLockSpi`, `ClientStorageProviderSpi`, `GroupStorageProviderSpi`, `ClientScopeStorageProviderSpi`, `UserSessionPersisterSpi`, `RevokedTokenPersisterSpi`, `ClusterSpi` | `model/storage-private/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-05 | `model/storage` | 3 | `UserStorageProviderSpi`, `UserFederatedStorageProviderSpi`, `ServerConfigurationStorageProviderSpi` | `model/storage/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-06 | `scim/core` | 1 | `ScimResourceTypeSpi` | `scim/core/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-07 | `server-spi-private` | 102 | `ClientTypeManagerSpi`, `ClientTypeSpi`, `ComponentFactorySpi`, `ExceptionConverterSpi`, `ClientSpi`, `ClientScopeSpi`, `GroupSpi`, `IdentityProviderStorageSpi`, `RealmSpi`, `RoleSpi`, `DeploymentStateSpi`, `OAuth2DeviceUserCodeSpi`, `SingleUseObjectSpi`, `UserSessionSpi`, `UserLoginFailureSpi`, `UserSpi`, `MigrationSpi`, `EventListenerSpi`, `EventStoreSpi`, `ExportSpi`, `ImportSpi`, `TimerSpi`, `ScriptingSpi`, `BruteForceProtectorSpi`, `AccountResourceSpi`, `RealmResourceSPI`, `UiPageSpi`, `UiTabSpi`, `AuthenticationSessionSpi`, `StickySessionEncoderSpi`, `ClientInstallationSpi`, `LoginProtocolSpi`, `ProtocolMapperSpi`, `IdentityProviderSpi`, `IdentityProviderMapperSpi`, `SocialProviderSpi`, `LoginFormsSpi`, `EmailSenderSpi`, `EmailTemplateSpi`, `ExecutorsSpi`, `ThemeSpi`, `ThemeManagerSpi`, `TracingSpi`, `TruststoreSpi`, `HttpClientSpi`, `AuthenticatorSpi`, `ClientAuthenticatorSpi`, `RequiredActionSpi`, `FormAuthenticatorSpi`, `FormActionSpi`, `OTPApplicationSpi`, `PolicySpi`, `StoreFactorySpi`, `AuthorizationSpi`, `DeployedConfigurationsSpi`, `CachedStoreFactorySpi`, `TokenExchangeSpi`, `TokenIntrospectionSpi`, `OAuth2GrantTypeSpi`, `TokenVerifierSpi`, `ArtifactResolverSpi`, `PasswordPolicySpi`, `PasswordPolicyManagerSpi`, `TransactionManagerLookupSpi`, `PasswordHashSpi`, `CredentialSpi`, `PublicKeyStorageSpi`, `CrlStorageSpi`, `KeySpi`, `DatastoreSpi`, `RoleStorageProviderSpi`, `SignatureSpi`, `ClientSignatureVerifierSpi`, `HashSpi`, `VaultSpi`, `CekManagementSpi`, `ContentEncryptionSpi`, `ClientValidationSPI`, `ValidatorSPI`, `SecurityHeadersSpi`, `ClientPolicyConditionSpi`, `ClientPolicyExecutorSpi`, `ClientPolicyManagerSpi`, `CorsSpi`, `UserProfileSpi`, `DeviceRepresentationSpi`, `LoadBalancerCheckSpi`, `CookieSpi`, `OrganizationSpi`, `SecurityProfileSpi`, `MappedDiagnosticContextSpi`, `WorkflowConditionSpi`, `WorkflowEventSpi`, `WorkflowStateSpi`, `WorkflowStepSpi`, `WorkflowSpi`, `AuthorizationDetailsProcessorSpi`, `AuthorizationRequestParserSpi`, `ParameterizedScopeTypeSpi`, `AlternativeLookupSPI`, `LocalCacheSPI`, `RevokedTokenSpi` | `server-spi-private/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-08 | `server-spi` | 5 | `LocaleSelectorSPI`, `LocaleUpdaterSPI`, `ThemeResourceSpi`, `ThemeSelectorSpi`, `HostnameSpi` | `server-spi/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-09 | `services` | 27 | `ClientDescriptionConverterSpi`, `WellKnownSpi`, `ClientRegistrationSpi`, `ClientRegistrationPolicySpi`, `RealmManagerSpi`, `ActionTokenHandlerSpi`, `X509ClientCertificateLookupSpi`, `OIDCExtSPI`, `SamlAuthenticationPreprocessorSpi`, `ResourceEncodingSpi`, `TokenContextEncoderSpi`, `AuthenticationChannelSpi`, `CIBALoginUserResolverSpi`, `RefreshTokenSpi`, `AdminRealmResourceSpi`, `FreeMarkerSPI`, `CredentialBuilderSpi`, `CredentialOfferStorageSpi`, `CredentialOfferProviderSpi`, `PreAuthCodeHandlerSpi`, `ProofValidatorSpi`, `CredentialSignerSpi`, `CNonceHandlerSpi`, `AuthorizationEndpointCheckSpi`, `AuthorizationDetailsProcessorSpi`, `ClientIdMetadataDocumentProviderSpi`, `TokenInterceptorSpi` | `services/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-10 | `ssf/core` | 1 | `SsfEventSpi` | `ssf/core/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |
| PRV-SPI-11 | `ssf/transmitter` | 1 | `SsfTransmitterSpi` | `ssf/transmitter/src/main/resources/META-INF/services/org.keycloak.provider.Spi` | default | heart | n/a |

## Count

This command lists every entry of every service file that is not for tests. Run it in the root of the Keycloak source tree:

```sh
find . -path '*/META-INF/services/*' -not -path '*/test*' -not -path '*/target/*' -type f \
  -exec grep -HvE '^[[:space:]]*(#|$)' {} + | wc -l
```

It prints 853. 820 of these entries have a row in one of the files, by class name. The others are below.

| Entries without a row | Reason |
|---|---|
| `KeycloakSamlExtension`, `KeycloakHttpServerAuthenticationMechanismFactory`, `PropertiesBasedRoleMapper`, `WildFlyElytronProvider` | SAML adapters for Java application servers, not part of the server |
| `AuthzClientCryptoProvider`, `ClientIdAndSecretCredentialsProvider`, `JWTClientCredentialsProvider`, `JWTClientSecretCredentialsProvider` | Java client libraries |
| `Jackson2JsonMapper`, `Jackson3JsonMapper`, `Jackson2RawJsonValueSupport`, `Jackson3RawJsonValueSupport`, `ResteasyClientClassicProvider3` | JSON and HTTP parts of the Java admin client |
| `CreateTableAsSelectGuard`, `CustomCreateIndexChange`, `CustomInsertLockRecordGenerator`, `CustomLockDatabaseChangeLogGenerator`, `DefaultLiquibaseConnectionProvider`, `QuarkusLiquibaseConnectionProvider`, `DummyLockService`, `MySQL8VarcharType`, `MySQLCustomChangeLogHistoryService`, `UpdatedMariaDBDatabase`, `UpdatedMySqlDatabase`, both `KeycloakLogService` | Liquibase details; `marrow` has its own migrations (PRV-STORE) |
| `JBossJtaTransactionManagerLookup`, `QuarkusJtaTransactionManagerLookup`, `FastServiceLocator`, `ConfigBuilderCustomizer`, `KeycloakConfigSourceProvider` | Quarkus and JTA start-up code |
| `JpaClusterEventStoreProviderFactory` | A row in PRV-STORE names its provider class; the source tree has no file with the factory's name |
| `BaseOperatorTest` | A test class in the operator module |

## Outside the server

These parts of the Keycloak repository are libraries for applications. Existing applications keep using Keycloak's own releases of them, so Hemlock does not rebuild them: `adapters`, `authz/client`, `integration` without `client-cli`, `js/libs/keycloak-admin-client`, `scim/client`, `util`, `test-framework`, `tests` and `testsuite`. They are good test clients for Hemlock.
