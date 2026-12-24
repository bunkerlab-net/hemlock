# antigen

What proves that people are who they say they are. Today this package has passwords, one-time codes and
recovery codes, with the rules of a realm about them. The behaviour is that of Keycloak 26.8.4. The tests
take the steps that `scripts/record-antigen.sh` took with a real one, and compare every answer.

## Use

```blood
// One for the whole replica. All listeners share it, and so its limits hold for all of them.
provide { antigen.Hemostat.Live(antigen.HemostatOptions.fit(processors, workers)) } {
    // What the realm and the server settings say. Make it anew when the realm changes.
    let rules = antigen.Rules.of_realm(realm, antigen.policy.Hashing.default())?

    // Also when nobody has the username. That takes as long as the real thing.
    let checked = antigen.password.check(rules, marrow.user.find_by_username(realm_id, username)?, password) catch {
        antigen.Busy {} => return unavailable(),
        e => fail e,
    }
    if !checked.is_right() { return wrong_password() }
}
```

| Task | Call |
| --- | --- |
| Check a password at a login | `password.check` |
| Change or reset a password | `password.set` |
| Whether a password is too old | `password.is_expired` |
| Check the password of a registration | `password.check_policy` |
| Check and hash a password for a user who is not stored yet | `password.prepare` |
| Take `credentials` from the admin API or a realm file | `credential.prepare`, then `credential.store` |
| Show credentials, or export them with their secrets | `credential.list`, `credential.export` |
| Rename, order and delete credentials | `credential.rename`, `credential.move_after`, `credential.remove` |
| Check a one-time code | `otp.devices`, then `otp.check` |
| Set up an authenticator app | `otp.new_secret`, `OtpPolicy.uri`, `otp.secret_text`, then `otp.enrol` |
| Recovery codes | `recovery.new_codes`, `recovery.store`, `recovery.check`, `recovery.supply` |
| Read, check and write a password policy | `policy.parse`, `Policy.check_lists`, `Policy.text` |
| The rules that the admin pages offer | `policy.kinds` |
| Store a list of forbidden passwords | `denylist.from_file`, then `denylist.save` |

## What callers must do

- **Always check.** Call `password.check` with what the search for the username found, also if that is nobody. It takes the
  same work for everybody. Pass `.None` for users who are locked after too many failures.
- **Let in only `Right`.** Give one answer for all others. For `Disabled`, Keycloak says that the account is disabled:
  `accountDisabledMessage` on the page, and "Account disabled" for the direct grant.
- **Count failures.** This package does not count them and locks nobody. Do that for passwords, one-time codes and
  recovery codes. A code has only six digits.
- **Answer `Busy` with status 503.** It is no wrong password, so do not count it.
- **Log `ListMissing` and `Ready.warnings`.** Only an administrator can do something about them.
- **Stay outside of transactions.** `password.check`, `password.prepare`, `credential.prepare` and
  `otp.check` must not run inside one. The first three are slow. A code that was used up works again if the
  transaction around `otp.check` fails. `credential.store` belongs in the transaction that creates the user.
- **Check the policy when a realm is saved.** `policy.parse` and then `check_lists`. Answer `Rejected` with
  status 400 and `errorMessage`.
- **Refuse a blank password** at `reset-password` with "Empty password not allowed".
- **Keep the secret of a new device and new recovery codes on the server** until `otp.enrol` or
  `recovery.store`. Never take them back from a form.
- **After a login with a password**, ask `password.is_expired`, and add the required action
  `UPDATE_PASSWORD` if so. `Policy.max_auth_age` counts for the page that changes a password.
- **Clear `credentials` from admin events and logs.** They have plain passwords and secrets.
- **Look after permissions, events and texts.** A `Violation` has the key of a message and its words, and `skin` has the
  texts.

`password.set` takes the required action `UPDATE_PASSWORD` away or adds it, as `is_temporary` says.
`recovery.check` deletes the credential with its last code, and then adds `CONFIGURE_RECOVERY_AUTHN_CODES`.

## Two replicas at once

- A TOTP code is stored when it is used, until its time is over. Only one login can store it. The time is that of the
  database, so replicas agree on it.
- An HOTP counter and a list of recovery codes change only if nobody changed them since they were read.
- `password.set` compares the stored passwords again when it has locked the user. If somebody changed them, it begins
  again.
- A login that hashes a password anew leaves it alone if it was changed meanwhile.

## What hashes cost

One check with Keycloak's defaults, on a busy machine with 12 cores:

| Algorithm | Time | Memory |
| --- | --- | --- |
| `argon2`: 7 MB, 5 passes | 9 ms | 7 MB |
| `pbkdf2-sha256`: 600,000 iterations | 60 ms | none |
| `pbkdf2-sha512`: 210,000 iterations | 84 ms | none |
| `pbkdf2`: 1,300,000 iterations | 596 ms | none |

The build in our images, with 96 logins at the same moment:

| Processors | At once | Logins a second | Peak memory of the process |
| --- | --- | --- | --- |
| 1 | 1 | 80 to 100 | 8 MB |
| 4 | 1 | 90 | 9 MB |
| 4 | 2 | 150 | 16 MB |
| 4 | 4 | 215 | 30 MB |

All memory goes back to the system after each hash, which musl does and glibc does not. The whole server has 24 MB
without hashes, so with the default `memory_kib` of 128 MB it stays below 160 MB. That fits the limit of 256 MB in the
Helm chart. Whoever raises one of them has to raise the other.

## When many log in at once

Each request that waits for its turn holds a worker. `HemostatOptions.fit(processors, workers)` leaves a quarter of the
workers of each listener free, so that the server still answers everything else. The rest hash or wait, for up to 10
seconds, and the next login gets `Busy` at once.

With 16 workers, 2 hashes at once and 200 logins with `pbkdf2`, a request for something else waited 90 seconds when
every login could wait, and less than a millisecond when only 10 could.

A listener has at most 4 workers unless `HEMLOCK_HTTP_POOL_MAX_THREADS` says otherwise. Then only 3 logins fit in at a time. Set
it to 32 or more for a server where people log in. A worker that waits costs next to no memory.

The next turn goes to the realm with the fewest hashes that run, and one realm cannot take the last quarter of the places
to wait. Nothing here knows the address of a client: limit logins from one address at the gateway, and lock users
after too many failures.

## Hostile credentials

A stored hash says itself how much work it is. `clot` has limits for that, and `memory_kib` is one more. A hash above
them is never checked: a login with it is `Broken` after the usual work. The largest one that is checked takes all of
`memory_kib`, so other logins wait for it, and a few seconds of one processor.

A password of any length is hashed. Limit the size of requests, or use the rule `maxLength`.

## Files

| File | Contents |
| --- | --- |
| `antigen.blood` | The rules of a realm, and why something is refused |
| `hemostat.blood` | How many hashes run at once, and who is next |
| `policy.blood` | The password policy as text and as rules |
| `password.blood` | Checking and changing passwords |
| `credential.blood` | `CredentialRepresentation`: plain, hashed, and the forms from before Keycloak 7 |
| `otp.blood` | One-time codes |
| `recovery.blood` | Recovery codes |
| `denylist.blood` | Forbidden passwords as Bloom filters |

## Differences from Keycloak

- **Lists of forbidden passwords** are in the database, so all replicas have the same ones and need no files.
  Keycloak's text files and `.bloom` files can be read. Under a rule whose list is gone no password is accepted, and
  `ListMissing` names the list.
- **Requests with credentials.** One that nobody could log in with is refused with status 400: without a type, with
  data that cannot be read, or with an algorithm that Hemlock does not have.
- **Realm files.** Such a credential is kept as it is, and `Ready.warnings` says whose it is and why it does not
  work. Without a type, or without JSON, the file is refused, as Keycloak does.
- **Both.** Old passwords are kept. An empty `value` is skipped. Recovery codes without a date get one.
- **Policies.** `hashIterations` must be -1 or from 1 to 10,000,000. Wrong numbers and unknown lists always get
  status 400. `recoveryCodesWarningThreshold` works also when the feature is off.
- **Old passwords.** A new password is compared with at most 100 of them.
- **One-time codes** need 6 to 8 digits, HmacSHA1, HmacSHA256 or HmacSHA512, and look at most 100 codes ahead.
- **Many logins at once** get `Busy` when too many wait already.
- **Patterns** have the limits of [`phenotype.pattern`](../phenotype/README.md#differences-from-keycloak).

## Tests

`testdata/` was recorded by `scripts/record-antigen.sh`, which also gives Keycloak credentials that Hemlock made and logs
in with them. The secrets in it belong to nothing.

`blood test packages/antigen` uses SQLite only. `scripts/test-marrow.sh` also uses PostgreSQL.
