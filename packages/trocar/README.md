# trocar

The LDAP client of Hemlock, and the rules by which Keycloak reads and writes a directory. It knows no users of a realm: `graft` will store and import them with it. Kerberos is in [`valve`](../valve/README.md), which uses the ASN.1 code of this package.

## Names

| Name | Meaning |
| --- | --- |
| `Donor` | How to reach a directory: servers, account, time limits, size of the pool |
| `Bank` | A bounded pool of connections to one donor, and every operation |
| `Crossmatch` | The result of a password check |
| `Harvest` | The result of a search |
| `Drip` | A search that arrives page by page. Linear, so the owner must call `end_drip` |
| `Shunt` | Internal: one LDAP connection, over a socket of the package `lumen` |
| `Clamp` | How many logins may wait for directories, Kerberos servers and identity providers at once |

`Dn`, `Filter`, `Search`, `Change`, `Entry` and `Vendor` keep their usual names.

## Rules that it keeps

- Names and filters are values, not text. A user's input is only ever a value inside them, so it cannot change their meaning. Only the custom filter of an administrator is parsed.
- A password check has its own connection, which never enters the bank. An empty name or password is refused before anything is sent, because many servers accept it as an anonymous login.
- With StartTLS, no password leaves before TLS is active.
- A search is repeated once if the server had closed the connection in the meantime. A change is never repeated: the caller gets `Dropped` and decides.
- Bytes from the server cannot cause a trap. A message may have 16 MiB and 16 levels, and `Donor.result_limit` bounds a search or one page of it, 32 MiB unless configured. Only a search may have a reply above 256 KiB.
- `Donor.read_limit_ms` bounds the wait for each message, and `Donor.total_limit_ms` a whole search or tree deletion. `Donor.login_limit_ms` bounds everything that a login waits for, 10 seconds unless configured, with all servers of the directory together. Only the name lookup has no limit of ours, because the system's resolver cannot be interrupted.
- An entry counts as missing only if the server says so. If the server refuses the service account, the error is `LoginRefused`, whatever its code.
- Errors contain no credentials and no connection URLs.

## What callers must do

- **Use `Bank.look_up` and `Bank.crossmatch` in a login.** The other operations may take minutes.
- **Provide one `Clamp` for the whole replica,** as below. A login that waits for a server holds a worker. It shares its places with the password hashes of [`antigen`](../antigen/README.md#when-many-log-in-at-once), and both together leave a quarter of the workers alone. One server cannot take the last quarter of the places, so other logins go on when it hangs.
- **Answer `Busy` with status 503,** and do not count it as a wrong password. Nobody waits for a place, because whoever waits holds a worker too.
- **Read a large directory with `start_drip` and `next_page`,** where each page has a limit of its own. `search_all` holds everything in memory, and has the limit of one answer.
- **Ask `valve.Uses.of_ldap`** whether the passwords of a provider go to the Kerberos server. Then do not call `crossmatch`.
- **Store what `new_kerberos_principal` returns** in the user attribute `KERBEROS_PRINCIPAL` when a user is read again. When a user is imported, Keycloak stores the principal with its realm in capital letters, as `valve.Principal` has it.

```blood
fn serve(options: antigen.HemostatOptions, places: std.sync.Semaphore) {
    provide { antigen.Hemostat.Live(options, places), trocar.Clamp.Live(places, trocar.share_of_one(options.places())) } { ... }
}

let options = antigen.HemostatOptions.fit(processors, workers)
serve(options, std.sync.Semaphore.new(options.places()))
```

## Differences from Keycloak

- TLS 1.3 only, and the certificate must name the host as a subject alternative name. There are no client certificates.
- Reading has a limit of 30 seconds unless configured.
- Connections with StartTLS are pooled too.
- A connection URL with a path, a query, a user or a comma is refused.
- Referrals are returned and not followed.
- `Harvest.cut_short` tells when the server's limit cut a result short.
- A DN with a comma at the end, a stray backslash or an escape that is not UTF-8 is refused. An escaped space at the end of a value is kept.
- A generalized time without a zone counts as UTC. Java uses the zone of the server.

## Tests

```sh
blood test packages/trocar
scripts/test-trocar.sh
```

The script also runs the client against OpenLDAP in Docker. Active Directory and the other vendors are tested only by their rules, not on real servers.
