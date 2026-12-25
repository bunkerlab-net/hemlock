# valve

Kerberos for logins: with the ticket of a browser, and with a password that the Kerberos server (KDC) checks. It knows AES only. The behaviour is that of Keycloak 26.8.4, except for the [differences](#differences-from-keycloak).

It finds out who somebody is. It does not find or store users, and it has no routes.

## Use

```blood
// The `config` of a provider `ldap` or `kerberos`. The options are the same for the whole server.
let settings = valve.Settings.from_config(config)?

// A login with a ticket. `memory` is what the last answer of this login gave, if it was `Again`.
match move valve.greet(options, settings, authorization, memory, takes_ticket)? {
    .Welcome { principal, header, delegated } => { /* the user is in */ }
    .Again { header, memory } => { /* status 401 with `header`, and keep `memory` */ }
    .Refused { reason } => { /* log the reason and go on with the next way to log in */ }
}

// A password. One clamp for the whole replica, shared with `graft` and `antigen`.
provide { graft.Clamp.Live(places, graft.share_of_one(options.places())) } {
    match valve.check_password(options, settings, username, password)? {
        .Match { principal } => { /* the password is right */ }
        .Mismatch { reason } => { /* the same answer for every reason, and log it */ }
    }
}
```

| Task | Call |
| --- | --- |
| Ask a browser for a ticket | Status 401 with `WWW-Authenticate: ` and `CHALLENGE` |
| Whether a provider takes tickets, and whether passwords go to the KDC | `Uses.of_ldap`, `Uses.of_kerberos` |
| Find the user of a ticket in a directory | `Settings.user_filter`, then `Settings.is_entry_of` |
| Whether the KDC knows a user | `is_known`, which the provider `kerberos` asks before it creates one |

## What callers must do

- **Let in only `Welcome` and `Match`,** and only the user of that `principal`. The user attribute `KERBEROS_PRINCIPAL` has `principal.to_text()`.
- **Send `header` with the answer** of a `Welcome` too. It proves to the browser that this is the right server.
- **Keep `memory` in the authentication session,** and delete it after `Welcome` and `Refused`.
- **Greet once for each token.** The second time it is `Replayed`. If a user storage provider does not find the user, give the `principal` to the next provider and not the token.
- **Call `greet` outside of a transaction.** If the transaction around it fails, the token is forgotten and works again.
- **Give one answer for every `Mismatch`** and count it as a wrong password. `Error` and `graft.Busy` say nothing about the user, so do not count them. Answer `Busy` with status 503.
- **Protect `delegated`.** It is as good as the user's password for the life of the ticket. Set `takes_ticket` only if a client of the realm has the mapper `gss_delegation_credential`. Never log the value.
- **Pass the user's `KERBEROS_PRINCIPAL` to `check_password`,** or the username if there is none.
- **Keep realms apart when you create a user.** The provider `kerberos` finds users by `KERBEROS_PRINCIPAL`. A new user from another realm than `kerberosRealm` gets the username `john@other.org`, as in Keycloak, and never `john`.
- **Allow large request heads.** A ticket of Active Directory can have 64 KB. The HTTP port takes header lines of 64 KB, and the [HTTPS port](../../docs/deployment.md#serve-https-without-a-gateway) only 8 KiB.

## Settings

`Options` has them. The part of the server that uses this package has to add them to `heart.settings()`, which refuses names that it does not know.

| Name | Meaning | Default |
| --- | --- | --- |
| `HEMLOCK_KRB5_CONFIG` | Path of `krb5.conf` | `/etc/krb5.conf`, if it exists |
| `HEMLOCK_KERBEROS_TIMEOUT_MS` | The longest that one password check takes, with all its messages. When the system looks up the name of a KDC, it has a time limit of its own | 10000 |

The key table and `krb5.conf` are files, which every replica needs at the same path. In Kubernetes, mount them from a secret and a config map. They are read for each login, so a new key counts at once.

### krb5.conf

These parts count, and everything else is skipped:

- `[libdefaults]`: `clockskew` in seconds, `dns_lookup_kdc`, and `dns_fallback` if the former is missing.
- `[realms]`: `kdc` as a host or a host and a port. IPv6 addresses and `https://` do not work. If a realm has several sections, they count together.
- `include` and `includedir`.

A realm without a `kdc` is looked up in DNS, as Java does: the SRV records `_kerberos._tcp` and then `_kerberos._udp`, over TCP from the name servers in `/etc/resolv.conf`. The first server in the order of priority and weight is asked first.

### Key tables

Files of MIT Kerberos and of `ktpass` work, with any number of versions of a key. Keep the old key in the file until all tickets for it are over, 10 hours by default. An account of Active Directory needs "This account supports Kerberos AES 256 bit encryption", or its tickets use RC4 and are refused.

### Which tickets count

- A ticket has to name `serverPrincipal`. Another name of the same kind, such as `HTTP/sso` for `HTTP/sso.example.org`, counts if the key table has it too. Names have no case.
- A ticket may be from any realm that the KDC trusts, as in Keycloak. `allowedKerberosRealms` is about passwords.
- A ticket that came through other realms counts if the KDC has checked them, if they lie between the two realms by their names, or if `allowedKerberosRealms` has them. `capaths` is not read.
- A ticket of `WELLKNOWN/ANONYMOUS` belongs to nobody.
- With `krbPrincipalAttribute`, the directory finds the user by name and realm. Without it, the name alone has to be enough, and so it finds only users of `kerberosRealm`. Set the attribute if users come from several realms.
- A ticket with authorization data that is not marked as optional is refused, as RFC 4120 wants it. The group list of Active Directory is optional.
- Channel bindings and the addresses in a ticket are not compared, because a gateway may stand between the browser and us.

## How a password is checked

1. The user logs in at the KDC of the realm with an encrypted timestamp. This proves the password to the KDC.
2. With that login we ask for a ticket for `serverPrincipal`, over other realms if the user is from one.
3. The ticket has to open with our key table, name the same user, come from this login, and have the key that the KDC told us.

Every answer has to belong to our question: the same user, realm, service and random number, and a ticket that starts now. If a KDC does not answer, the next one of the realm is asked, and stays the first for the rest of the check.

Whoever only plays the KDC fails at step 3, whatever password was typed. Errors of a KDC have no proof, so they never lead to anything but a refusal.

Wrong passwords go to the real KDC, which may lock the account after some of them.

## Differences from Keycloak

- No RC4 and no DES, and no Kerberos over UDP.
- `disable-kerberos-authentication-round-trip` does not exist. Step 3 above always counts.
- Several steps of SPNEGO work, for browsers that prefer something else to Kerberos.
- Used tokens are in the database, so a token works once on all replicas together. All realms share them.
- Without `krbPrincipalAttribute`, a ticket finds only users of `kerberosRealm`.
- `debug` changes nothing. Every reason is always returned.

## The ticket that a user passes on

A browser can be set up to send the user's own ticket along. Keycloak puts it into the session note `gss_delegation_credential`, and a mapper copies it into tokens. The value is a Java object, `javax.security.auth.kerberos.KerberosTicket`, in Java's serialization format and base64. Applications read it with `KerberosSerializationUtils` of `keycloak-common`.

Those bytes depend only on the ticket, so `delegated` has the same ones. The files in `testdata` are from Java 21, and ours are equal to them, also for a ticket without the time of the login, which a browser may leave out. A ticket that is over already is not passed on.

The addresses that a ticket can name are left out of the object, because that class refuses them. Keycloak plans to remove the feature.

## Files

| File | Contents |
| --- | --- |
| `valve.blood` | Settings, principals, and why something is refused |
| `greet.blood` | `Negotiate` and SPNEGO |
| `ticket.blood` | Opening tickets and checking them |
| `kdc.blood` | Password checks |
| `keytable.blood`, `config.blood`, `dns.blood` | Key tables, `krb5.conf` and SRV records |
| `delegate.blood` | The ticket that a user passes on |
| `message.blood` | The messages of Kerberos |

The encryption is in `clot`, the ASN.1 code in `graft`, and the socket in `lumen`.

## Tests

```sh
blood test packages/valve
scripts/test-valve.sh
```

The script needs `krb5kdc`, `kadmin.local`, `kinit`, `gss-client`, and a curl with SPNEGO. It starts a KDC on a local port as an ordinary user, and says NOT TESTED if a program is missing. CI does not run it yet. Active Directory was never tested.
