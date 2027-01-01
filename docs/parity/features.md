# Features

Every entry of the `Profile.Feature` enum. A feature gates code, endpoints, providers or options, so other files name it in their level column.

How Keycloak decides what is on:

- `features` takes unversioned names (`token-exchange`) or versioned names (`token-exchange-standard:v2`). `feature-<name>` takes `enabled`, `disabled` or a version such as `v2` and wins over both lists.
- `DEFAULT` features are on. `features=preview` also turns on `PREVIEW` features. You can turn on individual features by name.
- Two versions of one feature cannot run together. If no version is named, the highest `DEFAULT` version wins.
- A versioned name in `features-disabled` is an error. So is a feature whose dependency is off.
- `GET /admin/serverinfo` lists all features with name, label, type, dependencies and whether they are on. The `admin features` comparison checks this list and the active profile.
- If `HEMLOCK_FEATURES` selects features that Hemlock does not support, startup stops and lists their names and versions. To use the preview profile, set `HEMLOCK_FEATURES=preview` and `HEMLOCK_FEATURES_DISABLED=scripts,http-optimized-serializers`.
- The `legacy exchange` comparison covers FEAT-17 with a UserInfo and JWKS provider, client and provider permissions, impersonation and SAML assertions.
- The `wallet presentation` and `client attestation` comparisons cover FEAT-51 and FEAT-29. `scripts/admin-attestation-browser.sh --off` checks the default console and wallet routes. `heart/src/cost_tests.blood` compares the database round trips for sign-in and refresh with both switches off and on.

"Update" says if a running cluster can change the feature with a rolling update.
A change to `client-admin-api:v2` permits a rolling update. Wait until every node has it on before using v2. Stop sending v2 requests before switching it off. Both versions use the same clients.

| ID | Key | Enum entry | Label | Type | Version | Default | Depends on | Update | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| FEAT-01 | `authorization:v1` | `AUTHORIZATION` | Authorization Service. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | lymph | done |
| FEAT-02 | `authzen:v1` | `AUTHZEN` | OpenID AuthZen Authorization. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | vein | done |
| FEAT-03 | `account-api:v1` | `ACCOUNT_API` | Account Management REST API. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-04 | `account:v3` | `ACCOUNT_V3` | Account Console version 3. `scripts/account-browser.sh` | DEFAULT | 3 | on | `account-api` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | skin | done |
| FEAT-05 | `admin-fine-grained-authz:v1` | `ADMIN_FINE_GRAINED_AUTHZ` | Fine-Grained Admin Permissions. | DEPRECATED | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | lymph | done |
| FEAT-06 | `admin-fine-grained-authz:v2` | `ADMIN_FINE_GRAINED_AUTHZ_V2` | Fine-Grained Admin Permissions version 2. | DEFAULT | 2 | on | `authorization` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | lymph | done |
| FEAT-07 | `admin-api:v1` | `ADMIN_API` | Admin API. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | serum | done |
| FEAT-08 | `client-admin-api:v2` | `CLIENT_ADMIN_API_V2` | Client Admin API v2. Assay `client admin v2`. | PREVIEW | 2 | off; on with `features=preview` | `admin-api` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | serum | done |
| FEAT-09 | `admin:v2` | `ADMIN_V2` | New Admin Console. | DEFAULT | 2 | on | `admin-api` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | skin | done |
| FEAT-10 | `login:v2` | `LOGIN_V2` | New Login Theme. | DEFAULT | 2 | on |  | rolling, but not between versions | `common/src/main/java/org/keycloak/common/Profile.java` | default | skin | done |
| FEAT-11 | `login:v1` | `LOGIN_V1` | Legacy Login Theme. There is one theme. | DEPRECATED | 1 | off |  | rolling, but not between versions | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | skin | n/a |
| FEAT-12 | `quick-theme:v1` | `QUICK_THEME` | Hemlock has one theme and no theme editor (CONF-10). | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | skin | n/a |
| FEAT-13 | `docker:v1` | `DOCKER` | Docker Registry protocol. | DISABLED_BY_DEFAULT | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | disabled | capillary | done |
| FEAT-14 | `impersonation:v1` | `IMPERSONATION` | Ability for admins to impersonate users. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | serum | done |
| FEAT-15 | `scripts:v1` | `SCRIPTS` | Hemlock does not run server-side JavaScript (CONF-08). | PREVIEW | 1 | off; on with `features=preview` |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | lymph | n/a |
| FEAT-16 | `parameterized-scopes:v1` | `PARAMETERIZED_SCOPES` | Parameterized OAuth 2.0 client scopes. | PREVIEW | 1 | off; on with `features=preview` |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | vein | done |
| FEAT-17 | `token-exchange:v1` | `TOKEN_EXCHANGE` | Token Exchange Service. Legacy version 1. | PREVIEW | 1 | off; on with `features=preview` |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | vein | done |
| FEAT-18 | `token-exchange-standard:v2` | `TOKEN_EXCHANGE_STANDARD_V2` | Standard Token Exchange version 2. | DEFAULT | 2 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-19 | `token-exchange-delegation:v1` | `TOKEN_EXCHANGE_DELEGATION` | Token Exchange Delegation. | PREVIEW | 1 | off; on with `features=preview` | `parameterized-scopes`, `token-exchange-standard-v2` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | vein | done |
| FEAT-20 | `jwt-authorization-grant:v1` | `JWT_AUTHORIZATION_GRANT` | JWT Profile for Oauth 2.0 Authorization Grant. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-21 | `web-authn:v1` | `WEB_AUTHN` | W3C Web Authentication (WebAuthn). | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | antigen | done |
| FEAT-22 | `client-policies:v1` | `CLIENT_POLICIES` | Client configuration policies. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-23 | `ciba:v1` | `CIBA` | OpenID Connect Client Initiated Backchannel Authentication (CIBA). | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-24 | `par:v1` | `PAR` | OAuth 2.0 Pushed Authorization Requests (PAR). | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-25 | `client-secret-rotation:v1` | `CLIENT_SECRET_ROTATION` | Client Secret Rotation. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-26 | `step-up-authentication:v1` | `STEP_UP_AUTHENTICATION` | Step-up Authentication. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | antigen | done |
| FEAT-27 | `step-up-authentication-saml:v1` | `STEP_UP_AUTHENTICATION_SAML` | Step-up Authentication Saml. | DEFAULT | 1 | on | `step-up-authentication` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-28 | `client-auth-federated:v1` | `CLIENT_AUTH_FEDERATED` | Authenticates client based on assertions issued by identity provider. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-29 | `client-auth-abca:v1` | `CLIENT_AUTH_ABCA` | Attestation-Based Client Authentication. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | vein | done |
| FEAT-30 | `spiffe:v1` | `SPIFFE` | SPIFFE trust relationship provider. | PREVIEW | 1 | off; on with `features=preview` |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | graft | done |
| FEAT-31 | `kubernetes-service-accounts:v1` | `KUBERNETES_SERVICE_ACCOUNTS` | Kubernetes service accounts trust relationship provider. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | graft | done |
| FEAT-32 | `kerberos:v1` | `KERBEROS` | Kerberos. | DEFAULT | 1 | on if the Java runtime has Kerberos, and always on in Hemlock |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | graft | done |
| FEAT-33 | `recovery-codes:v1` | `RECOVERY_CODES` | Recovery codes. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | antigen | done |
| FEAT-34 | `update-email:v1` | `UPDATE_EMAIL` | Update Email Action. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | antigen | done |
| FEAT-35 | `fips:v1` | `FIPS` | Hemlock has no FIPS provider (CONF-18). | DISABLED_BY_DEFAULT | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | disabled | clot | n/a |
| FEAT-36 | `dpop:v1` | `DPOP` | OAuth 2.0 Demonstrating Proof-of-Possession at the Application Layer. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-37 | `device-flow:v1` | `DEVICE_FLOW` | OAuth 2.0 Device Authorization Grant. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | vein | done |
| FEAT-38 | `transient-users:v1` | `TRANSIENT_USERS` | Brokered users live in their session. Login, mapper grants, consent, token renewal, offline access, token exchange, authorization services, the account API, logout and admin reads by ID work. An administrator can end the session and revoke consents. Only the provider changes who a guest is. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | graft | done |
| FEAT-39 | `login-failures:v1` | `LOGIN_FAILURES_V1` | In-memory login failures. They are in the database, as with `login-failures:v2`. | DEPRECATED | 1 | off |  | full stop | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | marrow | n/a |
| FEAT-40 | `login-failures:v2` | `LOGIN_FAILURES_V2` | Persistent login failures. | DEFAULT | 2 | on |  | full stop | `common/src/main/java/org/keycloak/common/Profile.java` | default | marrow | done |
| FEAT-41 | `multi-site:v1` | `MULTI_SITE` | Multi-site support. It connects two sites through an external Infinispan, and Hemlock has none. | DEPRECATED | 1 | off |  | full stop | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | marrow | n/a |
| FEAT-42 | `stateless:v1` | `STATELESS` | `marrow` always shares authentication sessions, single-use values and login failures through the database. The switch exposes `/lb-check`. See `marrow/src/runtime_tests.blood` and `heart/src/circulation_tests.blood`. | DISABLED_BY_DEFAULT | 1 | off | `login-failures-v2` | full stop | `common/src/main/java/org/keycloak/common/Profile.java` | disabled | marrow | done |
| FEAT-43 | `clusterless:v1` | `CLUSTERLESS` | Replicas share the database, not an external Infinispan cluster (CONF-21). | EXPERIMENTAL | 1 | off |  | full stop | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | marrow | n/a |
| FEAT-44 | `client-types:v1` | `CLIENT_TYPES` | Client Types. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | serum | done |
| FEAT-45 | `hostname:v2` | `HOSTNAME_V2` | Hostname Options V2. | DEFAULT | 2 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | heart | done |
| FEAT-46 | `persistent-user-sessions:v1` | `PERSISTENT_USER_SESSIONS` | Persistent online user sessions across restarts and upgrades. | DEFAULT | 1 | on |  | full stop | `common/src/main/java/org/keycloak/common/Profile.java` | default | marrow | done |
| FEAT-47 | `oid4vc-vci:v1` | `OID4VC_VCI` | Support for the OID4VCI protocol as part of OID4VC.. | PREVIEW | 1 | off; on with `features=preview` |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | capillary | done |
| FEAT-48 | `oid4vc-vci-preauth-code:v1` | `OID4VC_VCI_PREAUTH_CODE` | Support for credential offers with `pre-authorized_code` grant.. | EXPERIMENTAL | 1 | off | `oid4vc-vci` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | capillary | done |
| FEAT-49 | `oid4vc-vci-rest-credential-offer:v1` | `OID4VC_VCI_REST_CREDENTIAL_OFFER` | Support for the REST endpoint to create credential offers.. | EXPERIMENTAL | 1 | off | `oid4vc-vci` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | capillary | done |
| FEAT-50 | `oid4vc-mdoc:v1` | `OID4VC_MDOC` | Support for OID4VC `mso_mdoc` credential type.. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | capillary | done |
| FEAT-51 | `oid4vc-vp:v1` | `OID4VC_VP` | Support for the OID4VP protocol as part of OID4VC.. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | graft | done |
| FEAT-52 | `opentelemetry:v1` | `OPENTELEMETRY` | OpenTelemetry support. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | pulse | done |
| FEAT-53 | `opentelemetry-logs:v1` | `OPENTELEMETRY_LOGS` | OpenTelemetry Logs support. | PREVIEW | 1 | off; on with `features=preview` | `opentelemetry` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | pulse | done |
| FEAT-54 | `opentelemetry-metrics:v1` | `OPENTELEMETRY_METRICS` | Micrometer to OpenTelemetry bridge support for metrics. | EXPERIMENTAL | 1 | off | `opentelemetry` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | pulse | done |
| FEAT-55 | `declarative-ui:v1` | `DECLARATIVE_UI` | Java extensions supply these pages and tabs, and Hemlock cannot load them (CONF-09). | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | skin | n/a |
| FEAT-56 | `organization:v1` | `ORGANIZATION` | Organization support within realms. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | plasma | done |
| FEAT-57 | `passkeys:v1` | `PASSKEYS` | Passkeys. | DEFAULT | 1 | on | `web-authn` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | antigen | done |
| FEAT-58 | `passkeys-conditional-ui-authenticator:v1` | `PASSKEYS_CONDITIONAL_UI_AUTHENTICATOR` | Passkeys conditional UI authenticator. | DEPRECATED | 1 | off | `passkeys` | rolling, but not between versions | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | antigen | done |
| FEAT-59 | `user-event-metrics:v1` | `USER_EVENT_METRICS` | Collect metrics based on user events. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | pulse | done |
| FEAT-60 | `ldap-metrics:v1` | `LDAP_METRICS` | Collect metrics based on LDAP interactions. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | graft | done |
| FEAT-61 | `ipa-tuura-federation:v1` | `IPA_TUURA_FEDERATION` | Users behind an IPA-Tuura bridge, see FED-UST-04. Tested with a bridge of our own, not with a real one. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | graft | done |
| FEAT-62 | `logout-all-sessions:v1` | `LOGOUT_ALL_SESSIONS_V1` | Logout all sessions logs out only regular sessions. | DEPRECATED | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | antigen | done |
| FEAT-63 | `rolling-updates:v1` | `ROLLING_UPDATES_V1` | Rolling Updates. | DEPRECATED | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | scalpel | done |
| FEAT-64 | `rolling-updates:v2` | `ROLLING_UPDATES_V2` | Rolling Updates for patch releases. | DEFAULT | 2 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | scalpel | done |
| FEAT-65 | `workflows:v1` | `WORKFLOWS` | Workflows. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | plasma | done |
| FEAT-66 | `log-mdc:v1` | `LOG_MDC` | Mapped Diagnostic Context (MDC) information in logs. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | pulse | done |
| FEAT-67 | `db-tidb:v1` | `DB_TIDB` | Only SQLite and PostgreSQL 19 can store Hemlock's data (CONF-19). | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | marrow | n/a |
| FEAT-68 | `ssf:v1` | `SSF` | Shared Signals Framework. `shared signals` compares discovery with the feature on and off. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | aorta | done |
| FEAT-69 | `http-client:v1` | `HTTP_CLIENT` | Apache-based outbound HTTP client. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | cannula | done |
| FEAT-70 | `http-client:v2` | `HTTP_CLIENT_V2` | `VertxHttpClientFactory` swaps Apache for Vert.x with the same settings, but all outbound calls here use `cannula`. | EXPERIMENTAL | 2 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | heart | n/a |
| FEAT-71 | `http-optimized-serializers:v1` | `HTTP_OPTIMIZED_SERIALIZERS` | `HttpPropertyMappers` enables reflection-free Jackson serializers for Java classes in Quarkus. Blood uses neither Jackson nor Java reflection. | PREVIEW | 1 | off; on with `features=preview` |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | preview | heart | n/a |
| FEAT-72 | `openapi:v1` | `OPENAPI` | OpenAPI specification served at runtime. In Hemlock it covers all endpoints, so it works without `client-admin-api-v2`. | EXPERIMENTAL | 1 | off | `client-admin-api-v2` | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | heart | done |
| FEAT-73 | `cimd:v1` | `CIMD` | OAuth Client ID Metadata Document. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | vein | done |
| FEAT-74 | `identity-assertion-jwt:v1` | `IDENTITY_ASSERTION_JWT` | Identity Assertion JWT. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | vein | done |
| FEAT-75 | `instagram-broker:v1` | `INSTAGRAM_BROKER` | Instagram Identity Broker. | DEPRECATED | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | graft | done |
| FEAT-76 | `twitter-broker:v1` | `TWITTER_BROKER` | Twitter Identity Broker. Also marked deprecated. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | graft | done |
| FEAT-77 | `scim-api:v1` | `SCIM_API` | Exposes a SCIM API for managing realm resources on a per-realm basis. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | default | capillary | done |
| FEAT-78 | `resource-indicators:v1` | `RESOURCE_INDICATORS` | Resource Indicators for OAuth 2.0. | EXPERIMENTAL | 1 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | experimental | vein | done |
| FEAT-79 | `identity-brokering-api:v1` | `IDENTITY_BROKERING_API_V1` | Identity Brokering API V1. Also marked deprecated. | DEFAULT | 1 | on |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | deprecated | graft | done |
| FEAT-80 | `identity-brokering-api:v2` | `IDENTITY_BROKERING_API_V2` | Identity Brokering API V2. | DISABLED_BY_DEFAULT | 2 | off |  | rolling | `common/src/main/java/org/keycloak/common/Profile.java` | disabled | graft | done |

## Count

```sh
sed -n '/public enum Feature {/,/private final Type type/p' \
  common/src/main/java/org/keycloak/common/Profile.java | grep -cE '^ +[A-Z0-9_]+\("'
grep -c '^| FEAT-' features.md
```

Both print 80. By type: 38 `DEFAULT`, 9 `PREVIEW`, 21 `EXPERIMENTAL`, 8 `DEPRECATED` and 4 `DISABLED_BY_DEFAULT`. No entry uses `PREVIEW_DISABLED_BY_DEFAULT`. `TWITTER_BROKER` and `IDENTITY_BROKERING_API_V1` have type `DEFAULT` and a separate deprecated flag, so their level here is `deprecated`.
