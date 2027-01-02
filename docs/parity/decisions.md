# Decisions

The customer's answers to [conflicts.md](conflicts.md), given on 2026-12-24 unless dated otherwise.

## Decided by the customer

| Conflict | Decision |
|---|---|
| CONF-01, CONF-02, CONF-05 | One small hand-written JavaScript file is allowed, only where a browser offers no other way: security keys and passkeys, forms that submit themselves, an address of its own for every sign-in page that answers a form, the session status iframe, and server calls from the consoles. It has no dependencies and no build step. Every sign-in page except those for security keys must also work without it. |
| CONF-03, CONF-04 | The admin and account consoles are built with Blood's `ui` library and run in the browser through `ui.web`, with every setting available. The JavaScript loader of `ui.web` ships unchanged from the official package. |
| Sign-in pages | Login, registration, password reset, one-time codes and consent are real HTML forms from the server, styled to match the consoles. In a browser, `ui` has no password field, turns off autocomplete and has no HTML form, so existing scripts and password managers would fail. |
| Design | All pages share one blood-themed design. Use the frontend design skill when you build them. |
| Features | Every feature that Keycloak 26.8.4 has on by default is on by default in Hemlock too. The unit that finishes one turns it on in `packages/aorta/src/genome.blood`. The first release waits until the start log names no missing feature. |
| Product name | Pages, mails and the settings of a new realm say Hemlock. Names that programs read stay, such as `keycloakVersion` and the names of health checks. |
| CONF-10 | There is one theme, ours. A realm changes its main colour with the attribute `hemlock.accent`, shows a logo with `hemlock.logo`, turns dark pages off with `darkMode`, and replaces any text with its localization texts. The theme fields of an import are kept and change nothing. A customer theme cannot be moved. |
| CONF-11 | Write Kerberos in Blood, for AES only: login with a browser's ticket (SPNEGO), and the check of a typed password against the Kerberos server (KDC). A password counts only after the KDC also gave a ticket for Hemlock that opens with our own key table, so a false KDC cannot let anyone in. |
| CONF-20 | Hemlock has its own schema. Realms move by export and import, and a tool also copies a Keycloak PostgreSQL database directly. |
| CONF-26 | 2027-01-02: Accept Keycloak environment variables. Warn with the `HEMLOCK_*` name to use instead, never the value. `HEMLOCK_*` wins when both are set. An option that Hemlock does not have gets a warning, but `https-client-auth=required` and `fips-mode=strict` stop the start, because somebody relies on that protection. |
| CONF-27 | Generate `openapi.yml` and `openapi.json` from the routes, for the whole API. Keycloak describes only its v2 admin API. Scalar renders them in place of Swagger UI, unchanged, and delivered by our own server. |
| Command line | One `hemlock` binary is the server and the admin tools, with `--help` on every level. It imports, exports, and applies configuration as code. |

## Proposed to the customer, who did not object

| Conflict | Decision |
|---|---|
| CONF-08, CONF-09 | No Java extensions and no JavaScript policies, mappers or authenticators. An import that uses one fails with a clear message. |
| CONF-12 | No SSSD. Use LDAP for the same directory. |
| CONF-15, CONF-16 | TLS 1.3 only, and the server listens on IPv4 only, until Blood supports more. |
| CONF-18 | No FIPS mode. |
| CONF-19 | PostgreSQL 19 and SQLite only. |
| CONF-21 | No Infinispan. |

## Decided in the unit that needed it

| Conflict | Decision |
|---|---|
| CONF-17 | `clot` has the algorithms itself, also P-521 and Ed448. It leaves out `RSA1_5`, `DSA_SHA1` and 3DES in SAML, and refuses them. |
| CONF-22, password lists | The lists are in the database as Bloom filters in parts of 4 KB, and all realms and replicas share them. A check reads only the parts that it needs. `antigen.denylist` reads Keycloak's text files and `.bloom` files. `hemlock build-password-denylist` loads a file. |
| CONF-22, other files | Secrets of the vault, certificates and similar files come from read-only mounts of Kubernetes Secrets and ConfigMaps. Every replica has the same mount, so no file belongs to one replica. Logs go to stderr only. The realm import folder and the override of the OpenID configuration are still open, for the units that need them. |
| CONF-23 | Traces go out over gRPC by default, as in Keycloak, and over HTTP with `http/protobuf`. Blood's official package `pkg/grpc` has the gRPC client. |
| CONF-25 | `phenotype.pattern` reads Java's syntax, writes the pattern anew for `pkg/regex`, and refuses what it cannot run when the setting is saved. The engine without backtracking runs it where possible, and else the PCRE engine with its work limit. A text that is too hard for a pattern does not match. [The package's page](../../packages/phenotype/README.md#differences-from-keycloak) lists what is refused. Use it for every pattern that an administrator can set. |

## Kubernetes operator

Use the original Kubernetes API group, kinds, labels, versions and conditions. One installation manages its own namespace. The server and Job images run Hemlock commands. Accept `startOptimized`, but report that there is no build step. PostgreSQL 19 is required because a local SQLite file cannot serve separate import Jobs or multiple replicas. Other database vendors give `HasErrors` without starting a different database. `poolInitialSize` has no effect because the pool opens connections on demand.

The operator accepts these fields and reports their lack of effect in `HasErrors.message`:

- `OPER-SPEC-11`: no XA transactions. All replicas use one database.
- `OPER-SPEC-12`: no Infinispan (CONF-21). Keep the discovery service for callers that use its DNS name.
- `OPER-SPEC-16`: the operator does not present a client certificate.

The management listener uses HTTP. On each application and management port the operator admits all sources unless the resource names one or more peers for that port. The compatibility Job and realm import Job expose exit status only. Conditions and events don't contain API error bodies, pod logs, Secret data or realm contents.

- Client status hashes the public model and the selector, UID and version of its Secret, never its contents. A metadata change to the Secret writes the client once more.
- The operator connects to the Service and verifies a DNS name from the pinned TLS certificate. It never turns off name checks.
- Client conditions include only fixed validation messages and none from a request that sent a client secret.
- The operator publishes `status.uuid` only when the admin API returns a UUID, not arbitrary response text.

## Logging in

The tests take 31 recorded walks through a login of Keycloak 26.8.4, with its required actions, mails, registration and security keys, and compare every answer, cookie, page and event. `packages/heart/src/walk_tests.blood` lists where Hemlock differs on purpose. These differences are visible to users, clients or administrators:

| What | Hemlock |
|---|---|
| A flow with a step that Hemlock does not have, or with flows that run each other | Nobody gets in with it, wherever the step is. The page names the step, and so does the log. A step that needs settings and has none does the same. |
| A flow whose steps prove nothing | A login ends only when one of its steps has proved who the user is: a password, a one-time or recovery code, a key, a passkey, a ticket, a link from a mail, a login that the browser has already, or a new account. A typed or remembered name proves nothing, and neither do conditions, `allow-access-authenticator`, a step that does not apply, and a code device or key that the user would only set up behind the flow. The page says that nobody can log in this way, the event has `generic_authentication_error`, and the log names the realm and the flow. If no step of the flow could prove anything, the page comes before anybody types a name, so it is the same for every name. |
| A forgotten password, in a browser with a login | The login says whose password it is, and proves nothing. The link from the mail does. |
| A password in the `Authorization` header (`http-basic-authenticator`) | Answers 401 for an unknown name, as for a wrong password. Failures count towards the lock. |
| Protection against guessing | One try at a time for each user, across all replicas. Unknown names, locked users and wrong passwords take the same work. A busy server answers 503, and that counts nothing. |
| An empty username, and the page that asks only for a name | Count no failure, and the name alone is no used password for `conditional-credential`. |
| Consent | The user agrees to what the page showed. If an administrator changes the scopes meanwhile, the page comes again. |
| `client_data` that cannot be read | The reason in the event is "Invalid client data", without the words of a Java library. |
| `AUTH_SESSION_ID` | Has no route suffix, because every replica finds the login in the database. |
| `KC_RESTART` | Encrypted JSON with Keycloak's field names, without a signed token inside. |
| Request objects | `exp` and `nbf` count, with 15 seconds of tolerance. |
| Pushed requests | One that is refused leaves one event. The client reads the reason in `error_description`, also where Keycloak sends the name of a text, `invalidRequestMessage`. A login can take longer than the request lives, as long as it began in time. |
| DPoP | As in Keycloak, the server hands out no nonces, and accepts a proof with one. A proof names an address that discovery names: the one for browsers, or the one in the request with `HEMLOCK_HOSTNAME_BACKCHANNEL_DYNAMIC`. The admin API also takes its own. A logout with a bound refresh token takes a proof. A proof with a key that is none is answered with 400. |
| Certificates of clients in a header | The server starts with `spi-x509cert-lookup--provider` only if `proxy-trusted-addresses` is set too. |
| Certificates of users | A request with two headers for one certificate has none. If the place that the pattern finds in a name is behind something that looks like another attribute, but belongs to the value of one, as in `O="x, CN=ann"`, it identifies nobody. A user is found by an attribute only if nobody else has the same value. SHA-1 signs no certificate, list or answer of a responder. The signature of a root in the trust store doesn't matter, so old roots work. |
| Lists of revoked certificates | One replica fetches a list, and all use it until the next one is due. A list that doesn't say when that is counts for a day. Lists with changes only, or for a part of the certificates that isn't the one in question, don't count. Files have to be below `HEMLOCK_CRL_DIR`. |
| Tokens that belong to a certificate | The admin API takes one only with its certificate, as UserInfo does. |
| Shared Signals signing keys | The realm publishes the public part of a disabled signing key while any pending or held event names it. The key signs nothing new. If the key is compromised, delete its provider: deletion withdraws it immediately, even if a receiver can no longer verify an outstanding event. |
| `authorization_details` | No type is known by default, as in Keycloak, so each use is refused with a reason. |
| Token exchange | A token gets the scope `openid` only if the client asks for it in this exchange. One of an online session is always an online one, also with `offline_access`. A refusal because of a certificate leaves an event. An external token of a provider that is switched off is refused like one of an unknown provider. If a directory that has to hear of the user does not answer, the exchange gets status 503. |
| Assertions of identity providers | An assertion about a client or a user is used up once per provider, so two providers can choose the same `jti`. If two providers of the realm have the same issuer, neither counts. Its key is the one of the provider, and a shared secret never signs. |
| Tokens of Kubernetes and SPIFFE | Such a token can come more than once, because a workload shows the one from its file until it runs out. If two clients have the same SPIFFE identity, neither gets in. The pod of Hemlock shows its own token only to the cluster that made it. If `jwksUrl` is set, it has to be at the address of the issuer or at `https://kubernetes.default.svc`; other addresses are asked without the token. |
| Assertions of SAML identity providers | Each one counts once per provider, with or without `OneTimeUse`. It is remembered until it runs out, and for an hour at least, or for `oneTimeUseMaxAgeSeconds`. |
| Codes for devices | Eight consonants, as RFC 8628 suggests, shown as `XXXX-XXXX`. Only the letters of what a user types count, so case, spaces and dashes don't matter. A device that sends a request object nobody can read gets JSON. When a user refuses, the login ends, so the browser begins the next one afresh. |
| Levels and actions for devices | `acr_values`, `claims` and `kc_action` in the request of a device count for the login of its user. A level that nobody knows is refused at once if the client insists on it. |
| CIBA | Discovery names it only if the server has an authentication channel, because no request succeeds without one. The token for the channel is good for its callback and nothing else. A parameter that comes twice is refused. `exp` and `nbf` of a request object count. The members of a call to the authentication channel that the server fills in always win over those of the client. The answer to a callback has no body. `auth_req_id` is a random text, and the request behind it is in the database. A user has at most five waiting requests from one client and 20 in all. |
| Client policies | Policies that nobody can read refuse every request. A condition or an executor that the server does not know is refused when somebody saves it. `allowed-protocol-mappers` also counts for the mappers in a whole client. `may-act` refuses every access token with that claim. `*.` in a trusted host fits addresses of a client, and for the sender only `localhost`. |
| Client registration | A client that registers itself cannot choose its login flows, and an unchanged value may come back. |
| Too long parameters | `state`, `login_hint`, `kc_idp_hint`, `kc_action`, `display` and `ui_locales` are ignored, as in Keycloak. A request in which another one is too long is refused. |
| `form_post` | A page in our own look with a button. The form has the attribute `data-relay`, and the script file sends such a form at once. |
| `auth-spnego` | On by default, because Hemlock brings its own Kerberos. A store hears of a ticket only if it allows the realm of the user, also when another store accepted the ticket. The Kerberos principal of an LDAP user follows the directory at every read. |
| A ticket that takes several steps | What the first step left is in the database under the login in progress, for one answer. |
| A browser that has not proved itself to `auth-spnego` | The page to go on has our own look. If the flow has no other way, it says that Kerberos is not set up. |
| An answer of an IPA-Tuura bridge | Counts only if it is about exactly the one person who was asked for. A password is right only if the answer has a status of success too. An answer that is broken or too long counts like a bridge that is down: status 503. One login or change, with everything it asks the bridge, takes 5 seconds at most. |
| A Kerberos ticket that an IPA-Tuura bridge accepts | Lets in only users of its own store, never somebody of the realm or of another store with the same name. A ticket that the bridge does not know leads to the next way to log in. |
| A change of a user behind an IPA-Tuura bridge | If the directory refuses it, the administrator hears that and nothing changes here. Names and addresses cannot become empty. Somebody who is gone from the directory can be deleted here. Somebody without a name or an address can log in. A new address from the bridge is not verified. |
| The settings of an IPA-Tuura store | A new server URL or login name needs the password again. A store that is switched off is not tested, so that it can be switched off while the bridge is down. If any group of the realm has admin roles, only an administrator with every right in the realm can add or change such a store, because the bridge names the groups of its users. |
| A required action that has no page yet | The login stops and the page names the action. |
| A forgotten password | The request stores the typed name and answers, with the same work for every name. A background task finds out who has the name, sends the mail and writes the events, about a second later. While the mail server is away, it tries again for about five minutes. |
| The link for a new password | Also ends when the user gets another password in the meantime. In another browser, a link that takes away all one-time code devices first shows a page with a button. |
| The link for a new email address | In a browser where the user is not logged in, it first shows a page with a button, because mail programs open links by themselves. |
| A link that works once | Is used up by the first change that it allows, such as a new password or a new device, so opening it alone does not spoil it. After that, only the browser that made the change can go on with the rest. A form that comes when the link has ended changes nothing. |
| An address from an identity provider | If the provider says `email_verified: false`, `idp-auto-link` does not link by that address, also with `trustEmail`. The flow goes on with its next way, or ends with the page for an account that exists. An answer without the claim links only with `trustEmail`. The same holds where the address is the username of the account. In a realm with `registrationAllowed`, the account must also have this address as its own, verified one: otherwise somebody can have registered it in advance. |
| A new address through an identity provider | A mapper that gives a user another address makes it verified only with `trustEmail`, and only if the provider does not deny it. An address that somebody else has stays theirs: the user gets in with the old one, and the log says so. |
| A profile form that is refused | Changes nothing, not even what the user has to do next. |
| The account API | `GET linked-accounts`, the resources and the answers about a consent have `Cache-Control: no-cache`, like the other answers about a user. A token that somebody made for another audience gets 401, also if its client has lightweight tokens. |
| The key of a new one-time code device | Comes from the login. A form with another key counts as a wrong code. |
| Deleting the own account | Also ends the cookies of the login at once. |
| Logout with an identity provider | The session here ends before the provider hears of it, so its event comes first too. Where this server tells the provider, it does so in the background, so a provider that is down holds up no logout. Keycloak waits for the browser to come back. Without an ID token the provider hears nothing from this server, because it would not know whose session that was. |
| A link by `idp_link` | The session stays one of the provider through which the user logged in. A logout does not go to the provider of the link. |
| An identity provider that changes during a login | An account is only linked if the provider is still as it was when it vouched for the user. A new name, order, icon or visibility does not matter. |
| A SAML logout request without a signature | If the provider's settings ask for no signature, the request ends the session in the browser that brings it. With `validateSignature`, it ends every session that it names. |
| Events of SAML identity providers | Every logout leaves the event `LOGOUT`, also one that a provider begins. An answer with a `RelayState` that belongs to no login gets status 400 and the event `IDENTITY_PROVIDER_LOGIN_ERROR`. |
| Encryption for a SAML identity provider | The realm opens RSA-OAEP with every key that is not disabled. Its metadata has no keys for RSA 1.5. |
| Addresses of a known provider | `google`, `github` and the others are asked at their own addresses only, whatever the settings have as `tokenUrl` or `userInfoUrl`. The ID tokens of Google always need a right signature. |
| An address from GitHub, Bitbucket or GitLab | If the provider says that the user has not confirmed it, it counts like `email_verified: false`. From Bitbucket comes the main address, and not the first one in its list. |
| An address from Microsoft | It counts as confirmed only when `tenantId` names one tenant, because each tenant chooses the addresses of its users itself. |
| A login at Twitter | The token that the browser brings back has to be the one that this login got. |
| `/broker/{alias}/link` | Always answers as in a Keycloak without `allow-client-initiated-account-linking`: status 400 and the error `not_allowed`. |
| Referrals of a directory | With `referral` set to `follow`, a referral only leads to a server in `connectionUrl`, never to one with less TLS, and at most eight times. No setting opens it further. |
| reCAPTCHA | If Google does not answer, nobody can register. |

## Admin API

`scripts/conformance.sh --only admin` sends about 2,000 requests to Keycloak and to Hemlock and compares every answer, as 19 administrators with different roles. `packages/assay/src/accepted.blood` lists where Hemlock differs on purpose:

| What | Hemlock |
|---|---|
| A mistake of the caller that Keycloak answers with 500 | Answers 400 with the reason. |
| An unknown id of a group | Answers 403 to an administrator who may not look for groups, as for a known one. This also holds where a user joins or leaves a group, and where a group moves. |
| `ui-ext/available-roles` | An administrator who may not look for the object gets an empty list, or 403 with `adminPermissionsEnabled` or `admin-fine-grained-authz:v1`. The answer is the same for an id that nobody has. |
| A default group | Takes the right to give away the roles that the group and the groups above it bring along. |
| A masked secret in a request about a client | Leaves the stored secret alone. A new client gets a secret of its own. |
| The character U+0000 in a body | Answers 400, because PostgreSQL cannot store it. |
| A link of a user to an identity provider | The realm must have the provider. |
| A registration access token | The token names no `exp`, because it has no end. |
| `logout-all` | The sessions end together with their admin event, and then the clients hear of it. So the answer names the clients that took the order, and the event does not. |
| Deleting a flow that a login uses, and an unknown requirement of a step | Answer 400 with the reason. |
| Flows that run each other | The list of their steps and a copy answer 400, and no login runs them. |
| Key stores of a client | JKS and PKCS12, for upload and download. BCFKS isn't there yet. A download without a `format` answers 400. |
| Authorization services of a client | Leaving `authorizationServicesEnabled` out of an update keeps the resource server. `false` deletes it. |
| A client whose service account has more admin rights than the administrator | He sees it without its secret and cannot change it, as with users who have more rights. This also holds for `manage` and `configure` on one client with `admin-fine-grained-authz:v1`. |
| The permissions of `admin-fine-grained-authz:v1` in `realm-management` | Only an administrator with every right in the realm changes them through the authorization settings of the client. `manage-authorization` and `view-authorization` show them. |
| Admin roles with `admin-fine-grained-authz:v1` | An administrator gives away only the admin roles that he has. A permission for users, such as `manage`, does not stand for the role `manage-users`. |
| Roles and groups that a permission of `admin-fine-grained-authz:v1` asks for | An administrator without every right in the realm does not give them to himself, and gives them to others only if he has what they open. |
| A permission of `admin-fine-grained-authz:v1` without a policy, or with one that cannot be evaluated | It gives nothing, also if `realm-management` does not enforce its policies. |
| Evaluating policies for a user | Takes the right to view this user, because the answer has his token. |
| UMA permission tickets | One ticket gives one answer, as UMA 2.0 requires. A ticket that led to a request stays valid until it expires. |
| Refreshing an RPT | The new one has the permissions of the first that the user still has, and names the same resource server. |
| `subject_token` in the UMA grant | The answer for a token of another client has no refresh token. |
| Pages of UMA policies | At most 2,000 for each request, and one policy names at most 500 users, roles, groups and clients. |
| A mistake in an import | Answers 400 with the reason, and nothing of the realm stays. |
| What an import cannot use yet | It is stored where there is a place for it. The log names what is not used and what was left out. |
| `${NAME}` in a realm file | It takes the value of an environment variable, but never of one that starts with `HEMLOCK_`. |
| `partialImport` | Whoever may not give a role, or let somebody into a group, cannot do it with a file either: 403. Replacing a user, a client or a group takes the right to delete it. An overwritten default role changes in place, so nobody loses it. Roles of the clients that every realm has stay as they are and count as skipped. A client keeps its secret when the file has a mask. |
| Identity providers with `allowAdminRoleMapping` in `partialImport` | Such a provider, and a mapper of it, takes every right in the realm (`realm-admin`): 403 for everybody else. |
| Dates of consents in an import | They stay as in the file. |
| Exports into a folder | The files can be read by their owner only. They take their places when all of them are whole, and then files with users from an earlier export of the same realm go away. |
| A realm file with masks | A mask is no secret. The setting stays empty, a client or a key gets a new one, and the log names each of them. |
| A realm file with an identity provider of a type that only an extension has | The provider comes in, nobody can use it, and the log names it. |
| A realm file with a step whose requirement does not exist, or a user profile that cannot be used | Answers 400. |
| A flow or settings that several steps share | They stay until the last of these steps goes. |
| A client description with a mistake | The converter answers 400 with the reason. |
| An identity provider with `allowAdminRoleMapping` | Only an administrator with every right in the realm creates, changes or deletes it, and the same goes for its mappers. An import has the same rule. |
| The account of an administrator | Somebody with fewer admin rights sees it and changes nothing about it: no password, no e-mail address, no roles, groups or links, and no login as that user. Every admin role counts, also through groups and other roles, except those that only allow lists, or seeing what one manages anyway. An import has the same rule. |
| An identity provider that an administrator logs in with | Only an administrator with every right in the realm changes whom it vouches for: its addresses, issuer, keys, client, checks, flows, and mappers that set the id of the account. `manage-identity-providers` is enough for its name, order, icon and visibility, to turn it off, and to delete it. An import has the same rule. Every admin role counts, also through groups, other roles and default roles. |
| A user store that an administrator comes from | Only an administrator with every right in the realm changes whom it lets in: its address, account, DNs, filter, attributes and mappers. `manage-realm` is enough for its cache, its timeouts and its syncs, to turn it off, and to delete it with its users. Somebody with fewer rights cannot remove or unlink all of its users at once. A mapper that could give admin roles always takes every right. |
| The bind password of a user store | It has to be entered again when the address or the account changes, and also when StartTLS goes off. A test of a connection uses the stored one under the same rule. |
| Users who are gone from a directory | A full sync removes them, or switches them off if `removeInvalidUsersEnabled` is off. It asks the directory for each of them once more, and removes nobody if the directory shows no users at all. |
| The members of a group or a role from a directory | Our lists are sorted by name. While the directory is away, they show whom we have. |
| The first scheduled sync of a user store | Begins within ten seconds, and not after the first period. |
| A local password of a user from a directory | It counts only if `editMode` is `UNSYNCED`. |
| A masked secret of an identity provider | Stands for the stored one while the settings that say where it goes stay the same: the token and introspection addresses, the base address, the client id, the method, `tenantId` and `sandbox`. An import has the same rule. For a new provider a mask is no secret. |
| A mapper of an identity provider | Is only found below its own provider, also for reading and deleting. |
| `identity-provider/import-config` | Answers 400 with a reason if the address does not answer or sends no description. |
| An identity provider with a flow that does not exist | Status 400 with a reason. |
| Names and descriptions of flows, clients, client scopes, roles and groups | At most 255 characters each. A longer one gets status 400 with a reason. |

## Rows that do not apply

These rows of the ledger have the status `n/a`:

| Rows | Reason |
|---|---|
| PRV-SPI-01 to PRV-SPI-11, PRV-SRV-16, PRV-SRV-26, FED-STOR-05, SAML-MSG-11 | They are Java interfaces, and what loads classes for them. CONF-08: there are no Java extensions. |
| PRV-SRV-18, PRV-CACHE-04 | Helpers inside the Java server. No client, administrator or operator can see them. |
| PRV-STORE-16, PRV-STORE-17 | They keep the certificates of a Java cluster, the times of its cleaning tasks and a seed for the names of its files. Hemlock has leases in the database for its tasks, and its files have names made of their content. |
| PRV-CACHE-08 | `AUTH_SESSION_ID` needs no route, because every replica finds the login in the database. |
| FED-UST-03 | CONF-12: no SSSD. Use LDAP for the same directory. |
| SAML-SIG-05 | Signatures with SHA-1 can be forged. Hemlock neither makes nor takes them in SAML. |
| OIDC-CLAIM-22 | Keycloak has the field in a class and never fills it, so no token has it. |
| PAGE-JS-01 to PAGE-JS-06, PAGE-JS-08, PAGE-JS-09, PAGE-JS-12, PAGE-JS-13, PAGE-LOGIN-51 | CONF-01: the sign-in pages use a script only where a browser offers no other way. Another tab that has logged in counts with the next request, a further value of an attribute comes with a button that sends the form, and the answer to the form says which rules a new password misses. |
| PAGE-LOGIN-45 | The file is empty and only a place for customer themes. CONF-10: there is one theme. |
| PAGE-THEME-08, HTTP-REALM-15 | CONF-10: the welcome page belongs to the one theme, and its files have the addresses of all others. |
| CFG-SPI-39 | Hemlock parses a user agent once at sign-in and stores the description in the session. It has no cache of user agents. |
| CFG-CACHE-21 | The histograms measure operations of embedded Infinispan caches. Hemlock has no Infinispan (CONF-21). |
| CFG-TX-03, CFG-TX-04 | SQLite limits the wait for a write lock and checks the deadline before each statement and commit, but it cannot interrupt a statement already running. |
| CFG-SPI-04 | There is no cache of parameter lengths. Hemlock reads the configured sizes directly. |
| CFG-SPI-06 | Hemlock speaks SAML 2.0 only. There is no SAML 1.1 handler to enable. |
| CFG-SPI-15 | Hemlock applies SQL migrations. It has no Liquibase file generator for manual migration or migration export, no Hibernate index repair and no asynchronous commit service. |
| CFG-SPI-29 | Hemlock handles workflow events in the transaction that triggered them. There is no separate event executor to block or time out. The periodic step runner has its own schedule. |
| CFG-CACHE-24 | Only the realm cache holds these objects in memory. There are no embedded user, authorization, key, CRL or session caches to size. |
| PRV-SRV-07, CFG-VAULT-05 | A vault is a PKCS12 or JCEKS file with secret keys. JKS holds private keys and certificates, not passwords, so a JKS file has no secret for anybody. Hemlock refuses the types of BouncyCastle, such as BCFKS, which takes no password from `keytool`. |
| FEAT-11 | CONF-10: there is one theme. |
| FEAT-39, FEAT-41 | CONF-21: all state is in the database, so there is no memory of one server and no external Infinispan. |
| CFG-SPI-50 | A directory chooses its referrals, and a server that follows them anywhere sends its password there. |

## Open

CONF-06, CONF-07, CONF-13, CONF-14 and CONF-24 are not decided. Decide each one in the unit that needs it, and record it here.

A realm refuses these keys with a clear message (`packages/stem`), and the customer accepts that:

- Keys in a Java key store file. The replicas have no files of their own, and the admin API can take the same key as provider `rsa` or `rsa-enc`.
- RSA keys of 1024 bits, which can be broken. Keycloak still offers them.

## Security keys

- A key passes a temporary lock, as in Keycloak, and never counts as a failed try. The lock still holds for passwords, one-time codes and recovery codes in the same login, and a login with a key alone does not end it. A permanent lock and a disabled account keep everybody out.
- The pages say the same for a locked user as for a wrong password or name.
- While somebody has only typed a name, the password page offers passkeys for everybody and does not list those of the user. A realm that lets passkeys be registered without `residentKey` `required` lists them, because such a key can't say whose it is. The page for a security key leaves out the names of the keys then. In a flow that offers a security key before the password, the choice itself still says that the user has one.
- A name in the form of a passkey counts for nothing. Only the key says who it is.
- A challenge works once, for the page that got it and across all replicas. A form without an answer uses it up as well.
- Nobody can register a key that somebody else in the realm has already. The page says that the registration did not work.
- "Sign out from other devices" ends the other sessions after the new key is stored. An answer that is refused changes nothing.
- Who tried once with a key that a client asked for can still cancel. The page to try again is a form that works without the script.
- A login takes the further origins of the policy, as a registration does.
- Without the feature `web-authn`, a flow with such a step lets nobody in, and `kc_action` for a key ends with the status `error`.
- Passkeys from Apple devices with an `apple` attestation are accepted after the checks of WebAuthn. Keycloak refuses that format.
- When a realm asks for no attestation and lists no AAGUIDs, an attestation that a browser sends all the same is not checked, so nobody is refused because of it. Keycloak checks it.
- Else the certificates of an attestation have to lead to one that the server trusts. Keycloak uses the trust store of Java and `truststore-paths` for that. The certificates of most makers are not in the store of a system, so an administrator has to add them before a realm can ask for `direct` attestation.
- The policies take `Ed448`, `ML-DSA-44`, `ML-DSA-65` and `ML-DSA-87` as further names of algorithms. Keycloak ignores names that it does not know, so an export with them can be imported there. A policy with no other name then offers ES256 and RS256 there.

## Organization selection

Hemlock lets the user choose an organization after the login has proved who they are, and before the consent page. The choice completes the login: the client receives its code and the browser its session cookies at that point.
The page behind the address does not list the organizations. Everything else about it follows Keycloak: a managed member without a password goes to the provider that the account came from, a member with a password gets the password page, and a stranger follows the domain.

An administrator who only manages organizations can invite any address. If an account has the address and the administrator may not view it, the invitation shows the name from the request instead of the name of the account. An invitation by user ID needs the right to view the user.
Whoever deletes an organization must be allowed to manage each account that goes with it.

When someone registers by invitation, Hemlock checks the password on submission. The registration page omits the empty list that a password validation script would fill in.

## Post-quantum cryptography

The customer wants Ed448, which Keycloak has, and post-quantum algorithms, which Keycloak plans for version 27. `clot` contains both, because Blood has neither.

| Use | Decision |
|---|---|
| Signed tokens | Add ML-DSA-44, ML-DSA-65 and ML-DSA-87 as [RFC 9964](https://www.rfc-editor.org/rfc/rfc9964.html) defines them, with their own realm key provider. New realms still sign with RS256, because most clients can't check ML-DSA yet. |
| Security keys and passkeys | Accept ML-DSA-44, ML-DSA-65 and ML-DSA-87. A realm offers them once its policy names them. |
| Encrypted tokens | Wait. ML-KEM has only an [unfinished draft](https://datatracker.ietf.org/doc/draft-ietf-jose-hpke-pq-pqt/). |
| TLS | Wait for Blood, which doesn't offer X25519MLKEM768 yet. The [gateway in front of Hemlock](../deployment.md#prepare-for-quantum-computers) offers it to browsers. |

This is more than Keycloak 26.8.4 offers:

- The provider is `mldsa-generated` with the settings `algorithm` (`ML-DSA-44`, `ML-DSA-65` or `ML-DSA-87`, and `ML-DSA-65` if unset), `privateKey` and `publicKey`. These are the names on [Keycloak's main branch](https://github.com/keycloak/keycloak/pull/55099), which no release has yet. Compare them again when Keycloak 27 is released.
- The algorithm of a stored key cannot change. Add a new key instead.
- Keycloak's main branch hides the provider behind an experimental feature. Hemlock has no switch for it: nothing changes until an administrator adds such a key or gives a client the algorithm.
- `vein` must not offer ML-DSA on its own. The discovery document names it only for a realm that has such a key, and a client that registers itself can choose it only there.
- Keycloak 26.8.4 cannot use a realm export that has such a key, and it cannot check a token that such a key signed.

An access token of a user with Keycloak's default claims has about 1,300 characters with RS256, 1,100 with Ed448, 4,200 with ML-DSA-44, 5,300 with ML-DSA-65 and 7,100 with ML-DSA-87. Browsers refuse cookies of more than 4,096 bytes, and many gateways and application servers refuse header lines or heads of more than 8 KB. Check them before a client gets one of these algorithms.
