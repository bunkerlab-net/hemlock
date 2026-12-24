# Decisions

The customer's answers to [conflicts.md](conflicts.md), given on 2026-12-24.

## Decided by the customer

| Conflict | Decision |
|---|---|
| CONF-01, CONF-02, CONF-05 | One small hand-written JavaScript file is allowed, only where a browser offers no other way: security keys and passkeys, forms that submit themselves, and the session status iframe. It has no dependencies and no build step. Every page except those for security keys and the iframe must also work without it. |
| CONF-03, CONF-04 | The admin and account consoles are server-rendered HTML in Blood, with every setting available. |
| CONF-11 | Write the server side of Kerberos (SPNEGO) in Blood, for AES tickets only. |
| CONF-20 | Hemlock has its own schema. Realms move by export and import, and a tool also copies a Keycloak PostgreSQL database directly. |
| CONF-26 | Only `HEMLOCK_*` setting names. |

## Proposed to the customer, who did not object

| Conflict | Decision |
|---|---|
| CONF-08, CONF-09 | No Java extensions and no JavaScript policies, mappers or authenticators. An import that uses one fails with a clear message. |
| CONF-12 | No SSSD. Use LDAP for the same directory. |
| CONF-15, CONF-16 | TLS 1.3 and IPv4 only, until Blood supports more. |
| CONF-18 | No FIPS mode. |
| CONF-19 | PostgreSQL 19 and SQLite only. |
| CONF-21 | No Infinispan. |

## Open

CONF-06, CONF-07, CONF-10, CONF-13, CONF-14, CONF-17, CONF-22 to CONF-25 and CONF-27 are not decided. Decide each one in the unit that needs it, and record it here.
