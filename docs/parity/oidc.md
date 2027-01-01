# OpenID Connect and OAuth 2.0

The endpoints are in [http-endpoints.md](http-endpoints.md), group HTTP-OIDC. This file lists what goes through them. All names here are on the wire or in realm JSON.

## Grant types


| ID | `grant_type` | Does | Client switch | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| OIDC-GRANT-01 | `authorization_code` | Exchange a code; checks PKCE, redirect URI, DPoP key and certificate binding; a reused code ends the session | `standardFlowEnabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/AuthorizationCodeGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-02 | `client_credentials` | Token for the client's service account user; no refresh token by default | `serviceAccountsEnabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/ClientCredentialsGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-03 | `urn:ietf:params:oauth:grant-type:uma-ticket` | Requesting party token from a UMA ticket or a list of permissions; `response_mode` `decision` or `permissions` | authorization services | `services/src/main/java/org/keycloak/protocol/oidc/grants/PermissionGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-04 | `refresh_token` | New tokens; optional rotation with a reuse limit; offline sessions | always | `services/src/main/java/org/keycloak/protocol/oidc/grants/RefreshTokenGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-05 | `password` | Direct grant; runs the direct grant flow | `directAccessGrantsEnabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/ResourceOwnerPasswordCredentialsGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-06 | `urn:ietf:params:oauth:grant-type:token-exchange` | Token exchange; see the providers below | `standard.token.exchange.enabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/TokenExchangeGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-07 | `urn:openid:params:grant-type:ciba` | Poll for the result of a CIBA request | `oidc.ciba.grant.enabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/CibaGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-08 | `urn:ietf:params:oauth:grant-type:device_code` | Poll for the result of a device request | `oauth2.device.authorization.grant.enabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/device/DeviceGrantTypeFactory.java` | default | vein | done |
| OIDC-GRANT-09 | `urn:ietf:params:oauth:grant-type:pre-authorized_code` | Token for an OID4VCI credential offer | feature `oid4vc-vci-preauth-code` | `services/src/main/java/org/keycloak/protocol/oidc/grants/PreAuthorizedCodeGrantTypeFactory.java` | experimental | capillary | done |
| OIDC-GRANT-10 | `urn:ietf:params:oauth:grant-type:jwt-bearer` | Token for an assertion from a trusted issuer (RFC 7523); also the identity assertion JWT profile | `oauth2.jwt.authorization.grant.enabled` | `services/src/main/java/org/keycloak/protocol/oidc/grants/JWTAuthorizationGrantTypeFactory.java` | default | vein | done |

The implicit flow has no grant type. It is a response type with the client switch `implicitFlowEnabled`.


| ID | Token exchange provider | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-TX-01 | `standard` | RFC 8693, internal token to internal token: `subject_token`, `requested_token_type` (access, refresh or ID token), `audience`, `scope` | `services/src/main/java/org/keycloak/protocol/oidc/tokenexchange/StandardTokenExchangeProviderFactory.java` | default | vein | done |
| OIDC-TX-02 | `delegation` | Exchange with an `actor_token`; adds the `act` claim; uses the `user-delegation` and `client-delegation` scope types | `services/src/main/java/org/keycloak/protocol/oidc/tokenexchange/TokenExchangeDelegationProviderFactory.java` | preview | vein | done |
| OIDC-TX-03 | `default` (version 1) | Internal and external tokens, SAML assertions and impersonation; permissions come from fine-grained permissions v1 | `services/src/main/java/org/keycloak/protocol/oidc/tokenexchange/V1TokenExchangeProviderFactory.java` | preview | vein | done |

The `legacy exchange` comparison covers OIDC-TX-03, including expired subjects and transient and offline sessions. `legacy exchange into a directory` covers external tokens in a realm with a writable LDAP directory. `legacy exchange attaches offline clients` checks the session on SQLite and PostgreSQL.

In Keycloak 26.8.4, `PreAuthorizedCodeGrantType` checks a transaction code
only if the offer has one. `CredentialOfferState` exposes `getTxCode()` but
no setter, and `OID4VCIssuerEndpoint.createCredentialOffer` has no `tx_code`
parameter. An issuer cannot set a transaction code in this version.

## Client authentication


| ID | Provider id | Method | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| OIDC-CAUTH-01 | `client-secret` | `client_secret_basic`, `client_secret_post` | Secret in the header or the form; supports a rotated secret; `client.secret.authentication.allowed.method` limits the method | `services/src/main/java/org/keycloak/authentication/authenticators/client/ClientIdAndSecretAuthenticator.java` | default | vein | done |
| OIDC-CAUTH-02 | `client-jwt` | `private_key_jwt` | Assertion signed with the client's key from a certificate, JWKS or JWKS URL; single use of `jti`; audience is the issuer | `services/src/main/java/org/keycloak/authentication/authenticators/client/JWTClientAuthenticator.java` | default | vein | done |
| OIDC-CAUTH-03 | `client-secret-jwt` | `client_secret_jwt` | Assertion signed with HMAC and the client secret | `services/src/main/java/org/keycloak/authentication/authenticators/client/JWTClientSecretAuthenticator.java` | default | vein | done |
| OIDC-CAUTH-04 | `client-x509` | `tls_client_auth` | TLS client certificate, matched by subject DN as text, regular expression or RFC 4514 | `services/src/main/java/org/keycloak/authentication/authenticators/client/X509ClientAuthenticator.java` | default | vein | done |
| OIDC-CAUTH-05 | `federated-jwt` | `private_key_jwt` | Assertion from an identity provider, a Kubernetes service account or SPIFFE | `services/src/main/java/org/keycloak/authentication/authenticators/client/FederatedJWTClientAuthenticator.java` | default | vein | done |
| OIDC-CAUTH-06 | `attestation-based` | `attest_jwt_client_auth` | Attestation and proof of possession JWT headers. The `client attestation` comparison covers registration, client policies, PAR, device authorization, instance-bound refresh, introspection and revocation. `scripts/admin-attestation-browser.sh` saves and reopens the trust selection. | `services/src/main/java/org/keycloak/authentication/authenticators/client/AttestationBasedClientAuthenticator.java` | experimental | vein | done |

Public clients send `client_id` only (`none`). `client_secret_basic_unencoded` accepts a Basic header without URL encoding.

## Response types and modes


| ID | `response_type` | Flow | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-RT-01 | `code` | Authorization code | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-02 | `none` | No token | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-03 | `id_token` | Implicit, ID token only | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-04 | `token` | Implicit, access token only | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-05 | `id_token token` | Implicit | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-06 | `code id_token` | Hybrid | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-07 | `code token` | Hybrid | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |
| OIDC-RT-08 | `code id_token token` | Hybrid | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseType.java` | default | vein | done |


| ID | `response_mode` | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-RM-01 | `query` | Parameters in the query; the default for `code` | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |
| OIDC-RM-02 | `fragment` | Parameters in the fragment; the default for implicit and hybrid | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |
| OIDC-RM-03 | `form_post` | HTML form that posts itself to the client; see [conflicts.md](conflicts.md) | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |
| OIDC-RM-04 | `query.jwt` | JARM response in the query | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |
| OIDC-RM-05 | `fragment.jwt` | JARM response in the fragment | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |
| OIDC-RM-06 | `form_post.jwt` | JARM response in a form post | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |
| OIDC-RM-07 | `jwt` | JARM with the default mode of the response type | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCResponseMode.java` | default | vein | done |

## Request parameters and checks


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-REQ-01 | Base parameters | `client_id`, `response_type`, `response_mode`, `redirect_uri`, `state`, `scope`, `nonce`, `max_age`, `display`, `ui_locales`, `login_hint`, `acr_values` | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/request/AuthzEndpointRequestParser.java` | default | vein | done |
| OIDC-REQ-02 | Repeated parameters | A repeated standard parameter answers `invalid_request`; size and number limits for unknown parameters | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/request/AuthorizationEndpointRequestParserProcessor.java` | default | vein | done |
| OIDC-REQ-03 | `prompt` | `none`, `login`, `consent`, `create`; `select_account` is accepted without effect | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocol.java` | default | vein | done |
| OIDC-REQ-04 | `claims` | Claims request for ID token and UserInfo, including `acr` with `essential` and `values` | `core/src/main/java/org/keycloak/representations/ClaimsRepresentation.java` | default | vein | done |
| OIDC-REQ-05 | `request` | Request object, signed and optionally encrypted; the client can require it | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/request/AuthzEndpointRequestObjectParser.java` | default | vein | done |
| OIDC-REQ-06 | `request_uri` | Request object by reference, limited to the client's `request.uris` | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/request/AuthorizationEndpointRequestParserProcessor.java` | default | vein | done |
| OIDC-REQ-07 | PAR | `request_uri` from the PAR endpoint, single use, realm lifespan 60 seconds; a client can require it | `services/src/main/java/org/keycloak/protocol/oidc/par/endpoints/request/AuthzEndpointParParser.java`, `services/src/main/java/org/keycloak/protocol/oidc/par/endpoints/ParRootEndpoint.java` | default | vein | done |
| OIDC-REQ-08 | PKCE | `code_challenge` with `S256` or `plain`; the client can require a method | `services/src/main/java/org/keycloak/protocol/oidc/utils/PkceUtils.java` | default | vein | done |
| OIDC-REQ-09 | Redirect URI match | Exact match, `*` only at the end, relative to the root URL; loopback addresses ignore the port; a URI with user info or `..` matches only as a whole; refuses parameters that the server uses in answers, and schemes that the client did not register | `services/src/main/java/org/keycloak/protocol/oidc/utils/RedirectUtils.java` | default | vein | done |
| OIDC-REQ-10 | `iss` in the response | RFC 9207; a client can turn it off | `services/src/main/java/org/keycloak/protocol/oidc/utils/OIDCRedirectUriBuilder.java` | default | vein | done |
| OIDC-REQ-11 | `authorization_details` | RFC 9396, used by OID4VCI | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/OID4VCAuthorizationDetailsProcessorFactory.java` | preview | vein | done |
| OIDC-REQ-12 | `resource` | Resource indicators, RFC 8707 | `services/src/main/java/org/keycloak/protocol/oidc/resourceindicators/ResourceIndicatorsPostProcessorFactory.java` | experimental | vein | done |
| OIDC-REQ-13 | `dpop_jkt` and the `DPoP` header | DPoP, RFC 9449: `htm`, `htu`, `iat`, `jti` replay check, `ath`, binding of access and refresh tokens | `services/src/main/java/org/keycloak/services/util/DPoPUtil.java` | default | vein | done |
| OIDC-REQ-14 | Certificate-bound tokens | RFC 8705: `cnf` with `x5t#S256` | `services/src/main/java/org/keycloak/services/util/MtlsHoKTokenUtil.java` | default | vein | done |
| OIDC-REQ-15 | `kc_idp_hint` | Go to this identity provider at once | `core/src/main/java/org/keycloak/constants/AdapterConstants.java` | default | graft | done |
| OIDC-REQ-16 | `kc_action` | Start a required action | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | antigen | done |
| OIDC-REQ-17 | Extra parameters | Unknown parameters are kept as `client_request_param_*` notes for authenticators and for forwarding to brokers | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/request/AuthzEndpointRequestParser.java` | default | vein | done |
| OIDC-REQ-18 | Client id metadata document | `client_id` is a URL and the client metadata is read from it | `services/src/main/java/org/keycloak/protocol/oauth2/cimd/provider/ClientIdMetadataDocumentProviderFactory.java`, `services/src/main/java/org/keycloak/protocol/oauth2/cimd/provider/PersistentClientIdMetadataDocumentProviderFactory.java` | experimental | vein | done |
| OIDC-REQ-19 | OID4VCI request check | Refuses credential scopes that were not offered, if the client policy requires an offer | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/OID4VCAuthorizationCheckProviderFactory.java` | preview | capillary | done |
| OIDC-REQ-20 | Scopes as request details | Turns requested client scopes and their parameters into authorization request details | `services/src/main/java/org/keycloak/protocol/oidc/rar/parsers/ClientScopeAuthorizationRequestParserProviderFactory.java` | preview | vein | done |

## Tokens and claims


| ID | Claim | In | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| OIDC-CLAIM-01 | `jti` | access, ID, refresh | Token id with a prefix that encodes session type, token type and grant (for example `onrtac:`) | `services/src/main/java/org/keycloak/protocol/oidc/encode/DefaultTokenContextEncoderProviderFactory.java` | default | vein | done |
| OIDC-CLAIM-02 | `iss` | all | Issuer, `{frontend}/realms/{realm}` | `core/src/main/java/org/keycloak/representations/JsonWebToken.java` | default | vein | done |
| OIDC-CLAIM-03 | `aud` | all | One string or an array; set by audience mappers and role scope | `core/src/main/java/org/keycloak/representations/JsonWebToken.java` | default | vein | done |
| OIDC-CLAIM-04 | `sub` | all | User id, or the pairwise value | `core/src/main/java/org/keycloak/representations/JsonWebToken.java` | default | vein | done |
| OIDC-CLAIM-05 | `typ` | all | `Bearer`, `DPoP`, `ID`, `Refresh`, `Offline`, `Logout` | `core/src/main/java/org/keycloak/util/TokenUtil.java` | default | vein | done |
| OIDC-CLAIM-06 | `azp` | access, ID, refresh | Client id | `core/src/main/java/org/keycloak/representations/JsonWebToken.java` | default | vein | done |
| OIDC-CLAIM-07 | `exp`, `iat` | all | Seconds since 1970; OIDC tokens have no `nbf`, but Keycloak checks it if it is there | `core/src/main/java/org/keycloak/representations/JsonWebToken.java` | default | vein | done |
| OIDC-CLAIM-08 | `auth_time` | access, ID | Login time | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-09 | `nonce` | ID | Copied from the request; the compatibility mapper adds it to access and refresh tokens | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-10 | `sid` | access, ID, refresh, logout | Session id | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-11 | `session_state` | access, ID | Session id; only with the session state mapper | `services/src/main/java/org/keycloak/protocol/oidc/mappers/SessionStateMapper.java` | default | vein | done |
| OIDC-CLAIM-12 | `acr` | access, ID | Reached level, mapped through `acr.loa.map` | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-13 | `amr` | access, ID | Authentication methods; only with the AMR mapper | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AmrProtocolMapper.java` | default | vein | done |
| OIDC-CLAIM-14 | `at_hash`, `c_hash`, `s_hash` | ID | Hashes of access token, code and state | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-15 | `scope` | access, refresh | Granted scopes; scopes with `include.in.token.scope` off are left out | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | vein | done |
| OIDC-CLAIM-16 | `realm_access.roles` | access | Realm roles | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | vein | done |
| OIDC-CLAIM-17 | `resource_access.{client}.roles` | access | Client roles | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | vein | done |
| OIDC-CLAIM-18 | `allowed-origins` | access | CORS origins of the client | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | vein | done |
| OIDC-CLAIM-19 | `authorization.permissions` | access | Granted UMA permissions | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | lymph | done |
| OIDC-CLAIM-20 | `cnf` | access, refresh | `x5t#S256` or `jkt` | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | vein | done |
| OIDC-CLAIM-21 | `act`, `may_act` | access | Actor of a delegated token | `services/src/main/java/org/keycloak/protocol/oidc/tokenexchange/TokenExchangeDelegationProviderFactory.java` | preview | vein | done |
| OIDC-CLAIM-22 | `trusted-certs` | access | Optional field of the token class; the server never sets it | `core/src/main/java/org/keycloak/representations/AccessToken.java` | default | vein | n/a |
| OIDC-CLAIM-23 | `authorization_details` | access, token response | Granted details | `core/src/main/java/org/keycloak/representations/AccessToken.java` | preview | vein | done |
| OIDC-CLAIM-24 | Profile claims | ID, access, UserInfo | `name`, `given_name`, `family_name`, `middle_name`, `nickname`, `preferred_username`, `profile`, `picture`, `website`, `gender`, `birthdate`, `zoneinfo`, `locale`, `updated_at` | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-25 | Email claims | ID, access, UserInfo | `email`, `email_verified` | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-26 | Phone claims | ID, access, UserInfo | `phone_number`, `phone_number_verified` | `core/src/main/java/org/keycloak/representations/IDToken.java` | default | vein | done |
| OIDC-CLAIM-27 | Address claim | ID, access, UserInfo | `address` with `formatted`, `street_address`, `locality`, `region`, `postal_code`, `country` | `core/src/main/java/org/keycloak/representations/AddressClaimSet.java` | default | vein | done |
| OIDC-CLAIM-28 | `organization` | ID, access, UserInfo | Organizations of the user, with optional id and attributes | `services/src/main/java/org/keycloak/organization/protocol/mappers/oidc/OrganizationMembershipMapper.java` | default | vein | done |
| OIDC-CLAIM-29 | `events`, `logout_token` | logout token | Back-channel logout event, `sid`, `revoke_offline_access` | `core/src/main/java/org/keycloak/representations/LogoutToken.java` | default | vein | done |


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-TOKEN-01 | Token response | `access_token`, `expires_in`, `refresh_expires_in`, `refresh_token`, `token_type`, `id_token`, `not-before-policy`, `session_state`, `scope`; optional bearer type in lower case | `core/src/main/java/org/keycloak/representations/AccessTokenResponse.java` | default | vein | done |
| OIDC-TOKEN-02 | Access token type | Header `typ` `JWT`, or `at+jwt` with `access.token.header.type.rfc9068` | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-TOKEN-03 | Lightweight access token | Leaves out most claims; introspection adds them | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-TOKEN-04 | Refresh token | Signed with the realm's HMAC key; types `Refresh` and `Offline` | `services/src/main/java/org/keycloak/protocol/oidc/refresh/DefaultRefreshTokenProviderFactory.java` | default | vein | done |
| OIDC-TOKEN-05 | Tokens for OID4VCI | Refresh tokens of a credential session; the access token audience is only the credential endpoint | `services/src/main/java/org/keycloak/protocol/oid4vc/refresh/OID4VCIRefreshTokenProviderFactory.java`, `services/src/main/java/org/keycloak/protocol/oid4vc/refresh/OID4VCITokenPostProcessorProviderFactory.java` | preview | capillary | done |
| OIDC-TOKEN-06 | Offline access | Scope `offline_access` and the realm role of the same name; sessions survive logout | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-TOKEN-07 | Transient sessions | A service account gets no stored session, unless `client_credentials.use_refresh_token` is on | `services/src/main/java/org/keycloak/services/util/UserSessionUtil.java` | default | vein | done |
| OIDC-TOKEN-08 | Not-before | Realm, client and user `notBefore` revoke older tokens | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-TOKEN-09 | Introspection of access tokens | All claims, `active`, `username`, `client_id`, `token_type`; checks that the caller is in the audience | `services/src/main/java/org/keycloak/protocol/oidc/AccessTokenIntrospectionProviderFactory.java` | default | vein | done |
| OIDC-TOKEN-10 | Introspection of refresh tokens | `active` and session state | `services/src/main/java/org/keycloak/protocol/oidc/RefreshTokenIntrospectionProviderFactory.java` | default | vein | done |
| OIDC-TOKEN-11 | Introspection of requesting party tokens | `permissions` | `services/src/main/java/org/keycloak/authorization/protection/introspect/RPTIntrospectionProviderFactory.java` | default | vein | done |
| OIDC-TOKEN-12 | Introspection with a JWT | With `Accept: application/jwt` and the client switch on, the JSON answer also has the access token as `jwt` | `services/src/main/java/org/keycloak/protocol/oidc/AccessTokenIntrospectionProvider.java` | default | vein | done |
| OIDC-TOKEN-13 | Revocation | Access tokens go on a deny list; refresh tokens end the client session; offline tokens end the offline session | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/TokenRevocationEndpoint.java` | default | vein | done |
| OIDC-TOKEN-14 | UserInfo | JSON, signed, or encrypted, by client setting; needs scope `openid` | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/UserInfoEndpoint.java` | default | vein | done |
| OIDC-TOKEN-15 | Admin roles from mappers | Post processor that removes admin roles which the user does not really have | `services/src/main/java/org/keycloak/services/resources/admin/AdminRoleTokenPostProcessorFactory.java` | default | vein | done |
| OIDC-TOKEN-16 | Organization in refresh tokens | Post processor that keeps the selected organization across refreshes | `services/src/main/java/org/keycloak/organization/protocol/mappers/oidc/OrganizationTokenPostProcessorFactory.java` | default | vein | done |
| OIDC-TOKEN-17 | Pairwise subjects | Salted SHA-256 with a sector identifier | `services/src/main/java/org/keycloak/protocol/oidc/mappers/SHA256PairwiseSubMapper.java` | default | vein | done |
| OIDC-TOKEN-18 | ID token as detached signature | `id.token.as.detached.signature` for FAPI | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-TOKEN-19 | OID4VCI token check | Extra checks for access tokens of a credential session | `services/src/main/java/org/keycloak/protocol/oid4vc/verifier/OID4VCITokenVerifierProviderFactory.java` | preview | capillary | done |

## Consent and scopes


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-SCOPE-01 | Client scopes | Default and optional scopes; mappers and roles are active if the scope is | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-SCOPE-02 | Consent page | `consentRequired`, `display.on.consent.screen`, `consent.screen.text`; stored until revoked | `services/src/main/java/org/keycloak/services/managers/AuthenticationManager.java` | default | vein | done |
| OIDC-SCOPE-03 | Full scope | With `fullScopeAllowed` off, tokens hold only roles in the scope mappings | `services/src/main/java/org/keycloak/protocol/oidc/TokenManager.java` | default | vein | done |
| OIDC-SCOPE-04 | Parameterized scope `string` | `scope:value` with any text | `services/src/main/java/org/keycloak/protocol/oidc/scope/StringScopeType.java` | preview | vein | done |
| OIDC-SCOPE-05 | Parameterized scope `integer` | A number | `services/src/main/java/org/keycloak/protocol/oidc/scope/IntegerScopeType.java` | preview | vein | done |
| OIDC-SCOPE-06 | Parameterized scope `boolean` | `true` or `false` | `services/src/main/java/org/keycloak/protocol/oidc/scope/BooleanScopeType.java` | preview | vein | done |
| OIDC-SCOPE-07 | Parameterized scope `username` | An existing user | `services/src/main/java/org/keycloak/protocol/oidc/scope/UsernameScopeType.java` | preview | vein | done |
| OIDC-SCOPE-08 | Parameterized scope `user-delegation` | User who may act for the subject | `services/src/main/java/org/keycloak/protocol/oidc/scope/DelegationScopeType.java` | preview | vein | done |
| OIDC-SCOPE-09 | Parameterized scope `client-delegation` | Client that may act for the subject | `services/src/main/java/org/keycloak/protocol/oidc/scope/ClientDelegationScopeType.java` | preview | vein | done |
| OIDC-SCOPE-10 | Parameterized scope `custom` | A regular expression | `services/src/main/java/org/keycloak/protocol/oidc/scope/CustomRegexScopeType.java` | preview | vein | done |

The `parameterized scopes` comparison covers the request details, all seven types and the four token mappers. The `parameterized scopes` tests in `vein` check that consent follows each value and cannot move to a new owner of the same username.

## Discovery fields

Fields of `/.well-known/openid-configuration` in the order of the Java class. URLs marked F use the frontend host, the others the backend host.


| ID | Field | Value | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-DISC-01 | `issuer` | F `{base}/realms/{realm}` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-02 | `authorization_endpoint` | F `/protocol/openid-connect/auth` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-03 | `token_endpoint` | `/protocol/openid-connect/token` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-04 | `introspection_endpoint` | `/protocol/openid-connect/token/introspect` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-05 | `userinfo_endpoint` | `/protocol/openid-connect/userinfo` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-06 | `end_session_endpoint` | F `/protocol/openid-connect/logout` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-07 | `frontchannel_logout_session_supported` | `true` | `core/src/main/java/org/keycloak/protocol/oidc/representations/OIDCConfigurationRepresentation.java` | default | vein | done |
| OIDC-DISC-08 | `frontchannel_logout_supported` | `true` | `core/src/main/java/org/keycloak/protocol/oidc/representations/OIDCConfigurationRepresentation.java` | default | vein | done |
| OIDC-DISC-09 | `jwks_uri` | `/protocol/openid-connect/certs` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-10 | `check_session_iframe` | F `/protocol/openid-connect/login-status-iframe.html` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-11 | `grant_types_supported` | Ids of the enabled grant providers, and `implicit` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-12 | `acr_values_supported` | Keys of the realm's `acr.loa.map`, then the levels configured in the browser flow | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-13 | `response_types_supported` | The eight types above | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-14 | `subject_types_supported` | `public`, `pairwise` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-15 | `prompt_values_supported` | `none`, `login`, `consent`, and `create` if registration is on | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-16 | `id_token_signing_alg_values_supported` | Signature providers, without `none` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-17 | `id_token_encryption_alg_values_supported` | Key management providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-18 | `id_token_encryption_enc_values_supported` | Content encryption providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-19 | `userinfo_signing_alg_values_supported` | Signature providers and `none` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-20 | `userinfo_encryption_alg_values_supported` | Key management providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-21 | `userinfo_encryption_enc_values_supported` | Content encryption providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-22 | `request_object_signing_alg_values_supported` | Client signature providers and `none` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-23 | `request_object_encryption_alg_values_supported` | Key management providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-24 | `request_object_encryption_enc_values_supported` | Content encryption providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-25 | `response_modes_supported` | The seven modes above | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-26 | `registration_endpoint` | `/clients-registrations/openid-connect` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-27 | `token_endpoint_auth_methods_supported` | Methods of the client authenticators | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-28 | `token_endpoint_auth_signing_alg_values_supported` | Client signature providers | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-29 | `client_attestation_signing_alg_values_supported` | Signature providers; only with `client-auth-abca` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | experimental | vein | done |
| OIDC-DISC-30 | `client_attestation_pop_signing_alg_values_supported` | Signature providers; only with `client-auth-abca` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | experimental | vein | done |
| OIDC-DISC-31 | `introspection_endpoint_auth_methods_supported` | As for the token endpoint | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-32 | `introspection_endpoint_auth_signing_alg_values_supported` | As for the token endpoint | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-33 | `authorization_signing_alg_values_supported` | JARM signature algorithms | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-34 | `authorization_encryption_alg_values_supported` | JARM key management algorithms | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-35 | `authorization_encryption_enc_values_supported` | JARM content encryption algorithms | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-36 | `claims_supported` | `iss`, `sub`, `aud`, `exp`, `iat`, `auth_time`, `name`, `given_name`, `family_name`, `preferred_username`, `email`, `acr`, `azp`, `nonce` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-37 | `claim_types_supported` | `normal` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-38 | `claims_parameter_supported` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-39 | `scopes_supported` | `openid` and the client scopes with `include.in.openid.provider.metadata` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-40 | `request_parameter_supported` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-41 | `request_uri_parameter_supported` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-42 | `require_request_uri_registration` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-43 | `code_challenge_methods_supported` | `plain`, `S256` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-44 | `tls_client_certificate_bound_access_tokens` | `true`, if a proxy passes certificates on | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-45 | `dpop_signing_alg_values_supported` | DPoP algorithms | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-46 | `revocation_endpoint` | `/protocol/openid-connect/revoke` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-47 | `revocation_endpoint_auth_methods_supported` | As for the token endpoint | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-48 | `revocation_endpoint_auth_signing_alg_values_supported` | As for the token endpoint | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-49 | `backchannel_logout_supported` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-50 | `backchannel_logout_session_supported` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-51 | `device_authorization_endpoint` | F `/protocol/openid-connect/auth/device` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-52 | `backchannel_token_delivery_modes_supported` | `poll`, `ping`, if the server has an authentication channel, as for the next two | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-53 | `backchannel_authentication_endpoint` | `/protocol/openid-connect/ext/ciba/auth` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-54 | `backchannel_authentication_request_signing_alg_values_supported` | Asymmetric client signature algorithms | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-55 | `require_pushed_authorization_requests` | `false` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-56 | `pushed_authorization_request_endpoint` | `/protocol/openid-connect/ext/par/request` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-57 | `mtls_endpoint_aliases` | Token, revocation, introspection, device, registration, UserInfo, PAR and CIBA endpoints | `core/src/main/java/org/keycloak/protocol/oidc/representations/MTLSEndpointAliases.java` | default | vein | done |
| OIDC-DISC-58 | `authorization_response_iss_parameter_supported` | `true` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | default | vein | done |
| OIDC-DISC-59 | `authorization_details_types_supported` | Types of the enabled processors | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | preview | vein | done |
| OIDC-DISC-60 | `client_id_metadata_document_supported` | `true` with feature `cimd` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProvider.java` | experimental | vein | done |

A file named by the provider option `openid-configuration-override` can replace any field.

## Logout


| ID | Variant | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-LOGOUT-01 | RP-initiated logout | `id_token_hint` or `client_id`, `post_logout_redirect_uri`, `state`, `ui_locales`; a confirm page without a hint | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/LogoutEndpoint.java` | default | vein | done |
| OIDC-LOGOUT-02 | Legacy refresh token logout | POST with `client_id`, client credentials and `refresh_token`; answers 204 | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/LogoutEndpoint.java` | default | vein | done |
| OIDC-LOGOUT-03 | Back-channel logout, sent | Signed logout token to `backchannel.logout.url` of every client in the session, with optional `sid` and revoked offline tokens | `services/src/main/java/org/keycloak/services/managers/ResourceAdminManager.java` | default | vein | done |
| OIDC-LOGOUT-04 | Back-channel logout, received | Logout token from an upstream provider ends the matching sessions | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/LogoutEndpoint.java` | default | graft | done |
| OIDC-LOGOUT-05 | Front-channel logout | One page with a hidden iframe for every client's `frontchannel.logout.url`, with `iss` and `sid` | `services/src/main/java/org/keycloak/protocol/oidc/FrontChannelLogoutHandler.java` | default | vein | done |
| OIDC-LOGOUT-06 | Admin URL logout | Older Keycloak adapters: `POST {adminUrl}/k_logout`, `k_push_not_before`, `k_test_available` | `services/src/main/java/org/keycloak/services/managers/ResourceAdminManager.java` | deprecated | vein | done |
| OIDC-LOGOUT-07 | Session status iframe | OIDC Session Management; see [conflicts.md](conflicts.md) | `services/src/main/java/org/keycloak/protocol/oidc/endpoints/LoginStatusIframeEndpoint.java` | default | vein | done |
| OIDC-LOGOUT-08 | Logout at the broker | After local logout, also log out at the upstream identity provider; `initiating_idp` is ignored, as in Keycloak by default | `services/src/main/java/org/keycloak/services/managers/AuthenticationManager.java` | default | graft | done |

## Device flow and CIBA


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-DEV-01 | Device request | `device_code`, `user_code`, `verification_uri`, `verification_uri_complete`, `expires_in`, `interval`; short verification address by `shortVerificationUri` | `services/src/main/java/org/keycloak/protocol/oidc/grants/device/DeviceGrantType.java` | default | vein | done |
| OIDC-DEV-02 | Polling errors | `authorization_pending`, `slow_down`, `expired_token`, `access_denied` | `services/src/main/java/org/keycloak/protocol/oidc/grants/device/DeviceGrantType.java` | default | vein | done |
| OIDC-DEV-03 | User code format | Eight letters A to Z, shown as `XXXX-XXXX`; input ignores case and the dash | `server-spi-private/src/main/java/org/keycloak/models/DefaultOAuth2DeviceUserCodeProviderFactory.java` | default | vein | done |


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-CIBA-01 | Poll and ping mode | `auth_req_id`, `interval`; ping calls the client's notification endpoint; push is not supported | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/CibaGrantType.java`, `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/endpoints/CibaRootEndpoint.java` | default | vein | done |
| OIDC-CIBA-02 | Request | `login_hint`, `binding_message`, `acr_values`, `requested_expiry`, or a signed request object | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/endpoints/request/BackchannelAuthenticationEndpointRequestParser.java` | default | vein | done |
| OIDC-CIBA-03 | Authentication channel | HTTP call to the external authentication server, which answers at the callback endpoint | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/channel/HttpAuthenticationChannelProviderFactory.java` | default | vein | done |
| OIDC-CIBA-04 | User lookup | Finds the user of `login_hint` | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/resolvers/DefaultCIBALoginUserResolverFactory.java` | default | vein | done |

## Client registration


| ID | Provider id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-REG-01 | `default` | `ClientRepresentation` JSON | `services/src/main/java/org/keycloak/services/clientregistration/DefaultClientRegistrationProviderFactory.java` | default | vein | done |
| OIDC-REG-02 | `openid-connect` | OIDC client metadata (RFC 7591 and 7592) | `services/src/main/java/org/keycloak/services/clientregistration/oidc/OIDCClientRegistrationProviderFactory.java` | default | vein | done |
| OIDC-REG-03 | `install` | Adapter configuration | `services/src/main/java/org/keycloak/services/clientregistration/AdapterInstallationClientRegistrationProviderFactory.java` | default | vein | done |
| OIDC-REG-04 | `saml2-entity-descriptor` | SAML metadata | `services/src/main/java/org/keycloak/protocol/saml/clientregistration/EntityDescriptorClientRegistrationProviderFactory.java` | default | artery | done |


| ID | Client description converter | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-CONV-01 | `keycloak` | Keycloak JSON | `services/src/main/java/org/keycloak/exportimport/KeycloakClientDescriptionConverter.java` | default | vein | done |
| OIDC-CONV-02 | `openid-connect` | OIDC metadata | `services/src/main/java/org/keycloak/protocol/oidc/OIDCClientDescriptionConverterFactory.java` | default | vein | done |
| OIDC-CONV-03 | `saml2-entity-descriptor` | SAML metadata | `services/src/main/java/org/keycloak/protocol/saml/EntityDescriptorDescriptionConverter.java` | default | artery | done |


| ID | Registration policy | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-REGPOL-01 | `trusted-hosts` | Limit callers and client URIs to trusted hosts | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/TrustedHostClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-02 | `consent-required` | New clients need consent | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/ConsentRequiredClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-03 | `scope` | New clients have no full scope | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/ScopeClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-04 | `default-roles` | Keep the realm default roles from being changed through a client's `defaultRoles` | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/DefaultRolesClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-05 | `max-clients` | Limit the number of clients | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/MaxClientsClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-06 | `client-disabled` | New clients start disabled | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/ClientDisabledClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-07 | `allowed-protocol-mappers` | List of allowed mapper types | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/ProtocolMappersClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-08 | `allowed-client-templates` | List of allowed client scopes | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/ClientScopesClientRegistrationPolicyFactory.java` | default | vein | done |
| OIDC-REGPOL-09 | `registration-web-origins` | Allowed CORS origins for the registration endpoint | `services/src/main/java/org/keycloak/services/clientregistration/policy/impl/RegistrationWebOriginsPolicyFactory.java` | default | vein | done |

## Protocol mappers

Mapper ids and their `config` keys are in realm JSON. Common keys: `claim.name`, `jsonType.label`, `multivalued`, `access.token.claim`, `id.token.claim`, `userinfo.token.claim`, `introspection.token.claim`, `lightweight.claim`, `access.tokenResponse.claim`.


| ID | Mapper id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-MAP-01 | `oidc-usermodel-attribute-mapper` | User attribute to a claim; can include group attributes | `services/src/main/java/org/keycloak/protocol/oidc/mappers/UserAttributeMapper.java` | default | vein | done |
| OIDC-MAP-02 | `oidc-usermodel-property-mapper` | User property (`username`, `email`, `firstName`, `lastName`, `emailVerified`, `id`) to a claim | `services/src/main/java/org/keycloak/protocol/oidc/mappers/UserPropertyMapper.java` | default | vein | done |
| OIDC-MAP-03 | `oidc-full-name-mapper` | First and last name as `name` | `services/src/main/java/org/keycloak/protocol/oidc/mappers/FullNameMapper.java` | default | vein | done |
| OIDC-MAP-04 | `oidc-address-mapper` | User attributes to the `address` claim | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AddressMapper.java` | default | vein | done |
| OIDC-MAP-05 | `oidc-usersessionmodel-note-mapper` | Session note to a claim | `services/src/main/java/org/keycloak/protocol/oidc/mappers/UserSessionNoteMapper.java` | default | vein | done |
| OIDC-MAP-06 | `oidc-usermodel-realm-role-mapper` | Realm roles to a claim, with a prefix | `services/src/main/java/org/keycloak/protocol/oidc/mappers/UserRealmRoleMappingMapper.java` | default | vein | done |
| OIDC-MAP-07 | `oidc-usermodel-client-role-mapper` | Client roles to a claim; `${client_id}` in the claim name | `services/src/main/java/org/keycloak/protocol/oidc/mappers/UserClientRoleMappingMapper.java` | default | vein | done |
| OIDC-MAP-08 | `oidc-group-membership-mapper` | Groups to a claim, by name or full path | `services/src/main/java/org/keycloak/protocol/oidc/mappers/GroupMembershipMapper.java` | default | vein | done |
| OIDC-MAP-09 | `oidc-organization-membership-mapper` | Organizations to a claim | `services/src/main/java/org/keycloak/organization/protocol/mappers/oidc/OrganizationMembershipMapper.java` | default | vein | done |
| OIDC-MAP-10 | `oidc-organization-group-membership-mapper` | Organization groups to a claim | `services/src/main/java/org/keycloak/organization/protocol/mappers/oidc/OrganizationGroupMembershipMapper.java` | default | vein | done |
| OIDC-MAP-11 | `oidc-hardcoded-claim-mapper` | Fixed claim | `services/src/main/java/org/keycloak/protocol/oidc/mappers/HardcodedClaim.java` | default | vein | done |
| OIDC-MAP-12 | `oidc-hardcoded-role-mapper` | Fixed role | `services/src/main/java/org/keycloak/protocol/oidc/mappers/HardcodedRole.java` | default | vein | done |
| OIDC-MAP-13 | `oidc-role-name-mapper` | Rename a role in the token | `services/src/main/java/org/keycloak/protocol/oidc/mappers/RoleNameMapper.java` | default | vein | done |
| OIDC-MAP-14 | `oidc-audience-mapper` | Add an audience | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AudienceProtocolMapper.java` | default | vein | done |
| OIDC-MAP-15 | `oidc-audience-resolve-mapper` | Add every client whose roles are in the token | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AudienceResolveProtocolMapper.java` | default | vein | done |
| OIDC-MAP-16 | `oidc-admin-api-audience-mapper` | Add the admin API audience | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AdminApiAudienceMapper.java` | default | vein | done |
| OIDC-MAP-17 | `oidc-allowed-origins-mapper` | `allowed-origins` | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AllowedWebOriginsProtocolMapper.java` | default | vein | done |
| OIDC-MAP-18 | `oidc-acr-mapper` | `acr` | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AcrProtocolMapper.java` | default | vein | done |
| OIDC-MAP-19 | `oidc-amr-mapper` | `amr` from the reference value of each execution | `services/src/main/java/org/keycloak/protocol/oidc/mappers/AmrProtocolMapper.java` | default | vein | done |
| OIDC-MAP-20 | `oidc-sub-mapper` | `sub` | `services/src/main/java/org/keycloak/protocol/oidc/mappers/SubMapper.java` | default | vein | done |
| OIDC-MAP-21 | `oidc-sha256-pairwise-sub-mapper` | Pairwise `sub` with salt and sector identifier | `services/src/main/java/org/keycloak/protocol/oidc/mappers/SHA256PairwiseSubMapper.java` | default | vein | done |
| OIDC-MAP-22 | `oidc-session-state-mapper` | `session_state` | `services/src/main/java/org/keycloak/protocol/oidc/mappers/SessionStateMapper.java` | default | vein | done |
| OIDC-MAP-23 | `oidc-nonce-backwards-compatible-mapper` | `nonce` in all tokens | `services/src/main/java/org/keycloak/protocol/oidc/mappers/NonceBackwardsCompatibleMapper.java` | default | vein | done |
| OIDC-MAP-24 | `oidc-claims-param-token-mapper` | Claims that the `claims` parameter asked for | `services/src/main/java/org/keycloak/protocol/oidc/mappers/ClaimsParameterTokenMapper.java` | default | vein | done |
| OIDC-MAP-25 | `oidc-claims-param-value-idtoken-mapper` | Claims with fixed values from the `claims` parameter | `services/src/main/java/org/keycloak/protocol/oidc/mappers/ClaimsParameterWithValueIdTokenMapper.java` | default | vein | done |
| OIDC-MAP-26 | `oidc-parameterized-scope-mapper` | Scope parameter to a claim | `services/src/main/java/org/keycloak/protocol/oidc/mappers/ParameterizedScopeMapper.java` | preview | vein | done |
| OIDC-MAP-27 | `oidc-parameterized-scope-user-property-mapper` | Property of the user named in the scope | `services/src/main/java/org/keycloak/protocol/oidc/mappers/ParameterizedScopeUserPropertyMapper.java` | preview | vein | done |
| OIDC-MAP-28 | `oidc-parameterized-scope-client-sub-mapper` | Service account id of the client named in the scope | `services/src/main/java/org/keycloak/protocol/oidc/mappers/ParameterizedScopeClientSubMapper.java` | preview | vein | done |
| OIDC-MAP-29 | `oidc-parameterized-scope-audience-mapper` | Scope parameter as audience | `services/src/main/java/org/keycloak/protocol/oidc/mappers/ParameterizedScopeAudienceMapper.java` | preview | vein | done |

The mapper ids that start with `script-` come from JAR files and need the `scripts` feature.


| ID | Mapper id of another protocol | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-VCMAP-01 | `docker-v2-allow-all-mapper` | Docker: grant every requested access | `services/src/main/java/org/keycloak/protocol/docker/mapper/AllowAllDockerProtocolMapper.java` | disabled | capillary | done |
| OIDC-VCMAP-02 | `oid4vc-subject-id-mapper` | OID4VC: subject id | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCSubjectIdMapper.java` | preview | capillary | done |
| OIDC-VCMAP-03 | `oid4vc-static-claim-mapper` | OID4VC: fixed claim | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCStaticClaimMapper.java` | preview | capillary | done |
| OIDC-VCMAP-04 | `oid4vc-target-role-mapper` | OID4VC: roles of a client | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCTargetRoleMapper.java` | preview | capillary | done |
| OIDC-VCMAP-05 | `oid4vc-user-attribute-mapper` | OID4VC: user attribute or property | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCUserAttributeMapper.java` | preview | capillary | done |
| OIDC-VCMAP-06 | `oid4vc-vc-type-mapper` | OID4VC: credential type | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCTypeMapper.java` | preview | capillary | done |
| OIDC-VCMAP-07 | `oid4vc-context-mapper` | OID4VC: JSON-LD context | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCContextMapper.java` | preview | capillary | done |
| OIDC-VCMAP-08 | `oid4vc-issued-at-time-claim-mapper` | OID4VC: issuance time, optionally rounded | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCIssuedAtTimeClaimMapper.java` | preview | capillary | done |
| OIDC-VCMAP-09 | `oid4vc-generated-id-mapper` | OID4VC: generated id | `services/src/main/java/org/keycloak/protocol/oid4vc/issuance/mappers/OID4VCGeneratedIdMapper.java` | preview | capillary | done |

## Algorithms


| ID | JWS algorithm | Key | Used for | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| OIDC-SIG-01 | `RS256` | RSA | Realm and client signatures; realm default | `services/src/main/java/org/keycloak/crypto/RS256SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/RS256ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-02 | `RS384` | RSA | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/RS384SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/RS384ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-03 | `RS512` | RSA | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/RS512SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/RS512ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-04 | `PS256` | RSA | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/PS256SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/PS256ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-05 | `PS384` | RSA | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/PS384SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/PS384ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-06 | `PS512` | RSA | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/PS512SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/PS512ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-07 | `ES256` | P-256 | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/ES256SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/ES256ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-08 | `ES384` | P-384 | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/ES384SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/ES384ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-09 | `ES512` | P-521 | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/ES512SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/ES512ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-10 | `EdDSA` | Ed25519, Ed448 | Realm and client signatures | `services/src/main/java/org/keycloak/crypto/EdDSASignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/EdDSAClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-11 | `HS256` | HMAC | Client secret JWT | `services/src/main/java/org/keycloak/crypto/HS256SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/HS256ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-12 | `HS384` | HMAC | Client secret JWT | `services/src/main/java/org/keycloak/crypto/HS384SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/HS384ClientSignatureVerifierProviderFactory.java` | default | clot | done |
| OIDC-SIG-13 | `HS512` | HMAC | Refresh tokens and action tokens; client secret JWT | `services/src/main/java/org/keycloak/crypto/HS512SignatureProviderFactory.java`, `services/src/main/java/org/keycloak/crypto/HS512ClientSignatureVerifierProviderFactory.java` | default | clot | done |


| ID | JWE algorithm | Kind | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-JWE-01 | `RSA1_5` | Key management; n/a: see CONF-17 in [decisions.md](decisions.md) | `services/src/main/java/org/keycloak/crypto/RsaesPkcs1CekManagementProviderFactory.java` | default | clot | n/a |
| OIDC-JWE-02 | `RSA-OAEP` | Key management | `services/src/main/java/org/keycloak/crypto/RsaesOaepCekManagementProviderFactory.java` | default | clot | done |
| OIDC-JWE-03 | `RSA-OAEP-256` | Key management | `services/src/main/java/org/keycloak/crypto/RsaesOaep256CekManagementProviderFactory.java` | default | clot | done |
| OIDC-JWE-04 | `ECDH-ES` | Key management | `services/src/main/java/org/keycloak/crypto/EcdhEsCekManagementProviderFactory.java` | default | clot | done |
| OIDC-JWE-05 | `ECDH-ES+A128KW` | Key management | `services/src/main/java/org/keycloak/crypto/EcdhEsA128KwCekManagementProviderFactory.java` | default | clot | done |
| OIDC-JWE-06 | `ECDH-ES+A192KW` | Key management | `services/src/main/java/org/keycloak/crypto/EcdhEsA192KwCekManagementProviderFactory.java` | default | clot | done |
| OIDC-JWE-07 | `ECDH-ES+A256KW` | Key management | `services/src/main/java/org/keycloak/crypto/EcdhEsA256KwCekManagementProviderFactory.java` | default | clot | done |
| OIDC-JWE-08 | `A128CBC-HS256` | Content encryption | `services/src/main/java/org/keycloak/crypto/Aes128CbcHmacSha256ContentEncryptionProviderFactory.java` | default | clot | done |
| OIDC-JWE-09 | `A192CBC-HS384` | Content encryption | `services/src/main/java/org/keycloak/crypto/Aes192CbcHmacSha384ContentEncryptionProviderFactory.java` | default | clot | done |
| OIDC-JWE-10 | `A256CBC-HS512` | Content encryption | `services/src/main/java/org/keycloak/crypto/Aes256CbcHmacSha512ContentEncryptionProviderFactory.java` | default | clot | done |
| OIDC-JWE-11 | `A128GCM` | Content encryption | `services/src/main/java/org/keycloak/crypto/Aes128GcmContentEncryptionProviderFactory.java` | default | clot | done |
| OIDC-JWE-12 | `A192GCM` | Content encryption | `services/src/main/java/org/keycloak/crypto/Aes192GcmContentEncryptionProviderFactory.java` | default | clot | done |
| OIDC-JWE-13 | `A256GCM` | Content encryption | `services/src/main/java/org/keycloak/crypto/Aes256GcmContentEncryptionProviderFactory.java` | default | clot | done |
| OIDC-JWE-14 | `SHA-256` | Hash for `at_hash` and others | `services/src/main/java/org/keycloak/crypto/SHA256HashProviderFactory.java` | default | clot | done |
| OIDC-JWE-15 | `SHA-384` | Hash | `services/src/main/java/org/keycloak/crypto/SHA384HashProviderFactory.java` | default | clot | done |
| OIDC-JWE-16 | `SHA-512` | Hash | `services/src/main/java/org/keycloak/crypto/SHA512HashProviderFactory.java` | default | clot | done |
| OIDC-JWE-17 | `SHAKE256` | Hash for Ed448 | `services/src/main/java/org/keycloak/crypto/SHAKE256HashProviderFactory.java` | default | clot | done |

## Client attributes

Keys of `attributes` in the client JSON that change OIDC behaviour. The dates and the URI texts are strings.


| ID | Attributes | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-ATTR-01 | `user.info.response.signature.alg`, `user.info.encrypted.response.alg`, `user.info.encrypted.response.enc` | UserInfo format | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-02 | `request.object.signature.alg`, `request.object.encryption.alg`, `request.object.encryption.enc`, `request.object.required`, `request.uris` | Request objects | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-03 | `use.jwks.url`, `jwks.url`, `use.jwks.string`, `jwks.string` | Client keys | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-04 | `exclude.session.state.from.auth.response`, `exclude.issuer.from.auth.response` | Compatibility for old clients | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-05 | `tls.client.certificate.bound.access.tokens`, `dpop.bound.access.tokens` | Sender-constrained tokens | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-06 | `id.token.signed.response.alg`, `id.token.encrypted.response.alg`, `id.token.encrypted.response.enc`, `id.token.as.detached.signature` | ID token format | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-07 | `access.token.signed.response.alg`, `access.token.header.type.rfc9068`, `access.token.lifespan`, `token.response.type.bearer.lower-case` | Access token | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-08 | `client.use.lightweight.access.token.enabled`, `client.introspection.response.allow.jwt.claim.enabled` | Lightweight tokens and JWT introspection | `server-spi-private/src/main/java/org/keycloak/models/Constants.java` | default | vein | done |
| OIDC-ATTR-09 | `client.session.idle.timeout`, `client.session.max.lifespan`, `client.offline.session.idle.timeout`, `client.offline.session.max.lifespan` | Session limits by client | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-10 | `pkce.code.challenge.method` | Required PKCE method | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-11 | `token.endpoint.auth.signing.alg`, `token.endpoint.auth.signing.max.exp` | Client assertions | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-12 | `backchannel.logout.url`, `backchannel.logout.session.required`, `backchannel.logout.revoke.offline.tokens` | Back-channel logout | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-13 | `frontchannel.logout.url`, `frontchannel.logout.session.required`, `logout.confirmation.enabled` | Front-channel logout and the confirm page | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-14 | `post.logout.redirect.uris` | Joined with `##`; `+` means the redirect URIs, `-` means none | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-15 | `use.refresh.tokens`, `client_credentials.use_refresh_token` | Refresh tokens | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-16 | `authorization.signed.response.alg`, `authorization.encrypted.response.alg`, `authorization.encrypted.response.enc` | JARM | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-17 | `standard.token.exchange.enabled`, `standard.token.exchange.enableRefreshRequestedTokenType`, `standard.token.exchange.allowTokenExpirationAfterSubjectTokenExpiration` | Token exchange | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-18 | `oauth2.jwt.authorization.grant.enabled`, `oauth2.jwt.authorization.grant.idp`, `oauth2.jwt.authorization.grant.audience` | JWT bearer grant | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-19 | `oauth2.device.authorization.grant.enabled`, `oauth2.device.code.lifespan`, `oauth2.device.polling.interval` | Device flow | `server-spi/src/main/java/org/keycloak/models/OAuth2DeviceConfig.java` | default | vein | done |
| OIDC-ATTR-20 | `oidc.ciba.grant.enabled`, `ciba.backchannel.token.delivery.mode`, `ciba.backchannel.client.notification.endpoint`, `ciba.backchannel.auth.request.signing.alg` | CIBA | `server-spi/src/main/java/org/keycloak/models/CibaConfig.java` | default | vein | done |
| OIDC-ATTR-21 | `external.token.enabled`, `external.token.idp` | Identity brokering API v2 | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | disabled | graft | done |
| OIDC-ATTR-22 | `logoUri`, `tosUri`, `policyUri`, `sectorIdentifierUri` | Client metadata | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | default | vein | done |
| OIDC-ATTR-23 | `acr.loa.map`, `default.acr.values`, `minimum.acr.value`, `acr.uri.map` | Levels of authentication; `acr.uri.map` is for SAML | `server-spi-private/src/main/java/org/keycloak/models/Constants.java` | default | vein | done |
| OIDC-ATTR-24 | `client.secret.creation.time`, `client.secret.expiration.time`, `client.secret.rotated`, `client.secret.rotated.creation.time`, `client.secret.rotated.expiration.time` | Secret rotation | `server-spi-private/src/main/java/org/keycloak/models/ClientSecretConstants.java` | default | vein | done |
| OIDC-ATTR-25 | `require.pushed.authorization.requests` | PAR is required | `server-spi/src/main/java/org/keycloak/models/ParConfig.java` | default | vein | done |
| OIDC-ATTR-26 | `login_theme`, `display.on.consent.screen`, `consent.screen.text`, `realm_client` | Appearance and internal marks | `server-spi/src/main/java/org/keycloak/models/ClientModel.java` | default | vein | done |
| OIDC-ATTR-27 | `allow.token.introspection.without.audience.check`, `allow.userinfo.with.lightweight.access.token`, `allow.oidc.params.in.redirect.uris` | Exceptions from newer checks | `server-spi-private/src/main/java/org/keycloak/protocol/oidc/OIDCConfigAttributes.java` | deprecated | vein | done |

## Error codes


| ID | Codes in `error` | Where | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OIDC-ERR-01 | `invalid_request`, `invalid_scope`, `unauthorized_client`, `access_denied`, `unsupported_response_type`, `server_error`, `temporarily_unavailable` | Authorization endpoint | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-02 | `interaction_required`, `login_required`, `unmet_authentication_requirements` | `prompt=none` and `acr` | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-03 | `invalid_request_uri`, `invalid_request_object`, `request_not_supported`, `request_uri_not_supported` | Request objects and PAR | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-04 | `invalid_client`, `invalid_grant`, `unsupported_grant_type`, `unsupported_token_type`, `invalid_target` | Token, revocation and exchange | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-05 | `invalid_token`, `insufficient_scope` | UserInfo and other bearer endpoints, in `WWW-Authenticate` | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-06 | `invalid_dpop_proof`, `invalid_client_attestation` | DPoP and attestation | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-07 | `authorization_pending`, `slow_down`, `expired_token`, `invalid_binding_message` | Device flow and CIBA | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |
| OIDC-ERR-08 | `invalid_redirect_uri`, `invalid_client_metadata` | Client registration | `core/src/main/java/org/keycloak/OAuthErrorException.java` | default | vein | done |

## Count

```sh
for s in protocol.oidc.grants.OAuth2GrantTypeFactory authentication.ClientAuthenticatorFactory \
  protocol.oidc.TokenExchangeProviderFactory protocol.oidc.TokenIntrospectionProviderFactory \
  protocol.oidc.token.TokenPostProcessorFactory protocol.oidc.scope.ParameterizedScopeTypeProvider \
  crypto.SignatureProviderFactory crypto.ClientSignatureVerifierProviderFactory \
  crypto.CekManagementProviderFactory crypto.ContentEncryptionProviderFactory \
  crypto.HashProviderFactory protocol.ProtocolMapper \
  services.clientregistration.ClientRegistrationProviderFactory \
  services.clientregistration.policy.ClientRegistrationPolicyFactory; do
  echo "$(grep -cE '^org\.keycloak' services/src/main/resources/META-INF/services/org.keycloak.$s) $s"
done
grep -c '@JsonProperty' core/src/main/java/org/keycloak/protocol/oidc/representations/OIDCConfigurationRepresentation.java
```

| Source | Count | Rows |
|---|---|---|
| Grant types | 10 | 10 (OIDC-GRANT) |
| Client authenticators | 6 | 6 (OIDC-CAUTH) |
| Token exchange providers | 3 | 3 (OIDC-TX) |
| Introspection providers | 3 | 3 (OIDC-TOKEN) |
| Token post processors | 4 | 4: two in OIDC-TOKEN, `resource-indicators` in OIDC-REQ, `oid4vci` with the refresh token row |
| Parameterized scope types | 7 | 7 (OIDC-SCOPE) |
| Signature providers and client verifiers | 13 and 13 | 13 (OIDC-SIG), one row for each pair |
| Key management, content encryption, hashes | 7, 6 and 4 | 17 (OIDC-JWE) |
| Protocol mappers | 52 | 29 (OIDC-MAP) and 9 (OIDC-VCMAP) here, 14 in [saml.md](saml.md) |
| Client registration providers and policies | 4 and 9 | 4 (OIDC-REG) and 9 (OIDC-REGPOL) |
| Discovery fields | 60 | 60 (OIDC-DISC) |

`OIDCResponseMode` has 7 constants and OIDC-RM has 7 rows. `DEFAULT_RESPONSE_TYPES_SUPPORTED` has 8 values and OIDC-RT has 8 rows. `OAuthErrorException` has 29 codes, which OIDC-ERR groups into 8 rows. The claim and feature rows come from reading the classes that they name, because no list of them exists in the source.
