# vein

OpenID Connect and OAuth 2.0: which claims a user has for a client, the tokens that carry them, and the checks when a token comes back. This part knows no HTTP, draws no pages and logs nobody in. A caller does that and hands over what it knows. The endpoints are in namespaces of their own, and logging in is the work of [`antigen`](../antigen/README.md#logging-in).

## Endpoints

`vein.realm` answers what needs no login:

| Endpoint | Answer |
|---|---|
| `GET /realms/{realm}` | Name, RS256 key and addresses, for old clients |
| `GET /realms/{realm}/clients/{client_id}/redirect` | Sends a browser to the address of a client |
| `GET /realms/{realm}/protocol/openid-connect/certs` | The public keys, as a JSON Web Key Set |

`vein.doorstep` is the authorization endpoint:

| Endpoint | Answer |
|---|---|
| `GET` and `POST /realms/{realm}/protocol/openid-connect/auth` | The first page of a login, or the answer to the client |

It reads the parameters in `read`, where request objects and pushed requests plug in at `check_object`. `vein.Reception` is the part of OpenID Connect in a login: consent, the answer to the client, and what it hears when nobody logs in. `vein.borrow_plan(stay, client_id)` returns the plan of a client from memory, for every endpoint.

Each endpoint of `vein.realm` needs one database query for a realm in memory, and the redirect one more for the client. Start a new endpoint with [`hilum`](../hilum/README.md), and get the `Address` from `vein.realm.address_of(stay)`.

## What a caller does

1. Finds the client and authenticates it. `vein.plan.find(realm_id, client_id)` reads everything about the client that tokens need. Keep the plan in memory and use it while `plan.is_current()`, which takes one short query.
2. For a login, checks `vein.redirect.resolve`, then `vein.answer.check`, which looks at the response type and mode, the scopes, `nonce` and PKCE. A refusal from the first one goes on a page. The others go to the client through `vein.grant.deny`.
3. Authenticates the user and creates the user session with `marrow.session.create`. Asks for consent to the scopes that `vein.scope.to_consent` returns.
4. Puts the client into the session with `vein.session.enter`, then answers with `vein.grant.authorize`. A page for `form_post` escapes the fields of the answer for HTML.
5. Writes the event. A `Refusal` has the status, the body and the `error` of the event. An `Answer` has the claims of its tokens. Neither the answer to a login nor its fields belong in a log: they hold codes and tokens.

| Endpoint | Function |
|---|---|
| Token, `authorization_code` | `vein.grant.exchange` |
| Token, `refresh_token` | `vein.grant.refresh` |
| Token, `password` | `vein.grant.check_password` before the password, `vein.scope.check`, then steps 3 and 4 with `vein.grant.issue(.., .Password, ..)` |
| Token, `client_credentials` | `vein.scope.check`, `vein.session.service`, then `vein.grant.issue(.., .ClientCredentials, ..)` |
| UserInfo | `vein.check.read`, the plan of the client in `azp`, then `vein.check.user_info` |
| Introspection | `vein.check.introspection_token`, `vein.check.read`, the plan of the client in `azp`, then `vein.check.introspect` |
| Revocation | `vein.check.read`, then `vein.check.revoke` with the plan of the caller |
| Admin API | `vein.check.read`, the plan of the client in `azp`, then `vein.check.accept_admin`, which checks the audience and the scope `kc-admin-api`. The caller checks the roles. |

When `read` returns nothing or the client is gone, UserInfo answers `vein.check.stranger` and introspection answers `vein.check.inactive`. Errors other than a `Refusal` are the server's own: answer them with status 500 and log them.

`Address` holds the public address of the realm and the server, and that of the admin console. Times are milliseconds since 1970.

## Notes

The notes of a session carry what the login knew.

| Session | Note | Contents |
|---|---|---|
| Client | `iss` | The issuer at the time of the login |
| Client | `scope`, `response_type`, `nonce`, `claims`, `acr_values` | Parameters of the request, as they came |
| Client | `level-of-authentication` | The level that the login reached |
| Client | `SSO_AUTH` | `true` if the browser was logged in already |
| Client | `kc.org` | The id of the organization that the user chose |
| User | `AUTH_TIME` | When the user logged in, in seconds. The claim `auth_time` comes from it. |
| User | `authenticators-completed` | JSON with the id of each completed step and its time in seconds, for `amr` |
| User | `identity_provider` | The alias of the identity provider that the user came from |
| User | `IMPERSONATOR_ID`, `IMPERSONATOR_USERNAME` | The administrator who acts as the user |

When a client is in the session already, a new login overwrites the notes that it sets. The others stay, except `SSO_AUTH`.

A client that encrypts and has `use.jwks.url` on keeps its keys at an address. The caller reads them from there and puts them into `plan.client_keys`.

A client with a service account needs the client scope `service_account`. Whoever switches the account on gives it to the client.

## Rules

- A code works once, whichever replica gets it. A second use ends the client's session that the first one led to, also an offline one. When both uses come at the same moment, both can fail.
- With `revokeRefreshToken`, a refresh token works `refreshTokenMaxReuse` + 1 times across all replicas. One use more ends the client's session.
- What the server says in a claim always wins over a mapper with the same name.
- A mapper can add a role to a token. It gives nobody offline access, and no role of an administrator that the user does not have.
- Introspection answers for access and refresh tokens. Everything else is inactive. It names the organizations behind a scope only to a client that has this scope.
- A client with the pairwise mapper gets status 500 until the mapper has a salt and its redirect addresses share one host, or it names a sector.
- ML-DSA is used only when the client or realm names it and an administrator added such a key.
- A client that wants tokens bound to a certificate or a DPoP key gets none, because `vein` cannot bind them yet. Bound tokens that Keycloak made count only for introspection.

## Tests

`scripts/record-tokens.sh` asks Keycloak 26.8.4 in a container and writes `testdata`. The tests rebuild the same realm, repeat every request and compare each claim. `scripts/test-marrow.sh` runs them on PostgreSQL too.

`HEMLOCK_TOKEN_FILE=FILE blood test packages/vein -k "for Keycloak to check"` writes a token, and `scripts/record-tokens.sh accept FILE` shows it to Keycloak.

## Cost

With the plan and the keys in memory, for a user with nested groups and roles: a code exchange takes 6 round trips to the database, a refresh 5, with or without rotation, and UserInfo 5. `cost_tests.blood` prints the times and fails if the numbers grow.
