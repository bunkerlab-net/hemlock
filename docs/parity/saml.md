# SAML 2.0

This file covers Keycloak as a SAML identity provider. Keycloak as a service provider, which brokers to another identity provider, is in [federation.md](federation.md). The endpoints are in [http-endpoints.md](http-endpoints.md), group HTTP-SAML.

## Bindings


| ID | Binding | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-BIND-01 | HTTP-Redirect | Deflated message in the query; the signature covers the query string (`SigAlg`, `Signature`) | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-BIND-02 | HTTP-POST | Base64 message in a form that posts itself; signature inside the XML; see [conflicts.md](conflicts.md) | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-BIND-03 | HTTP-Artifact | `SAMLart` in the browser, then `ArtifactResolve` over SOAP; artifacts are single use | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-BIND-04 | SOAP | Artifact resolution and back-channel logout | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-BIND-05 | PAOS and ECP | Enhanced client profile: AuthnRequest over SOAP with HTTP Basic, flow `saml ecp` | `services/src/main/java/org/keycloak/protocol/saml/profile/ecp/SamlEcpProfileService.java` | default | artery | missing |
| SAML-BIND-06 | Artifact format | Type 4 artifact with SHA-1 of the entity id, or `saml.artifact.binding.identifier` | `services/src/main/java/org/keycloak/protocol/saml/DefaultSamlArtifactResolverFactory.java` | default | artery | missing |

## Requests and responses


| ID | Feature | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-MSG-01 | AuthnRequest | Reads `Issuer`, `AssertionConsumerServiceURL`, `ProtocolBinding`, `NameIDPolicy`, `ForceAuthn`, `IsPassive`, `Destination`, `RequestedAuthnContext` | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-MSG-02 | Subject in the request | A `NameID` in the request becomes the login hint | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-MSG-03 | Destination check | `Destination` must be this endpoint; default ports are normalized | `saml-core/src/main/java/org/keycloak/saml/validators/DestinationValidator.java` | default | artery | missing |
| SAML-MSG-04 | Requested level | `RequestedAuthnContext` with exact, minimum, maximum and better maps to a level through `acr.uri.map` and `acr.loa.map` | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-MSG-05 | Response | `Response` with one `Assertion`: subject confirmation, conditions, audience, `AuthnStatement`, attributes | `saml-core/src/main/java/org/keycloak/saml/SAML2LoginResponseBuilder.java` | default | artery | missing |
| SAML-MSG-06 | Error response | `Responder` or `Requester` with `NoPassive`, `AuthnFailed`, `RequestDenied`, `NoAuthnContext`, `InvalidNameIDPolicy` | `saml-core/src/main/java/org/keycloak/saml/SAML2ErrorResponseBuilder.java` | default | artery | missing |
| SAML-MSG-07 | IdP-initiated SSO | `/protocol/saml/clients/{name}` with a default `RelayState` | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-MSG-08 | IdP metadata | Entity descriptor with SSO, logout and artifact services for each binding, name id formats and signing keys; optionally signed | `services/src/main/java/org/keycloak/protocol/saml/IDPMetadataDescriptor.java` | default | artery | missing |
| SAML-MSG-09 | Client keys | From the uploaded certificate or from the client's metadata URL with a cache | `services/src/main/java/org/keycloak/protocol/saml/SamlMetadataKeyLocator.java`, `services/src/main/java/org/keycloak/protocol/saml/SamlMetadataPublicKeyLoader.java` | default | artery | missing |
| SAML-MSG-10 | SAML 1.1 | Off by default, see CFG-SPI in [configuration.md](configuration.md) | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocolFactory.java` | default | artery | missing |
| SAML-MSG-11 | Preprocessor SPI | Java hook that can change requests; no built-in implementation, see [conflicts.md](conflicts.md) | `services/src/main/java/org/keycloak/protocol/saml/preprocessor/SamlAuthenticationPreprocessorSpi.java` | default | artery | missing |

## Name id formats


| ID | `saml_name_id_format` | Value | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-NAMEID-01 | `username` | User name, format `unspecified`; the default | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-NAMEID-02 | `email` | Email address, format `emailAddress` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-NAMEID-03 | `transient` | New id for each login | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-NAMEID-04 | `persistent` | Stored id `saml.persistent.name.id.for.{client}`, or `.*`, generated as `G-<uuid>` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |

`saml_force_name_id_format` makes the client's format win over the request.

## Logout


| ID | Variant | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-LOGOUT-01 | Logout by the client | `LogoutRequest` over redirect, POST, artifact or SOAP; ends the whole session | `services/src/main/java/org/keycloak/protocol/saml/SamlService.java` | default | artery | missing |
| SAML-LOGOUT-02 | Front-channel logout | Redirects the browser to each SAML client in turn | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-LOGOUT-03 | Back-channel logout | SOAP `LogoutRequest` to `saml_single_logout_service_url_soap`, or POST to the client's admin URL | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-LOGOUT-04 | Session index | `SessionIndex` is `{session id}::{client id}` | `services/src/main/java/org/keycloak/protocol/saml/SamlSessionUtils.java` | default | artery | missing |
| SAML-LOGOUT-05 | Propagation order | SAML and OIDC clients of one session are logged out together | `services/src/main/java/org/keycloak/services/managers/AuthenticationManager.java` | default | artery | missing |

## Signature and encryption


| ID | Signature algorithm | URI | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-SIG-01 | `RSA_SHA256` | `http://www.w3.org/2001/04/xmldsig-more#rsa-sha256`; the default | `saml-core/src/main/java/org/keycloak/saml/SignatureAlgorithm.java` | default | artery | missing |
| SAML-SIG-02 | `RSA_SHA256_MGF1` | `http://www.w3.org/2007/05/xmldsig-more#sha256-rsa-MGF1` | `saml-core/src/main/java/org/keycloak/saml/SignatureAlgorithm.java` | default | artery | missing |
| SAML-SIG-03 | `RSA_SHA512` | `http://www.w3.org/2001/04/xmldsig-more#rsa-sha512` | `saml-core/src/main/java/org/keycloak/saml/SignatureAlgorithm.java` | default | artery | missing |
| SAML-SIG-04 | `RSA_SHA512_MGF1` | `http://www.w3.org/2007/05/xmldsig-more#sha512-rsa-MGF1` | `saml-core/src/main/java/org/keycloak/saml/SignatureAlgorithm.java` | default | artery | missing |
| SAML-SIG-05 | `RSA_SHA1` | `http://www.w3.org/2000/09/xmldsig#rsa-sha1`; for old clients | `saml-core/src/main/java/org/keycloak/saml/SignatureAlgorithm.java` | default | artery | missing |
| SAML-SIG-06 | `DSA_SHA1` | `http://www.w3.org/2000/09/xmldsig#dsa-sha1`; for old clients | `saml-core/src/main/java/org/keycloak/saml/SignatureAlgorithm.java` | default | artery | missing |


| ID | Option | Values | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-CRYPT-01 | Canonicalization | Exclusive and inclusive C14N 1.0, each with or without comments; exclusive is the default | `services/src/main/java/org/keycloak/protocol/saml/SamlClient.java` | default | artery | missing |
| SAML-CRYPT-02 | Key name in `KeyInfo` | `KEY_ID`, `CERT_SUBJECT` or `NONE` | `saml-core/src/main/java/org/keycloak/saml/common/util/XmlKeyInfoKeyNameTransformer.java` | default | artery | missing |
| SAML-CRYPT-03 | Key info extension | Key id in an `Extensions` element for redirect-binding signatures | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-CRYPT-04 | Content encryption | AES-128, 192 and 256 in GCM or CBC; AES-256-GCM is the default | `saml-core/src/main/java/org/keycloak/saml/BaseSAML2BindingBuilder.java` | default | artery | missing |
| SAML-CRYPT-05 | Key transport | `RSA-OAEP-11`, `RSA-OAEP-MGF1P`, `RSA1_5` | `services/src/main/java/org/keycloak/protocol/saml/SAMLEncryptionAlgorithms.java` | default | artery | missing |
| SAML-CRYPT-06 | OAEP digest | SHA-1, SHA-256, SHA-512 | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-CRYPT-07 | OAEP mask generation | MGF1 with SHA-1, 224, 256, 384 or 512 | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-CRYPT-08 | Decryption | Encrypted assertions, name ids and requests from clients and providers | `services/src/main/java/org/keycloak/protocol/saml/SAMLDecryptionKeysLocator.java`, `saml-core/src/main/java/org/keycloak/saml/processing/core/util/XMLEncryptionUtil.java` | default | artery | missing |
| SAML-CRYPT-09 | XML safety | No DTDs or external entities; signature reference checks against wrapping attacks | `saml-core/src/main/java/org/keycloak/saml/common/util/DocumentUtil.java`, `saml-core/src/main/java/org/keycloak/saml/processing/core/util/XMLSignatureUtil.java` | default | artery | missing |

## Protocol mappers


| ID | Mapper id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-MAP-01 | `saml-role-list-mapper` | All roles in one attribute, or one attribute for each role | `services/src/main/java/org/keycloak/protocol/saml/mappers/RoleListMapper.java` | default | artery | missing |
| SAML-MAP-02 | `saml-role-name-mapper` | Rename a role | `services/src/main/java/org/keycloak/protocol/saml/mappers/RoleNameMapper.java` | default | artery | missing |
| SAML-MAP-03 | `saml-hardcode-role-mapper` | Fixed role | `services/src/main/java/org/keycloak/protocol/saml/mappers/HardcodedRole.java` | default | artery | missing |
| SAML-MAP-04 | `saml-hardcode-attribute-mapper` | Fixed attribute | `services/src/main/java/org/keycloak/protocol/saml/mappers/HardcodedAttributeMapper.java` | default | artery | missing |
| SAML-MAP-05 | `saml-user-attribute-mapper` | User attribute to a SAML attribute | `services/src/main/java/org/keycloak/protocol/saml/mappers/UserAttributeStatementMapper.java` | default | artery | missing |
| SAML-MAP-06 | `saml-user-property-mapper` | User property to a SAML attribute | `services/src/main/java/org/keycloak/protocol/saml/mappers/UserPropertyAttributeStatementMapper.java` | default | artery | missing |
| SAML-MAP-07 | `saml-user-session-note-mapper` | Session note to a SAML attribute | `services/src/main/java/org/keycloak/protocol/saml/mappers/UserSessionNoteStatementMapper.java` | default | artery | missing |
| SAML-MAP-08 | `saml-group-membership-mapper` | Groups to a SAML attribute | `services/src/main/java/org/keycloak/protocol/saml/mappers/GroupMembershipMapper.java` | default | artery | missing |
| SAML-MAP-09 | `saml-audience-mapper` | Add an audience | `services/src/main/java/org/keycloak/protocol/saml/mappers/SAMLAudienceProtocolMapper.java` | default | artery | missing |
| SAML-MAP-10 | `saml-audience-resolve-mapper` | Add every client whose roles are in the assertion | `services/src/main/java/org/keycloak/protocol/saml/mappers/SAMLAudienceResolveProtocolMapper.java` | default | artery | missing |
| SAML-MAP-11 | `saml-user-attribute-nameid-mapper` | User attribute as the name id for one format | `services/src/main/java/org/keycloak/protocol/saml/mappers/UserAttributeNameIdMapper.java` | default | artery | missing |
| SAML-MAP-12 | `saml-organization-membership-mapper` | Organizations to a SAML attribute | `services/src/main/java/org/keycloak/organization/protocol/mappers/saml/OrganizationMembershipMapper.java` | default | artery | missing |
| SAML-MAP-13 | `saml-organization-group-membership-mapper` | Organization groups to a SAML attribute | `services/src/main/java/org/keycloak/organization/protocol/mappers/saml/OrganizationGroupMembershipMapper.java` | default | artery | missing |
| SAML-MAP-14 | `saml-authn-context-class-ref-mapper` | `AuthnContextClassRef` from the reached level | `services/src/main/java/org/keycloak/protocol/saml/mappers/AuthnContextClassRefMapper.java` | default | artery | missing |

## Client attributes


| ID | Attributes | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-ATTR-01 | `saml_assertion_consumer_url_post`, `saml_assertion_consumer_url_redirect`, `saml_artifact_binding_url` | Where the response goes for each binding | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-ATTR-02 | `saml_single_logout_service_url_post`, `..._redirect`, `..._artifact`, `..._soap` | Where logout messages go | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-ATTR-03 | `saml_artifact_resolution_service_url` | Artifact resolution at the client | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-ATTR-04 | `saml_idp_initiated_sso_url_name`, `saml_idp_initiated_sso_relay_state` | IdP-initiated SSO | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocol.java` | default | artery | missing |
| SAML-ATTR-05 | `saml_name_id_format`, `saml_force_name_id_format` | Name id | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-06 | `saml.server.signature`, `saml.assertion.signature`, `saml.client.signature` | Sign the document, sign the assertion, require client signatures | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-07 | `saml.signature.algorithm`, `saml_signature_canonicalization_method`, `saml.server.signature.keyinfo.ext`, `saml.server.signature.keyinfo.xmlSigKeyInfoKeyNameTransformer` | Signature format | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-08 | `saml.encrypt`, `saml.encryption.algorithm`, `saml.encryption.keyAlgorithm`, `saml.encryption.digestMethod`, `saml.encryption.maskGenerationFunction` | Encryption | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-09 | `saml.signing.certificate`, `saml.signing.private.key`, `saml.encryption.certificate`, `saml.encryption.private.key` | Client keys | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-10 | `saml.useMetadataDescriptorUrl`, `saml.metadataDescriptorUrl`, `saml.descriptor.cache.seconds` | Client keys from metadata | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-11 | `saml.force.post.binding`, `saml.artifact.binding`, `saml.artifact.binding.identifier`, `saml.allow.ecp.flow` | Binding choice | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |
| SAML-ATTR-12 | `saml.authnstatement`, `saml.onetimeuse.condition`, `saml.assertion.lifespan` | Assertion content | `services/src/main/java/org/keycloak/protocol/saml/SamlConfigAttributes.java` | default | artery | missing |

## Client installation files

The admin API offers these at HTTP-CLI-05, for SAML, OIDC and Docker clients.


| ID | Provider id | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| SAML-INST-01 | `saml-sp-descriptor` | SP metadata XML | `services/src/main/java/org/keycloak/protocol/saml/installation/SamlSPDescriptorClientInstallation.java` | default | artery | missing |
| SAML-INST-02 | `keycloak-saml` | `keycloak-saml.xml` for the SAML adapter | `services/src/main/java/org/keycloak/protocol/saml/installation/KeycloakSamlClientInstallation.java` | default | artery | missing |
| SAML-INST-03 | `keycloak-saml-subsystem` | WildFly subsystem XML | `services/src/main/java/org/keycloak/protocol/saml/installation/KeycloakSamlSubsystemInstallation.java` | default | artery | missing |
| SAML-INST-04 | `keycloak-saml-subsystem-cli` | WildFly CLI commands | `services/src/main/java/org/keycloak/protocol/saml/installation/KeycloakSamlSubsystemCliInstallation.java` | default | artery | missing |
| SAML-INST-05 | `mod-auth-mellon` | ZIP with metadata and keys for Apache | `services/src/main/java/org/keycloak/protocol/saml/installation/ModAuthMellonClientInstallation.java` | default | artery | missing |
| SAML-INST-06 | `keycloak-oidc-keycloak-json` | `keycloak.json` | `services/src/main/java/org/keycloak/protocol/oidc/installation/KeycloakOIDCClientInstallation.java` | default | vein | missing |
| SAML-INST-07 | `keycloak-oidc-jboss-subsystem` | WildFly OIDC subsystem XML | `services/src/main/java/org/keycloak/protocol/oidc/installation/KeycloakOIDCJbossSubsystemClientInstallation.java` | default | vein | missing |
| SAML-INST-08 | `keycloak-oidc-jboss-subsystem-cli` | WildFly OIDC CLI commands | `services/src/main/java/org/keycloak/protocol/oidc/installation/KeycloakOIDCJbossSubsystemClientCliInstallation.java` | default | vein | missing |
| SAML-INST-09 | `docker-v2-variable-override` | Docker registry environment variables | `services/src/main/java/org/keycloak/protocol/docker/installation/DockerVariableOverrideInstallationProvider.java` | disabled | capillary | missing |
| SAML-INST-10 | `docker-v2-registry-config-file` | Docker registry configuration | `services/src/main/java/org/keycloak/protocol/docker/installation/DockerRegistryConfigFileInstallationProvider.java` | disabled | capillary | missing |
| SAML-INST-11 | `docker-v2-compose-yaml` | ZIP with a Compose file and certificates | `services/src/main/java/org/keycloak/protocol/docker/installation/DockerComposeYamlInstallationProvider.java` | disabled | capillary | missing |

## Count

```sh
cd services/src/main/resources/META-INF/services
grep -E '^org\.keycloak' org.keycloak.protocol.ProtocolMapper | wc -l
grep -cE 'saml' org.keycloak.protocol.ProtocolMapper
grep -cE '^org\.keycloak' org.keycloak.protocol.ClientInstallationProvider
```

The three commands print 52, 14 and 11. SAML-MAP has 14 rows and SAML-INST has 11. The other 38 mappers are in [oidc.md](oidc.md). `SignatureAlgorithm` has 6 constants, and SAML-SIG has 6 rows. SAML-ATTR groups 38 client attributes into 12 rows: 28 from `SamlConfigAttributes` and 10 from `SamlProtocol`.
