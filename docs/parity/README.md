# Parity with Keycloak 26.8.4

Everything Keycloak 26.8.4 does, one row for each item, with the place in its source and the package that will do it in Hemlock. The rows come from the source tree and not from memory or from Keycloak's documentation.

| File | Contents | Rows |
|---|---|---|
| [http-endpoints.md](http-endpoints.md) | Every path and method, request rules | 655 |
| [oidc.md](oidc.md) | Grants, tokens, claims, mappers, discovery, algorithms | 306 |
| [saml.md](saml.md) | Bindings, messages, signatures, mappers | 78 |
| [authentication.md](authentication.md) | Flows, authenticators, required actions, policies | 135 |
| [federation.md](federation.md) | Identity providers, LDAP, Kerberos | 121 |
| [admin.md](admin.md) | Realm settings, client policies, authorization, events, organizations, workflows, import | 211 |
| [configuration.md](configuration.md) | Server options and commands, with Hemlock names | 331 |
| [features.md](features.md) | Feature flags | 80 |
| [defaults.md](defaults.md) | Contents of a new realm and the master realm | 143 |
| [providers.md](providers.md) | Storage, crypto, small protocols, all other providers | 106 |
| [pages.md](pages.md) | Pages, emails, themes, consoles | 127 |
| [operator.md](operator.md) | Kubernetes operator | 43 |
| Total | | 2336 |

Three more files plan the work:

- [conflicts.md](conflicts.md): 27 features that do not fit the rules of this project, with options for the customer.
- [decisions.md](decisions.md): what the customer decided about them.
- [order.md](order.md): 63 units of work in the order of their dependencies.

## Columns

- **ID** never changes and is never used again. New rows go at the end of their group.
- **Java source** is a path in the Keycloak 26.8.4 source tree. Read this class before you write the Blood version.
- **Level** is Keycloak's support level:
  - `default`: on in a normal server.
  - `preview` and `experimental`: off until someone turns the feature on.
  - `disabled`: supported, but off until someone turns it on.
  - `deprecated`: still works, but Keycloak plans to remove it.
- **Package** is the owner in Hemlock.
- **Status** starts as `missing` for every row that Hemlock has to do. It becomes `done` when the item works like Keycloak and has a test. `partial` says that a part works, and the row or the work notes say which. 191 rows have `n/a`, because they have no meaning in Hemlock: 133 options and commands, 24 providers, 16 pages, scripts and themes, 4 features, 3 rows about federation, 3 about SAML, 3 about the operator, 2 about OpenID Connect, 2 endpoints and request rules, and 1 default. Each row gives its reason, or [decisions.md](decisions.md#rows-that-do-not-apply) does. The customer can change that.

A row that says `missing` tells nothing about the current code. Someone may have written it already without comparing it with the row. Some rows stay `missing` because Blood cannot do them today. They say why.

## Packages

[architecture.md](../architecture.md) names the owner for most areas. These owners are proposals, because it does not mention the area:

| Area | Proposed package |
|---|---|
| Organizations and the workflow engine | `plasma`, with their REST API in `serum` |
| Client policies, client registration | `vein` |
| Login action endpoints | `antigen` |
| Event listeners for logs and metrics | `pulse` |
| Account REST API, themes, messages | `skin` |
| Host name, CORS, security headers | `heart` |
| Outbound HTTP, trust store | `cannula` |
| Vault | `spleen` |
| AuthZEN | `lymph` |
| Shared signals | `capillary` |
| OID4VP login | `graft` |

## Completeness

Each file ends with the commands that count the same items in Keycloak's source, and explains each difference. The four main counts:

| What | Keycloak | Rows | Difference |
|---|---|---|---|
| JAX-RS methods | 626 | 620 | 6 methods of two classes repeat the annotations of their interfaces |
| Entries in `META-INF/services` | 853 | 820 entries have a row | 33 are Java client libraries, adapters, Liquibase and start-up code; see [providers.md](providers.md#count) |
| `Profile.Feature` | 80 | 80 | |
| Options in `quarkus/config-api` | 232 | 233 | One method makes one more option for each cache |

Behaviour inside a class has no mechanical count. Rows about rules, for example in OIDC-CLAIM or HTTP-RULE, come from reading the code and can miss something.

## Accuracy

Sixty random rows were compared with the source again, line by line:

| Sample | Rows | Wrong | Incomplete |
|---|---|---|---|
| All files | 30 | 3 | 1 |
| Only files with hand-written descriptions | 30 | 0 | 1 |

- Wrong: HTTP-ACCT-28 and HTTP-ACCT-31 named one of two roles that give access, and OIDC-CLAIM-07 said that all tokens have `nbf`.
- Incomplete: PRV-SSF-05 left out the list of allowed URLs, and ADM-EXEC-14 left out bearer-only clients.

The error rate of the first sample is 10%, or 13% with the incomplete row. All five rows are corrected, and so are six more rows with the same mistake as HTTP-ACCT-28. Expect errors in other rows, most of all in descriptions. If a row and the Java source differ, the source is right: correct the row in the same change.
