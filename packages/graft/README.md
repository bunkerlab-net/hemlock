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
| Address of an email | It counts as verified only if `trustEmail` is on and the provider does not deny it. What somebody types on the page with the profile never does |

A call to a provider has 10 seconds and takes 1 MiB. Its keys come from `vein.keyring`, which asks again when a token names a new key.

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

## Tests

`packages/heart/src/graft_tests.blood` has a provider that says whatever a test wants. The walks `graft`, `guest` and `kinship` come from a real Keycloak, with one realm as the provider of another: see `scripts/walks-grafts.sh`.
