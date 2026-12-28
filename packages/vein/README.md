# vein

OpenID Connect and OAuth 2.0: which claims a user has for a client, the tokens that carry them, and the checks when a token comes back. This part knows no HTTP, draws no pages and logs nobody in. A caller does that and hands over what it knows. The endpoints are in namespaces of their own, and logging in is the work of [`antigen`](../antigen/README.md#logging-in).

## Endpoints

Addresses are below `/realms/{realm}`, and `…` stands for `protocol/openid-connect`.

| Namespace | Addresses | Answers |
|---|---|---|
| `vein.realm` | the realm itself, `clients/{client_id}/redirect`, `…/certs` | The realm for old clients, the way to a client, the public keys |
| `vein.doorstep` | `…/auth` | The first page of a login, or the answer to the client |
| `vein.counter` | `…/token`, `…/token/introspect`, `…/userinfo`, `…/revoke`, `clients-managements/*` | Tokens for codes, refresh tokens, passwords and clients themselves, and what is known about a token. The password is in `vein.direct` |
| `vein.discharge` | `…/logout`, `…/logout/logout-confirm`, `…/logout/backchannel-logout` | The end of a session. The pages for browsers are in `vein.parting` |
| `vein.window` | `…/login-status-iframe.html`, `…/3p-cookies/*`, `…/oauth/oob` | Pages for frames, and the page that shows a code |
| `vein.push` | `…/ext/par/request` | An address for a request that a client pushes before the browser comes |
| `vein.panel` | `…/auth/device`, `device`, `device/status` | Codes for devices without a browser, and the pages where their users enter them |
| `vein.pager` | `…/ext/ciba/auth`, `…/ext/ciba/auth/callback` | Logins that a client begins for a user, who agrees on a phone |
| `vein.registration` | `clients-registrations/*` | Create, read, update and delete clients, or get their adapter configuration |
| `vein.signboard` | `.well-known/*` | Discovery |
| `vein.account` | `account`, `account/v1alpha1` and the paths below them | Your profile, credentials, sessions, devices, applications, consents, groups and linked accounts |

Start a new endpoint with [`hilum`](../hilum/README.md), and get the `Address` from `vein.realm.address_of(stay)`.

- **A login:** `vein.doorstep` gets the parameters from `vein.petition`. `vein.Reception` is the part of OpenID Connect in a login: consent, the answer to the client, and what it hears when nobody logs in.
- **A client:** `vein.borrow_plan(stay, client_id)` returns its plan from memory, for every endpoint.
- **Which client asks:** `vein.counter.identify(stay, form, report, now)` finds the client and checks its proof in the way that its flow allows. It returns the plan, which the caller releases. An assertion works once across all replicas.
- **A new grant** needs a row in `GRANTS` of `counter.blood`. Discovery reads that table.
- **A password** goes through the direct grant flow with `antigen.direct`. A refusal there has written its event. The session, the client in it, the tokens and the event are stored together, so a client that may not have offline tokens leaves nothing behind.
- **Discovery** names an endpoint if the server has a route for it, and with the login page and the logout page everything that needs them. So it needs no change when a package connects its routes.

An invitation for a new account uses `GET /realms/{realm}/protocol/openid-connect/registrations`.
The `token` parameter binds the address on the form to the invitation.
The new account is a managed member with a local password. Registration leaves `emailVerified` set to `false`.

### Organization scopes

Ask for `organization` to let a member choose one organization after signing in. If a choice is needed, `prompt=none` returns `interaction_required`.
Use `organization:alias` to name one membership, or `organization:*` for all enabled memberships.
The default mapper puts a list of aliases in the `organization` claim of access and ID tokens.
A refresh token identifies the selected organization by alias. The server checks membership again on refresh.

### Account API

Open `/realms/{realm}/account/` in a browser to edit your personal information. Select **Save** to keep changes or **Cancel** to restore your saved details. If your realm supports more than one language, select your language at the top of the page. Use HTTPS or a loopback address. The `account-console` client uses the authorization code flow with PKCE. Closing the page discards its tokens.

Open **Signing in** to see your credentials or set up another way to sign in. To change your password or remove an authenticator, follow the instructions on the sign-in page.

Open **Device activity** to check where you signed in and which applications use each session. Select **Sign out** for a session you don't recognize. **Sign out all devices** ends your current session too.

Open **Linked accounts** to find a provider and link your login there to this account. Select **Unlink account** to remove a link. Keep another way to sign in.

Open **Applications** to see which applications you use. Select an application's details to check what you shared. **Remove access** revokes your consent. **End application session** signs you out of that application.

Open **Groups** to see your groups and their parent groups. Turn on **Direct membership** to see only the groups you joined directly.

Send `Accept: application/json` and a bearer token for the `account` audience to `GET /realms/{realm}/account`. The token must belong to a user in this realm. The `view-profile` role of `account` lets you read your profile. To change it, send the profile as JSON with `POST` and the `manage-account` role. The user profile settings decide which fields you can read and change.

If the realm has `organizationsEnabled` set to `true`, `GET account/organizations` lists your organizations and their domains. You need `view-profile` or `manage-account`.

Use `GET account/sessions/devices` to see the devices where you signed in. `DELETE account/sessions` signs out the other sessions. Add `?current=true` to end this session too.

To link an identity provider, start a login with `kc_action=idp_link:ALIAS`. To remove a credential, use `kc_action=delete_credential:ID`. The sign-in pages ask for the proof the realm requires. `GET account/credentials` lists the actions for adding and updating credentials.

### SAML single sign-on

Use `/realms/{realm}/protocol/saml/descriptor` for the identity provider metadata. The entity ID is the realm URL.
Register a client with protocol `saml` and the service provider's entity ID as its client ID. Register its assertion consumer URLs as redirect URIs. Set `saml_assertion_consumer_url_post` or `saml_assertion_consumer_url_redirect` for requests without a URL. Set `saml_idp_initiated_sso_url_name` to give the client a login link at `/realms/{realm}/protocol/saml/clients/{name}`.

The login uses the realm's browser flow and the same session as OpenID Connect. Signed requests need a destination. To require signatures, set `saml.client.signature` and supply the service provider certificate in `saml.signing.certificate` or enable its metadata URL. Choose the NameID and map attributes on the client or its default scopes. The POST page has a button for browsers that block scripts.

An enhanced client can use HTTP Basic with a SOAP request when `saml.allow.ecp.flow` is on. The realm's `saml ecp` flow checks its credentials. The artifact binding sends a handle through the browser. The client exchanges it once at `/realms/{realm}/protocol/saml/resolve`.

Logout ends the shared session. Each SAML front-channel client receives a logout request in turn. Back-channel clients receive a SOAP request if they have a SOAP address, or a POST otherwise.

Some settings refuse the login before the user sees a page: a certificate that has expired or isn't valid yet, `RSA_SHA1` for signatures, RSA 1.5 for encryption, and an address that is neither `http` nor `https`. With `saml.useMetadataDescriptorUrl`, Hemlock reads the client's keys from its metadata address at most once a minute. While that server is away, the last copy counts for a day. In a document about several entities, only the one with the client's ID counts.

To check both directions of sign-in and logout, run `scripts/test-saml.sh` with Docker available. It starts Hemlock and a temporary SimpleSAMLphp service provider on loopback ports. To compare browser and SOAP messages with Keycloak, run `scripts/conformance.sh --only saml`.

### Requests that a client signs or pushes

`vein.petition.read` puts together what a client asks for: the parameters of the address, a request object from `request` or `request_uri`, and a pushed request. The address has the least to say. A request object can be signed, sealed for the realm, or both, and its `exp` and `nbf` count. The realm needs a key for encryption before a client can seal one. An address in `request_uri` has to fit the client's `request.uris`. The call takes up to 5 seconds, so never read a petition in a transaction.

`vein.push` checks a request like `vein.doorstep`, writes it down and returns its address. The browser can use the address for `parRequestUriLifespan` seconds, 60 by default. A login that began in time may take longer. The one that ends first uses the request up, so each address leads to one code, whichever replica answers.

### Bound tokens

A token belongs to a key or a certificate if its claim `cnf` names one. `vein.proof` binds tokens and checks them:

- `of_request` reads the proof of the header `DPoP` (RFC 9449) and the certificate of the client (RFC 8705) where a request asks for tokens. `of_token` does the same for a request that brings an access token, here and in the admin API.
- Hand the `Proof` on to `vein.grant` and `vein.check`. Without one, they refuse every bound token.
- A proof works once across all replicas, for 10 seconds, with 15 seconds of tolerance for the clock of the client. Each one is a small row in `single_use_object`, which the next cleaning removes, so a busy server keeps the proofs of 15 minutes.
- A proof names one of the addresses that discovery names. A server with one name for browsers and another one in the cluster takes both.
- The certificate comes from a trusted proxy, as for the login of a client.
- A refresh token belongs to the certificate for every client that wants this, and to the key only for a public client. Another client proves who it is at each refresh.
- Introspection and revocation ask nobody for a proof, because the client that asks may not be the one with the key. Introspection shows `cnf`.

### Token exchange

A client with `standard.token.exchange.enabled` brings an access token of which it is in the audience, and gets one of its own for the same user (`vein.trade`, RFC 8693). `audience` limits who the new token is for, and the roles in it. It ends with the old one, unless the client may have longer ones.

A client that is not in the session stays a guest: `Login.is_guest` is on, the id of its token starts with `nt` or `ft`, and only the session has to be alive for the token to count. A refresh token puts the client into the session. The note `token_exchange_subject_client…` in its part names the client that had the first token. Whoever takes a token of that client back, or ends its part of the session, ends this one too.

An identity provider of the realm can vouch for others with a signed assertion (RFC 7523). `vein.witness` finds the provider by its issuer, and checks the signature, the times, and that nobody has used the assertion before.

- **For a client** (`federated-jwt`, in `vein.badge`): the provider has `supportsClientAssertions`. The client names the provider in `jwt.credential.issuer`, and what it is called there in `jwt.credential.sub`.
- **For a workload** (also `federated-jwt`): a provider of the type `kubernetes` vouches for service accounts of its cluster. Its keys are where the cluster says, or at `issuerDiscoveryUrl`, which is asked when the provider is saved. A provider of the type `spiffe` vouches for the identities in its `trustDomain`, with the keys at `bundleEndpoint`. It needs the feature `spiffe` and the assertion type `jwt-spiffe`.
- **For a user** (`vein.trade.vouched`): the provider has `jwtAuthorizationGrantEnabled` or is of the kind `jwt-authorization-grant`, and the client has `oauth2.jwt.authorization.grant.enabled` and names it. The user must be linked to the account at the provider. There is no refresh token, and nothing about the login is stored.

### Users who agree elsewhere

A device shows a code, and its user enters it in a browser (`vein.panel`, RFC 8628). Or a client names a user, and the server asks them on their phone (`vein.pager`, OpenID Connect CIBA). In both cases the client asks the token endpoint until the user has answered. `vein.vigil` keeps such a wait:

- It has two names, one for the client and one for the side of the user. The database has only digests of them.
- All replicas together let a client ask once in each interval. Any other question gets `slow_down`.
- One answer of the user counts, and one request gets the tokens.
- For 10 seconds and one interval after the end, the client hears `expired_token`. After that nobody knows the code.

For a device, `vein.Reception` always asks the user for consent, also for a client that needs none, because the page names the client behind the code. The answer is stored together with the session and its event. A level or an action that the device asks for (`acr_values`, `claims`, `kc_action`) counts for the login of the user. For a phone, the level goes to the authentication channel, at least the lowest one of the client.

For a phone, the server calls the authentication channel, a server of the administrator with the address in `Desk.channel`. Without one, discovery does not name CIBA. The bearer token of that call is good for one callback, and for nothing else. If it comes again, the wait ends and nobody gets in. A client with the mode `ping` hears from `ciba.backchannel.client.notification.endpoint` when to ask. The session begins when the client gets its tokens. The notes `ciba_backchannel_request_param_…` and `ciba_callback_response_param_…` of the client session have what the client and the channel sent besides the usual.

Each client can have five CIBA requests waiting at once for the same user, and all clients of the realm together can have 20. The next request gets HTTP 429 with `slow_down`, and a client asks again later. An answer, a failed delivery or the end of the waiting time frees a place.

### Client policies

Enable a policy in the realm and name one or more profiles. Each condition can match, fail or have no say about that request. At least one must match and none may fail. In strict mode they all have to match. Executors run in the order of the selected profiles. A policy with an unavailable executor refuses the matching request, and policies that nobody can read refuse every request.

A change of a client is weighed twice. Before the change, the conditions see the client as it is stored, so leaving a setting out of the request changes nothing. After it, they see the result. A partial import runs no policies. `client-updater-source-host` and the registration rule `trusted-hosts` compare the address of the caller with those that the name server gives for each host. Hemlock looks up no names for addresses, so for the sender an entry such as `*.example.com` fits nobody. For the addresses of a client it does.

`fapi-1-baseline` checks the session parameter, PKCE, client authentication and URLs. It also asks for consent and restricts the scopes available to the client. Use HTTPS callbacks, a nonce with `openid`, and a code challenge with `S256`.

`auth-flow-enforcer` selects a browser flow for one login. It takes priority over a client's own flow. A second tab has its own selection. If the flow disappears or the realm's policies change before the user finishes, start a new login. A lower-level single sign-on session still needs proof. Only the chosen flow can supply its level, and the client can require a higher one.

`may-act` refuses access tokens with the claim `may_act`. Hemlock has no delegated token exchange, so it can check no names in that claim. Policies that require SAML requests or client ID metadata documents refuse matching requests until the server can process those protocols.

### Client registration

Use `POST /admin/realms/{realm}/clients-initial-access` with `count` (default 1), `expiration` in seconds (default 0, no expiry) and optional `webOrigins`. Only this answer contains the token. Send it as a bearer token to `clients-registrations/openid-connect` with OpenID Connect client metadata, or to `clients-registrations/default` with Keycloak JSON. Only a successful registration uses up one count. The realm's registration components decide who else may register. A new realm requires a trusted host for anonymous registrations and has none on its list.

Use the returned registration access token to read, change or delete that client. Keep the token that a successful update returns. `install/{clientId}` gives the adapter its settings. The `saml2-entity-descriptor` provider accepts service provider metadata. SAML login and logout are separate.

Only an administrator can choose the login flows of a client (`authenticationFlowBindingOverrides`) or name secrets of the vault. A client that registers itself gets an error for them, but it can send back what it read. An update with OpenID Connect metadata keeps the default scopes and all mappers except the one for pairwise subjects.

### Addresses of clients

`vein.source_of(client)` says who chose the addresses in a client's settings, and every [call](../../docs/architecture.md#calls-to-other-servers) to one of them must pass it on to `cannula`. A client that can change its own settings with a registration access token counts as a stranger. This covers key sets, logout URLs and CIBA notifications. When an administrator chose a client's addresses, only the host in its admin URL has that trust for node registration.

### Keys of clients

A client can keep its keys at an address (`use.jwks.url`). `vein.keyring.refresh` puts them into the plan. All replicas together ask a client at most once in 10 seconds, also after a failure, and keep its keys for a day. If the client does not answer for that long, it has no keys any more. A key that nobody knows is a reason to ask again. An administrator can change both times. The call takes up to 5 seconds, so never make it in a transaction.

### Logout in a browser

A client that sends an ID token of the session needs no answer of the user. Every other one gets the page that asks, unless nobody is logged in and there is an address to go back to. The page holds the request in its `session_code`, sealed with a key of the realm and tied to the `AUTH_SESSION_ID` of the browser. So the server stores nothing before the logout, any replica can take the form, and a form from another browser or another site does nothing.

The session of the ID token ends, and the one of the browser too if it is another, because nobody can reach that one without its cookie. A user who gets there has agreed on the page. The first request ends it and tells the clients. Others at the same moment end at the same place and tell nobody. A client with `frontchannelLogout` hears in a frame if the logout is in the browser of the session. A logout with nothing but an ID token has no browser to load a frame, so such a client does not hear of it.

### Notices about a logout

`vein.farewell.end` removes a session and stores the event in one transaction, and hands a notice for each client in the session to `Herald`. Only the request that removed the session does that, so each client hears once. Eight tasks of the server deliver the notices, at most two at the same time to one client, and each may take 5 seconds. Nobody who signs out waits for them.

Notices are kept in memory, at most 4,096 of them and at most 512 for one client. One that waits until its token has expired is not sent. A server that stops spends up to 5 seconds on those that wait, and a server that crashes loses them. The sessions are over in either case, so refresh tokens and introspection fail at once, and an access token lasts until it expires. Each notice that a client did not take is in the log with the reason, and `hemlock_logout_notices_lost_total` counts it. Nothing is sent twice, because the client may have done its work before a connection broke.

### Orders of an administrator

`vein.farewell.command(stay, client_id, action)` tells the admin URL of one client, or of all clients of the realm with `.None`, that all its sessions are over, that older tokens no longer count, or nothing but a test whether it answers. The order goes to each server that the client registered in time, or else to the URL itself. The administrator waits, so all calls together may take 20 seconds, and the answer has the addresses that took the order and those that did not. Store the new `notBefore` first: then Hemlock refuses the old tokens whatever the client does. The call fails inside a transaction, because it would hold the locks while it waits. Each order holds a worker of the server, so one replica sends two at the same time and answers others with status 503.

An administrator who ends single sessions calls `marrow.session.end` in the transaction of the admin event, and after the commit `vein.farewell.announce`, which fails before it, with the clients that it returned.

## AuthZEN

Run `HEMLOCK_FEATURES=authzen hemlock start` to try the experimental API. The discovery document at
`/realms/{realm}/.well-known/authzen-configuration` lists the evaluation endpoints. Use a service account
access token for the client that protects the resource.

For one decision, post the following JSON to `/realms/{realm}/authzen/access/v1/evaluation`:

```json
{"subject":{"type":"user","id":"username:jo"},"resource":{"type":"doc","id":"guide"},"action":{"name":"read"}}
```

The resource ID is its name. The action is the scope. A user ID can start with `id:`, `username:` or
`email:`. For a client subject, use `client` and the calling client's `clientId`.

To ask up to 100 questions, put the requests in `evaluations` and post to `/realms/{realm}/authzen/access/v1/evaluations`.
Each request inherits the subject, resource, action and context it omits from the top level. Set
`options.evaluations_semantic` to `deny_on_first_deny` or `permit_on_first_permit` to stop early. The default
is `execute_all`.

## UMA 2.0

To [protect a client](../serum/README.md#authorization-services), enable authorization services.
`GET /realms/{realm}/.well-known/uma2-configuration` lists the endpoints.

For example, a resource server called `books` protects a document of a user. Give the user the role
`uma_protection` of `books`, and use his access token for `books` in step 1 and 4. In step 2, `books` uses a token
from the `client_credentials` grant. These requests go to `/realms/{realm}/authz/protection`:

1. Register the document with `POST resource_set`. Send `{"name":"plan","ownerManagedAccess":true,"resource_scopes":[{"name":"read"}]}`.
   Use the returned `_id` as `DOCUMENT_ID`. Whoever registers a resource owns it. Nobody is asked about resources
   that `books` owns itself: it shares them with `POST permission/ticket`.
2. When an application asks for the document, send `[{"resource_id":"DOCUMENT_ID","resource_scopes":["read"]}]` to `POST permission`.
   Return the `ticket` to the application in the `WWW-Authenticate: UMA` challenge.
3. The application posts a form to `/realms/{realm}/protocol/openid-connect/token` with the user's bearer token,
   `grant_type=urn:ietf:params:oauth:grant-type:uma-ticket` and `ticket=TICKET`. If the user needs approval,
   the server returns `403` with `request_submitted`. Set `submit_request=false` to ask without applying.
4. As the owner, find the request with `GET permission/ticket?resourceId=DOCUMENT_ID&granted=false`. Check the
   requester and scope. To approve, send `{"id":"REQUEST_ID","granted":true}` to `PUT permission/ticket`.
5. The application repeats step 3 and presents the new access token, the requesting party token (RPT), to `books`.
   The resource server authenticates to `/realms/{realm}/protocol/openid-connect/token/introspect` and sends
   `token=RPT&token_type_hint=requesting_party_token`. Check `active`, the audience and `permissions` for the
   resource ID and scope. The application needs a new ticket after a successful exchange.

To ask directly, send `audience=books` and repeat `permission=DOCUMENT_ID%23read` for each resource and scope.
Set `response_mode=decision` for a decision or `response_mode=permissions` for a list. Omit `response_mode` for
an RPT. Send an earlier RPT as `rpt` to request its permissions again alongside new ones. A refresh token from this
grant leads to an RPT with the permissions that the user still has. Confidential clients
can push claims as a base64url-encoded JSON object of string lists in `claim_token` with
`claim_token_format=urn:ietf:params:oauth:token-type:jwt`.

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
| Token, `password` | `vein.direct.answer` does all of it: `vein.grant.check_password` before the password, `vein.scope.check`, `antigen.direct`, then `vein.grant.issue(.., .Password, ..)` |
| Token, `client_credentials` | `vein.scope.check`, `vein.session.service`, then `vein.grant.issue(.., .ClientCredentials, ..)` |
| Token, `token-exchange` | `vein.trade.exchange` does all of it |
| Token, `device_code` | `vein.panel.redeem` does all of it |
| Token, `ciba` | `vein.pager.redeem` does all of it |
| UserInfo | `vein.check.read`, the plan of the client in `azp`, then `vein.check.user_info` |
| Introspection | `vein.check.introspection_token`, `vein.check.read`, the plan of the client in `azp`, then `vein.check.introspect` |
| Revocation | `vein.check.read`, then `vein.check.revoke` with the plan of the caller |
| Admin API | `vein.check.read`, the plan of the client in `azp`, `vein.proof.of_token`, then `vein.check.accept_admin`, which checks the audience and the scope `kc-admin-api`. The caller checks the roles. |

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

A client that encrypts and has `use.jwks.url` on keeps its keys at an address. `vein.keyring.refresh_for_sealing` puts them into the plan before a token is made.

A client with a service account needs the client scope `service_account`. Whoever switches the account on gives it to the client.

## Rules

- A code works once, whichever replica gets it. A second use ends the client's session that the first one led to, also an offline one. When both uses come at the same moment, both can fail.
- With `revokeRefreshToken`, a refresh token works `refreshTokenMaxReuse` + 1 times across all replicas. One use more ends the client's session.
- What the server says in a claim always wins over a mapper with the same name.
- A mapper can add a role to a token. It gives nobody offline access, and no role of an administrator that the user does not have.
- Introspection answers for access and refresh tokens. Everything else is inactive. It names the organizations behind a scope only to a client that has this scope.
- A client with the pairwise mapper gets status 500 until the mapper has a salt and its redirect addresses share one host, or it names a sector.
- ML-DSA is used only when the client or realm names it and an administrator added such a key.
- A client with `tls.client.certificate.bound.access.tokens` or `dpop.bound.access.tokens` gets no token without a certificate or a proof. This holds for the implicit flow too, where only a certificate can come along.

## Tests

`scripts/record-tokens.sh` asks Keycloak 26.8.4 in a container and writes `testdata`. The tests rebuild the same realm, repeat every request and compare each claim. `scripts/test-marrow.sh` runs them on PostgreSQL too.

`HEMLOCK_TOKEN_FILE=FILE blood test packages/vein -k "for Keycloak to check"` writes a token, and `scripts/record-tokens.sh accept FILE` shows it to Keycloak.

## Cost

With the plan and the keys in memory, for a user with nested groups and roles: a code exchange takes 6 round trips to the database, a refresh 5, with or without rotation, and UserInfo 5. A whole request for a user without groups takes 4 for a refresh, UserInfo or introspection, and 8 for `client_credentials`. An event that the realm stores adds its own. `cost_tests.blood` prints the numbers and fails if they grow.

Stored events cost the most on SQLite. It has one writer at a time, and after each write the other connections read all table definitions again. Keycloak does not store refreshes, UserInfo and introspection unless the realm names these events, and neither does Hemlock. `treadmill` takes `--form` and `--bearer` to measure these endpoints.
