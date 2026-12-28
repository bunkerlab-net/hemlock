# `graft`

Logins at other servers. A user goes to an identity provider, and comes back with an answer that this package checks. The LDAP client is in [`trocar`](../trocar/README.md).

## How a login goes

1. The login page, `kc_idp_hint` or the step `identity-provider-redirector` sends the browser to `/realms/{realm}/broker/{alias}/login`. `graft.broker.voyage.depart` writes the address of the provider, with a `state`, a `nonce` and the PKCE challenge. What the login has to remember stays in its login session in the database, so any replica can take the answer.
2. The provider sends the browser to `/realms/{realm}/broker/{alias}/endpoint`. `graft.broker.voyage.land` asks the token endpoint and UserInfo, checks everything, and makes an `antigen.guest.Guest`.
3. `graft.broker.reception` looks for the user who is linked to this account. That user is logged in.
4. For anybody else, `antigen` runs the flow for a first login. It ends at `/broker/after-first-broker-login`, which links the account to the user whom the flow has proved.
5. If the provider wants another flow behind each login, that one ends at `/broker/after-post-broker-login`.

## What an answer has to pass

| Part | Rule |
|---|---|
| `state` | It names the login. The code in it works once, only in the browser that has the login, and only at the provider to which the login has sent it |
| `iss` in the address | If the provider sends it, it is one of the issuers in the settings |
| ID token | Its signature fits a key of the provider, unless `validateSignature` is off. A shared secret never signs for a provider |
| Its claims | Issuer, audience, `azp`, times, `nonce`, and `at_hash` if it is there |
| UserInfo | It speaks about the same `sub` as the ID token |
| Address of an email | A user gets it as verified only if `trustEmail` is on and the provider does not deny it. What somebody types on the page with the profile never counts. The step `idp-auto-link` takes the word of the provider or `trustEmail`, and never an address that the provider itself calls unchecked. In a realm where people register themselves, the account must have verified the address too |

A call to a provider has 10 seconds and takes 1 MiB. Its keys come from `vein.keyring`, which asks again when a token names a new key.

An answer of a SAML provider has to pass these:

| Part | Rule |
|---|---|
| Signature | With `validateSignature`, the provider signs the whole message or the assertion. Only what it signed says who somebody is. The keys come from `signingCertificate`, or from the metadata with `useMetadataDescriptorUrl`, and never from the message. A certificate that has run out does not count. A message in the address bar is always signed as a whole |
| `RelayState` | It names the login, like `state` above |
| `InResponseTo` | It names the request that the login sent |
| `Destination`, `Recipient` | They are the address of this provider. A signed message must have a `Destination` |
| `Issuer` | It is `idpEntityId`, in the message and in the assertion |
| Conditions | The audience is `entityId`, or the issuer of the realm without one. The times hold, with `allowedClockSkew` |
| Assertion | It counts once in the whole cluster |

An answer that nobody asked for only counts at `/broker/{alias}/endpoint/clients/{name}`, where a SAML client has this name in `saml_idp_initiated_sso_url_name`.

A login that waits for a provider holds a worker, so it takes a place of `trocar.Clamp` first, which password hashes share. One provider gets at most half of the places, and all other servers together three quarters. Whoever finds none sees a page with status 503, and can load it again, because the code of the login is not used up yet.

## Kinds and mappers

| Kind | What is different |
|---|---|
| `oidc` | The rules above |
| `keycloak-oidc` | The access token is a JWT and is checked too, so mappers can read its claims and roles |
| `oauth2` | There is no ID token. The answer of `userInfoUrl` says who it is, and the settings name its claims |
| `saml` | SAML 2.0, with redirects, forms and artifacts. `vein.saml` signs, reads metadata and keeps keys for it, as it does for SAML clients. `principalType` says which part of the assertion is the user |
| `google`, `linkedin-openid-connect`, `gitlab` | Their addresses are fixed, and they send an ID token. The signature of the first two always counts. Google lets in only the domains in `hostedDomain`. GitLab says who somebody is at an endpoint of its own |
| `github`, `facebook`, `paypal`, `microsoft`, `stackoverflow`, `bitbucket`, `openshift-v4`, `instagram` | Their addresses are fixed, or follow from `baseUrl`, `apiUrl`, `tenantId` or `sandbox`. Each has a profile in a form of its own. `instagram` is off unless the feature `instagram-broker` is on |
| `twitter` | OAuth 1.0a. The realm signs each request, and the login remembers the token that it got before the browser left |

Whatever is stored as an address of a known provider does not count: `Brand.settle` puts the right ones over it for each login.

Mappers run twice: before anybody looks for the user, and in the transaction that stores the login. `FORCE` follows the provider at each login, `IMPORT` only fills a new user, and `LEGACY` takes roles away without giving any. A role or group with rights over the realm needs `allowAdminRoleMapping`. A mapper cannot give a user the name or the address of somebody else: the old one stays, and the log says so. If a mapper sets another address, the provider's word that it has checked an address does not count for it.

The mapper `saml-xpath-attribute-idp-mapper` has XPath 1.0 without variables, `id` and `lang`. An expression looks at 200,000 nodes at most.

## After the login

| What | How it goes |
|---|---|
| Logout here | The session ends first. Then the provider hears of it: from this server with `backchannelSupported`, and otherwise from the browser on its way. A provider that does not answer holds nobody up. The way back, `/broker/{alias}/endpoint/logout_response`, carries what the client asked for, sealed in `state` |
| Logout at the provider | A logout token at `/protocol/openid-connect/logout/backchannel-logout`, or `k_logout` from a Keycloak, ends the sessions that came from there. The signature always counts, also without `validateSignature` |
| The same with SAML | A `LogoutRequest` goes there from this server or in the browser, and the answer comes back to `/broker/{alias}/endpoint`. One from the provider ends all sessions that it names. If the settings ask for no signature, it only ends the session in the browser that brings it |
| Kept tokens | `/broker/{alias}/token` gives them to a client whose access token has the role `read-token` of the client `broker`. It renews them `minValidityToken` seconds before they run out. Of two renewals at once, one is kept |
| Metadata | `/broker/{alias}/endpoint/descriptor` and the export in the admin API say what a SAML provider has to know about the realm |
| Links | `kc_action=idp_link:ALIAS` asks the user, goes to the provider, and links the account that comes back, unless somebody else has it. The older address `/broker/{alias}/link` is off, as in a new Keycloak |

When the first login runs `idp-add-organization-member`, it adds the user to an organization. An invitation that began the login decides which one, if it has the address of the account.
Otherwise it is the organization that the login is for: the one behind the address on the first page, the one with the domain of the address at the provider, or the only one of the provider. If none of these names one, all organizations of the provider count.
The link sets the type of membership. An account that another organization manages does not become managed a second time.
For an organization with domains, the address must match a domain. The user must also prove the address unless the provider has verified it.
While an organization or the switch `organizationsEnabled` is off, the accounts that it manages count as disabled.

## To add a provider

Add its kind to `graft.broker.Kind`, and say in `graft.broker.voyage` where the browser goes and what comes back: a `Guest`. The flows, the mappers, the links and the session are the same for all of them.

## Files

| File | Content |
|---|---|
| `broker.blood` | The kinds of providers, and their settings |
| `broker_counter.blood` | The endpoints |
| `broker_state.blood` | The `state`, in the form of Keycloak |
| `broker_voyage.blood` | To the provider and back |
| `broker_seal.blood` | How the realm proves who it is: `clientAuthMethod` |
| `broker_token.blood` | Tokens of the provider |
| `broker_reception.blood` | Who a guest is here, and the link |
| `broker_mapper.blood` | What mappers do with the claims |
| `broker_farewell.blood` | Logouts that begin at a provider. `vein.farewell` and `vein.parting` have those that begin here |
| `broker_stash.blood` | Kept tokens |
| `broker_saml.blood` | What a SAML provider is asked, and which answers count |
| `broker_saml_counter.blood` | Where SAML messages arrive |
| `broker_saml_parting.blood` | Logouts with a SAML provider |
| `broker_social.blood` | The known providers: addresses, and who somebody is |
| `broker_twitter.blood` | OAuth 1.0a for Twitter |
| `xpath.blood` | XPath for a mapper |

## Tests

`packages/heart/src/graft_tests.blood` has a provider that says whatever a test wants. `graft_address_tests.blood` is about addresses, `graft_seal_tests.blood` about `clientAuthMethod` and new keys, `graft_social_tests.blood` about the known providers, `graft_workload_tests.blood` about Kubernetes and SPIFFE, and `graft_farewell_tests.blood` about what follows a login. The walks `graft`, `guest`, `kinship`, `heirloom` and `severance` come from a real Keycloak, with one realm as the provider of another: see `scripts/walks-grafts.sh`.

For SAML, `graft_saml_tests.blood` has two realms that log in and out at each other over every binding, and `graft_saml_refusal_tests.blood` has a provider with answers that must not count. `scripts/test-saml-broker.sh` uses SimpleSAMLphp as the provider.
