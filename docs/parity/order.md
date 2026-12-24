# Build order

63 units in an order that respects their dependencies. One engineer can finish and test each unit without waiting for a later one. A unit can start when all units in "Needs" are finished, so many units can run at the same time.

Each of the 2336 rows in the other files belongs to exactly one unit. "Rows" is the number of rows. `HTTP-MGMT-01 to 05` means these five rows, and a name without a number means the whole group.

Two rules apply to all units:

- A unit is finished when each of its rows works like Keycloak and has a test that a client could understand. Then its rows change from `missing` to `done`.
- A row of [features.md](features.md) belongs to U01 only for the switch itself. The unit with the behaviour checks the switch.

## Foundation

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U01 | Settings and features | `heart` |  | 140 | CFG-FEAT, CFG-SPI, CFG-KS, CFG-SEC, FEAT | Parse valid and invalid values; each feature gives the right level and dependencies |
| U02 | Server and ports | `heart` | U01 | 75 | CFG-HTTP, CFG-MGMT, CFG-HEALTH, CFG-ACC, CFG-SRV, HTTP-MGMT-01 to 05, HTTP-RULE-01 to 06, HTTP-RULE-08 to 11, HTTP-RULE-14, PRV-SRV-08, PRV-SRV-09 | Send broken requests; watch probes during start, a frozen database and shutdown |
| U03 | Logs, metrics and traces | `pulse` | U01 | 83 | CFG-LOG, CFG-MET, CFG-EVT, CFG-TRC, CFG-TEL, HTTP-MGMT-06, PRV-SRV-10 | Compare output with ECS and Prometheus rules; send traces to a fake collector |
| U04 | Host name, CORS, headers and cookies | `heart` | U02 | 32 | CFG-HOST, CFG-PROXY, HTTP-RULE-07, HTTP-RULE-13, HTTP-REALM-11 to 12, PRV-SRV-01 to 03, DEF-HDR, DEF-COOKIE | Table tests for proxy headers, origins and cookie attributes |
| U05 | Outbound HTTP, trust and vault | `heart` | U01 | 12 | CFG-TRUST, CFG-VAULT, PRV-SRV-04 to 07 | Call a fake server with slow, large and untrusted answers |
| U06 | Signatures and certificates | `clot` |  | 15 | OIDC-SIG, PRV-SRV-12 to 13 | Known-answer vectors, Wycheproof cases, broken keys |
| U07 | Encryption of tokens | `clot` | U06 | 17 | OIDC-JWE | RFC 7516 and 7518 vectors; changed tokens fail |
| U08 | Password hashes and one-time codes | `clot` |  | 8 | AUTH-HASH, AUTH-CRED-02, AUTH-OTPAPP | RFC 4226 and 6238 vectors; hashes from a Keycloak export |
| U09 | Database and migrations | `marrow` | U01 | 41 | CFG-DB, CFG-TX, PRV-STORE-16 to 21, PRV-CACHE-06, PRV-CACHE-09 | Two replicas migrate at once, on SQLite and PostgreSQL |
| U10 | Short-lived state | `marrow` | U09 | 31 | PRV-STORE-11 to 15, PRV-CACHE-08, PRV-CACHE-10, CFG-CACHE | Many workers use one code; only one wins; expired rows go away |

## Realm data

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U11 | Realms, clients, roles and groups | `plasma` | U09 | 40 | ADM-REALM, ADM-MODEL-01, ADM-MODEL-03, ADM-MODEL-05, ADM-MODEL-09 to 10, PRV-STORE-01 to 05, PRV-CACHE-01, PRV-CACHE-04, PRV-SRV-17 to 18 | Round trip of every JSON field; composite roles with cycles |
| U12 | Users and user profile | `phenotype` | U11, U08 | 27 | ADM-MODEL-06 to 08, ADM-MODEL-11, ADM-VAL, DEF-PROF, PRV-STORE-06 | Validators with hostile text; search on both databases |
| U13 | Realm keys | `stem` | U11, U06 | 12 | DEF-KEY, HTTP-RLM-40, HTTP-RLM-62 | Rotate keys while tokens are checked |
| U14 | Realm defaults and first start | `stem` | U12, U13 | 130 | DEF-REALM, DEF-ROLE, DEF-CLI, DEF-SCOPE, DEF-MAP, DEF-REQ, DEF-BOOT, AUTH-FLOW, CFG-ADMIN | Compare a new realm with an export of a new Keycloak 26.8.4 realm |
| U15 | Events | `plasma` | U11, U03 | 10 | ADM-EVT-01 to 09, ADM-EVT-11 | Each login and admin call gives the same event JSON as Keycloak |

## Login

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U16 | Pages, themes and languages | `skin` | U11, U04 | 41 | PAGE-THEME, PAGE-LOGIN-01, PAGE-LOGIN-37 to 40, PAGE-LOGIN-44 to 53, PAGE-JS-01 to 06, PAGE-JS-08 to 09, PAGE-JS-12 to 13, PRV-SRV-19, PRV-SRV-21 to 23, HTTP-REALM-16 to 18, ADM-MODEL-12 | Escape hostile text in all pages; every locale has a value for each key |
| U17 | Flow engine and password login | `antigen` | U16, U14, U10, U15 | 39 | AUTH-ENG-01 to 11, AUTH-EXE-01 to 04, AUTH-EXE-08 to 14, AUTH-EXE-16 to 17, AUTH-EXE-32, AUTH-EXE-38 to 40, AUTH-CRED-01, PAGE-LOGIN-02 to 04, PAGE-LOGIN-24 to 25, HTTP-LOGIN-01 to 04, PRV-SRV-16 | Walk through each flow with a cookie jar, two tabs and an expired session |
| U18 | Password policy and brute force | `antigen` | U17 | 24 | AUTH-PWD, AUTH-ENG-12, HTTP-RLM-47 to 49, PRV-SRV-14, CLI-KC-10 | Attack one account from two replicas; compare wait times |
| U19 | One-time codes and recovery codes | `antigen` | U17 | 11 | AUTH-EXE-05, AUTH-EXE-15, AUTH-EXE-31, AUTH-EXE-41, AUTH-CRED-05, AUTH-REQ-03, AUTH-REQ-12, PAGE-LOGIN-05 to 08 | Set up a device, use a code twice, use a code of the next period |
| U20 | Email and action tokens | `skin` | U17 | 38 | PAGE-MAIL-01 to 06, PAGE-MAIL-09, PAGE-MAIL-12 to 19, ADM-EVT-10, PRV-SRV-20, AUTH-ENG-13, AUTH-TOK-01 to 03, AUTH-TOK-05, AUTH-EXE-18 to 21, AUTH-REQ-04, AUTH-REQ-13, PAGE-LOGIN-09 to 10, PAGE-LOGIN-14, PAGE-LOGIN-17, HTTP-LOGIN-05 to 08, HTTP-RLM-23 to 24 | Read mails in a fake SMTP server; use a link twice, late, and in another browser |
| U21 | Registration and profile actions | `antigen` | U20, U18 | 23 | AUTH-FORM, AUTH-REQ-01 to 02, AUTH-REQ-05, AUTH-REQ-08 to 11, PAGE-LOGIN-11 to 12, PAGE-LOGIN-15 to 16, PAGE-LOGIN-33 to 34, HTTP-LOGIN-09 to 10, HTTP-LOGIN-16 to 17 | Register with each profile rule; hostile field names and values |
| U22 | Security keys and passkeys | `antigen` | U17 | 15 | AUTH-EXE-36 to 37, AUTH-EXE-43, AUTH-CRED-03 to 04, AUTH-REQ-06 to 07, PAGE-LOGIN-28 to 32, PAGE-JS-07, PAGE-JS-10 to 11 | W3C vectors for registration and login; needs a decision on CONF-01 |

## OpenID Connect

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U23 | Code flow and tokens | `vein` | U17, U13 | 80 | OIDC-GRANT-01, OIDC-GRANT-04 to 05, OIDC-REQ-01 to 04, OIDC-REQ-08 to 10, OIDC-REQ-16 to 17, OIDC-RM-01 to 03, OIDC-RT, OIDC-CLAIM, OIDC-ERR, OIDC-TOKEN-01 to 04, OIDC-TOKEN-06 to 08, OIDC-TOKEN-18, OIDC-CAUTH-01, HTTP-OIDC-01 to 04, HTTP-OIDC-17 to 19, HTTP-REALM-01 to 03, PAGE-OTHER-05 | Run a real client library login; use a code twice; compare claims with Keycloak |
| U24 | Scopes, mappers and consent | `vein` | U23 | 43 | OIDC-SCOPE, OIDC-MAP, OIDC-TOKEN-15, OIDC-TOKEN-17, PAGE-LOGIN-22, HTTP-LOGIN-15 | Compare the claims of each mapper in the four targets |
| U25 | Introspection, revocation and UserInfo | `vein` | U24 | 11 | OIDC-TOKEN-09 to 10, OIDC-TOKEN-12 to 14, HTTP-OIDC-05 to 10 | Tokens that are expired, revoked, or from another realm |
| U26 | Client authentication and service accounts | `vein` | U23 | 22 | OIDC-CAUTH-02 to 06, OIDC-GRANT-02, AUTH-EXE-33 to 34, PRV-X509, PRV-CACHE-02 to 03, PAGE-LOGIN-27, HTTP-RLM-63, HTTP-REALM-08 to 09 | Replay an assertion on another replica; false certificate headers |
| U27 | Logout | `vein` | U23 | 23 | OIDC-LOGOUT, HTTP-OIDC-11 to 16, HTTP-OIDC-20 to 23, PAGE-LOGIN-35 to 36, PAGE-OTHER-02 to 04 | Logout reaches each client once; a slow client does not block |
| U28 | Discovery | `vein` | U26, U27 | 66 | OIDC-DISC, HTTP-REALM-04 to 07, HTTP-WK-01 to 02 | Compare the document with Keycloak for each set of features |
| U29 | Pushed, signed and bound requests | `vein` | U26, U07 | 13 | OIDC-REQ-05 to 07, OIDC-REQ-12 to 14, OIDC-REQ-18, OIDC-REQ-20, OIDC-RM-04 to 07, HTTP-OIDC-24 | OpenID conformance cases for FAPI; replayed proofs |
| U30 | Device flow and CIBA | `vein` | U26 | 18 | OIDC-DEV, OIDC-CIBA, OIDC-GRANT-07 to 08, HTTP-OIDC-25 to 31, PAGE-LOGIN-23, PRV-EXT-01 | Poll too fast; approve and refuse; a code of another client |
| U31 | Token exchange and assertion grants | `vein` | U24, U26 | 5 | OIDC-TX, OIDC-GRANT-06, OIDC-GRANT-10 | Exchange with fewer scopes; refuse a wrong audience |
| U32 | Client registration | `vein` | U28 | 68 | OIDC-REG, OIDC-REGPOL, OIDC-CONV, OIDC-ATTR, DEF-REGPOL, HTTP-REG, HTTP-RLM-01, HTTP-RLM-56 to 59 | Register without rights, with an initial token and with a changed token |
| U33 | Client policies | `vein` | U29, U32 | 71 | ADM-COND, ADM-EXEC, ADM-PROF, ADM-MODEL-02, HTTP-RLM-50 to 53, PRV-SRV-15 | Each executor refuses one bad client and one bad request |

## Administration

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U34 | Admin access and realms | `serum` | U25 | 42 | HTTP-ADM-03 to 05, HTTP-ADM-12 to 14, HTTP-RLM-08 to 10, HTTP-RLM-13 to 22, HTTP-RLM-25 to 28, HTTP-RLM-31 to 39, HTTP-RLM-41 to 46, HTTP-RLM-60 to 61, HTTP-RULE-12, PRV-EXT-04 | Each admin role sees only what Keycloak shows |
| U35 | Admin: clients, scopes and roles | `serum` | U34 | 93 | HTTP-CLI-01 to 25, HTTP-CLI-28 to 42, HTTP-SCOPE, HTTP-ROLE, HTTP-RLM-02 to 07 | Run the Java admin client against it |
| U36 | Admin: users and groups | `serum` | U34, U20 | 56 | HTTP-USER-01 to 35, HTTP-USER-43 to 51, HTTP-USER-54 to 64, ADM-MODEL-13 | Large searches and paging; users of another realm |
| U37 | Admin: flows and required actions | `serum` | U34 | 39 | HTTP-AUTHN | Copy, change and break a flow, then log in |
| U38 | Import and export | `serum` | U35, U36, U37 | 19 | ADM-IMP, CFG-IMP, CFG-EXP, HTTP-RLM-29 to 30 | Import exports of Keycloak 26.8.4 and older; export and compare |
| U39 | Command-line tools | `scalpel` | U38 | 45 | CLI-ADM, CLI-REG, CLI-KC-01 to 09, CLI-KC-11 to 17, PRV-SRV-11 | Run commands against a server; compare exit codes and output |
| U40 | API description and client API v2 | `serum` | U35, U33 | 16 | HTTP-V2, HTTP-MGMT-07 to 08, CFG-OAPI, PRV-SRV-25, ADM-MODEL-04, HTTP-RLM-54 to 55, PAGE-OTHER-06 | Validate the description; compare v1 and v2 results |

## SAML

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U41 | XML signatures and encryption | `artery` | U06 | 15 | SAML-SIG, SAML-CRYPT | Signature wrapping attacks, entity bombs, documents signed by other tools |
| U42 | SAML identity provider | `artery` | U41, U17 | 70 | SAML-BIND, SAML-MSG, SAML-NAMEID, SAML-ATTR, SAML-MAP, SAML-LOGOUT, SAML-INST, HTTP-SAML, PAGE-LOGIN-41 | Log in with another SAML product for each binding |

## Federation

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U43 | Broker core and OIDC providers | `graft` | U21, U25 | 93 | FED-IDP-01 to 03, FED-IDP-08 to 09, FED-CFG-01 to 16, FED-CFG-25, FED-MAP-01 to 11, FED-BRK-01 to 03, FED-BRK-05 to 06, AUTH-EXE-07, AUTH-EXE-22 to 29, AUTH-TOK-04, AUTH-REQ-14, OIDC-REQ-15, PAGE-LOGIN-13, PAGE-LOGIN-18 to 21, PAGE-MAIL-07, HTTP-LOGIN-11 to 14, HTTP-BROKER-01 to 09, HTTP-BROKER-16 to 18, HTTP-IDP-01 to 19, PRV-STORE-08, PRV-CACHE-05 | Two Hemlock realms as provider and client; mix-up and replay |
| U44 | Social and workload providers | `graft` | U43 | 27 | FED-SOC, FED-MAP-20 to 28, FED-IDP-06 to 07, FED-CFG-23 to 24, HTTP-BROKER-14 to 15 | A fake server for each provider with recorded answers |
| U45 | SAML providers | `graft` | U43, U42 | 16 | FED-IDP-04, FED-CFG-17 to 21, FED-MAP-14 to 19, HTTP-BROKER-10 to 13 | Unsigned, wrongly signed and replayed assertions |
| U46 | LDAP | `graft` | U12, U05 | 43 | FED-UST-01, FED-LDAP, FED-LMAP, FED-STOR, PRV-STORE-07, HTTP-IDP-20 to 27, PRV-EXT-05 | A test directory; filter injection; server down during a login |
| U47 | Kerberos and SSSD | `graft` | U46 | 9 | FED-UST-02 to 04, FED-KRB, AUTH-EXE-06 | Recorded tickets and a keytab; a real KDC, a false one, and one that is down |

## Authorization

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U48 | Policy engine | `lymph` | U35 | 52 | ADM-AUTHZ-01 to 03, ADM-AUTHZ-07 to 08, ADM-POL, HTTP-AZ, PRV-STORE-10, PRV-SRV-27 | Truth tables for strategies and logic; policies that refer to each other |
| U49 | UMA | `lymph` | U48 | 22 | ADM-AUTHZ-04 to 06, HTTP-UMA, HTTP-WK-03, OIDC-GRANT-03, OIDC-TOKEN-11 | Ask, approve and use a ticket; tickets of another user |
| U50 | Fine-grained admin permissions | `lymph` | U48, U36 | 12 | ADM-FGAP, HTTP-RLM-11 to 12, HTTP-CLI-26 to 27, HTTP-USER-52 to 53 | A limited administrator cannot give rights to itself |
| U51 | AuthZEN | `lymph` | U48 | 4 | HTTP-AZEN, HTTP-WK-06, PRV-EXT-02 | AuthZEN interoperability cases |

## Organizations and workflows

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U52 | Organizations | `plasma` | U43, U36 | 54 | ADM-ORG, HTTP-ORG, FED-BRK-04, AUTH-EXE-30, AUTH-EXE-42, AUTH-TOK-06, OIDC-TOKEN-16, PAGE-LOGIN-26, PAGE-MAIL-08, PRV-STORE-09 | Invite, join and leave; a member of two organizations |
| U53 | Workflows | `plasma` | U15, U36, U20 | 44 | ADM-WF, ADM-WFEVT, ADM-WFCOND, ADM-WFSTEP, ADM-EVT-12, HTTP-WF, PAGE-MAIL-10 | Two replicas and a fake clock; each step runs once |

## Consoles

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U54 | Account API and console | `skin` | U21, U24 | 49 | HTTP-ACCT, PAGE-ACCT, PRV-SRV-24 | A user reads and changes only their own data; needs a decision on CONF-04 |
| U55 | Admin console and welcome page | `skin` | U38, U48, U46 | 62 | PAGE-ADMIN, HTTP-ADM-01 to 02, HTTP-ADM-06 to 11, HTTP-UI, PRV-EXT-03, HTTP-REALM-13 to 15, PAGE-OTHER-01 | One browser test for each area; needs a decision on CONF-03 |

## Small protocols

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U56 | Docker registry | `capillary` | U26 | 4 | PRV-EXT-06, HTTP-DOCK, AUTH-EXE-35, OIDC-VCMAP-01 | `docker login` and `pull` against a registry |
| U57 | SCIM | `capillary` | U36 | 16 | PRV-SCIM, HTTP-SCIM, HTTP-SCIMRT | Filter parser with hostile input; PATCH cases of RFC 7644 |
| U58 | Shared signals | `capillary` | U15, U05 | 40 | PRV-SSF, ADM-EVT-13, HTTP-SSF, HTTP-WK-07 to 08 | A fake receiver that is slow, down or refuses |
| U59 | Credential issuance | `capillary` | U24, U07 | 40 | PRV-VC, OIDC-VCMAP-02 to 09, OIDC-GRANT-09, OIDC-REQ-11, OIDC-REQ-19, OIDC-TOKEN-05, OIDC-TOKEN-19, HTTP-VC, HTTP-WK-04 to 05, HTTP-USER-36 to 42, AUTH-TOK-07, AUTH-REQ-15, PAGE-LOGIN-43, PAGE-MAIL-11 | Wallet test vectors for each format; wrong proofs |
| U60 | Credential login (OID4VP) | `graft` | U43, U59 | 9 | FED-IDP-05, FED-CFG-22, FED-MAP-12 to 13, HTTP-BROKER-19 to 22, PAGE-LOGIN-42 | Wallet test vectors; an answer for another session |

## Kubernetes and extensions

| Unit | Name | Package | Needs | Rows | Items | How to test it alone |
|---|---|---|---|---|---|---|
| U61 | Operator | `surgeon` | U38, U40 | 43 | OPER-CRD, OPER-SPEC, OPER-CTL | A test cluster: create, change, update and delete each resource |
| U62 | Multi-site | `marrow` | U10 | 2 | PRV-CACHE-07, HTTP-REALM-10 | Needs a decision on CONF-21 |
| U63 | Extensions and scripts | `heart` | U33, U48 | 16 | PRV-SPI, PRV-SCRIPT, PRV-SRV-26 | Needs decisions on CONF-08 and CONF-09 |

## Shortest way to a first login

A minimum server for OpenID Connect logins needs U01, U02, U03, U04, U06, U08, U09, U10, U11, U12, U13, U14, U15, U16, U17 and U23. Units that need a decision from [conflicts.md](conflicts.md) come late or stand alone, so an open decision does not block the others: U22, U47, U54, U55, U62 and U63.

## How this was checked

An `awk` script read all rows and all units. It confirmed that every row is in exactly one unit and that no unit needs a later one.
