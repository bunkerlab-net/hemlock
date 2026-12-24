# graft

The LDAP client of Hemlock, and the rules by which Keycloak reads and writes a directory. It does not store or import users yet, and it has no Kerberos.

## Names

| Name | Meaning |
| --- | --- |
| `Donor` | How to reach a directory: servers, account, time limits, size of the pool |
| `Bank` | A bounded pool of connections to one donor, and every operation |
| `Crossmatch` | The result of a password check |
| `Harvest` | The result of a search |
| `Drip` | A search that arrives page by page. Linear, so the owner must call `end_drip` |
| `Shunt`, `Lumen` | Internal: one LDAP connection, and its socket with or without TLS |

`Dn`, `Filter`, `Search`, `Change`, `Entry` and `Vendor` keep their usual names.

## Rules that it keeps

- Names and filters are values, not text. A user's input is only ever a value inside them, so it cannot change their meaning. Only the custom filter of an administrator is parsed.
- A password check has its own connection, which never enters the bank. An empty name or password is refused before anything is sent, because many servers accept it as an anonymous login.
- With StartTLS, no password leaves before TLS is active.
- A search is repeated once if the server had closed the connection in the meantime. A change is never repeated: the caller gets `Dropped` and decides.
- Bytes from the server cannot cause a trap. A message may have 16 MiB and 16 levels, and `Donor.result_limit` bounds a whole result. Only a search may have a reply above 256 KiB.
- `Donor.read_limit_ms` bounds the wait for each message, and `Donor.total_limit_ms` a whole search or tree deletion. Only the name lookup has no limit of ours, because the system's resolver cannot be interrupted.
- An entry counts as missing only if the server says so. If the server refuses the service account, the error is `LoginRefused`, whatever its code.
- Errors contain no credentials and no connection URLs.

## Differences from Keycloak

- TLS 1.3 only, and the certificate must name the host as a subject alternative name. There are no client certificates.
- Reading has a limit of 30 seconds unless configured. Keycloak waits without a limit.
- Connections with StartTLS are pooled too.
- A connection URL with a path, a query, a user or a comma is refused.
- Referrals are returned and not followed.
- `Harvest.cut_short` tells when the server's limit cut a result short.
- A DN with a comma at the end, a stray backslash or an escape that is not UTF-8 is refused. An escaped space at the end of a value is kept.
- A generalized time without a zone counts as UTC. Java uses the zone of the server.

## Tests

```sh
blood test packages/graft
scripts/test-graft.sh
```

The script also runs the client against OpenLDAP in Docker. Active Directory and the other vendors are tested only by their rules, not on real servers.
