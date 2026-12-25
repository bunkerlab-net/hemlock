# antigen

What proves that people are who they say they are: passwords, one-time codes, recovery codes, security keys and passkeys
with the rules of a realm about them, and the flows in which a browser logs somebody in. The behaviour is that of Keycloak
26.8.4. The tests take the steps that `scripts/record-antigen.sh` and `scripts/record-logins.sh` took with a real one, and compare every answer.

## Logging in

| Part | What it does |
| --- | --- |
| `pathway` | The flows of a realm in memory. `Pathways.check` refuses a flow that this server cannot run |
| `passage` | One request in a login: what is known, who the user is, what happened |
| `cascade`, `choice`, `level` | The engine: which step is next, which ones the user can choose from, which level is reached |
| `step`, `step_*` | The steps. Each answers with a verdict: done, not me, or a screen |
| `guard` | The lock after failed logins |
| `identity` | The cookies |
| `library` | Flows, rules and gates of each realm, kept while the version of the realm is current |
| `desk`, `desk_page` | Runs the engine for a request, stores the login, and draws the screen with `skin` |
| `counter` | The endpoints below `/realms/{realm}/login-actions` |

The endpoint of a protocol begins a login like this. `vein.doorstep` is the example:

```blood
antigen.desk.open(stay, "LOGIN", { d, mut t =>
    let tab = d.new_tab(mut t, client)?
    tab.state = state           // what the client wants
    d.set_restart(mut t, client, tab)?
    d.attend(mut t, client, tab, .None)?
})
```

What the next units add, and where:

| Unit | Place |
| --- | --- |
| Pages of required actions | An arm in `Desk.show_duty`, and an endpoint next to `counter.consent`. `duty.next` says which one is due, and `kc_action` is in the notes of the client |
| Registration, password reset | A flow and a route in `counter`. `verify` checks the address for them |
| Security keys, passkeys, Kerberos | A `Kind` in `step.blood`, its verdict, and a screen |
| Organizations | The step `organization` lets everybody pass until then |
| Identity providers | The screen `Broker` sends the browser to `/realms/{realm}/broker/{alias}/login` |
| Password grant | `Desk.run` with `flow` of the passage from `Pathways.for_direct_grant`. Nobody else may run the engine, because `Desk.run` stores the locks that come of it |
| Another protocol | A layer for `antigen.Protocol` |

Rules for steps:

- **A flow in which nothing succeeded lets nobody in**, and neither does one without a user.
- **A step takes the turn of the user with `guard.take` before it checks a secret.** `Desk` counts the failure and gives the turn back.
- **A change with an event waits in `deeds`**, such as a lock or a login that has to end. `Desk.run` stores both in one transaction.
- **Unknown names take the work of known ones**, down to the number of queries. `cost_tests.blood` in `heart` compares them.
- **Every change of a login in progress is stored once**, at the end of the request.

## Use

```blood
// One for the whole replica. All listeners share it, and so its limits hold for all of them. `options` is
// `antigen.HemostatOptions.fit(processors, workers)`, and `places` is a `std.sync.Semaphore` with
// `options.places()` permits, which `graft.Clamp` gets too.
provide { antigen.Hemostat.Live(options, places) } {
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
| Register a security key or a passkey | `passkey.begin_registration`, then `passkey.register` |
| Log in with one | `passkey.begin_login`, then `passkey.log_in` |
| The keys of a user, for a page | `passkey.keys` |
| Read, check and write a password policy | `policy.parse`, `Policy.check_lists`, `Policy.text` |
| The rules that the admin pages offer | `policy.kinds` |
| Store a list of forbidden passwords | `denylist.from_file`, then `denylist.save` |

## What callers must do

- **Always check.** Call `password.check` with what the search for the username found, also if that is nobody. It takes the
  same work for everybody. Pass `.None` for users who are locked after too many failures.
- **Let in only `Right`.** Give one answer for all others. For `Disabled`, Keycloak says that the account is disabled:
  `accountDisabledMessage` on the page, and "Account disabled" for the direct grant.
- **Count failures.** The functions below count nothing and lock nobody. The steps of a flow do that with `guard`. A code
  has only six digits.
- **Answer `Busy` with status 503.** It is no wrong password, so do not count it.
- **Log `ListMissing` and `Ready.warnings`.** Only an administrator can do something about them.
- **Stay outside of transactions.** `password.check`, `password.prepare`, `credential.prepare`, `otp.check`,
  `passkey.register` and `passkey.log_in` must not run inside one. The first three are slow. A code or a challenge that
  was used up works again if the transaction around the others fails. `credential.store` belongs in the transaction that
  creates the user.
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

## Security keys and passkeys

A realm has two policies: `Rules.security_keys` for keys that follow a password, and `Rules.passkeys` for keys that are
used alone. `epitope` checks the answers of browsers, and `skin` has the script.

```blood
let site = antigen.passkey.Site.of_url(realm_address)

// The page. Keep `page.note` in the login session on the server, and write `page.settings` into the form.
let page = antigen.passkey.begin_login(rules, .Passwordless, site, known_user_id)?

// The form comes back.
let entered = antigen.passkey.log_in(rules, .Passwordless, site, known_user_id, note, form) catch {
    antigen.passkey.Refusal { why } => return show_error(why.of_login()),
    e => fail e,
}
```

What callers must do for them:

- **Keep the note on the server** and throw it away when the form comes. It has the challenge. A new page needs a new one.
- **Pass the user who began to log in** as `user_id`, and `.None` if nobody did yet. `log_in` says whose key it was. Check
  after it whether the account is enabled and not locked, and count refusals as failed logins.
- **Give `Site.of_url` the address that the browser sees**, from the configured host name. Never take it from a header that
  a client can set.
- **Pass the certificates that the server trusts** to `register` as `roots`: those of the system, and those of the
  makers that the administrator added. They count only for a realm that asks for an attestation or lists accepted
  AAGUIDs. With none, a realm that asks for one accepts only keys that vouch for themselves.
- **Offer passkeys on the login page** if `Rules.passkeys.is_offered` and the feature `passkeys` is on.
- **Ask for the password again** before somebody registers or deletes a key, as Keycloak's `max_auth_age` does.
- **Write `Report.event` and `Report.detail`** in the event, with `web_authn_registration_error` or
  `web_authn_authentication_error` for the key of the message. What the browser said is part of it, so clients choose
  that text.

## Two replicas at once

- A TOTP code is stored when it is used, until its time is over. Only one login can store it. The time is that of the
  database, so replicas agree on it.
- An HOTP counter and a list of recovery codes change only if nobody changed them since they were read.
- `password.set` compares the stored passwords again when it has locked the user. If somebody changed them, it begins
  again.
- A login that hashes a password anew leaves it alone if it was changed meanwhile.
- A challenge is used up in one statement before anything is checked. A second answer to it is refused.
- The count of a key changes only if nobody changed it since it was read. Of two logins with one count, one fails.
- A table with the ids of all keys in a realm lets one registration win.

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

A login that waits for a directory or a Kerberos server holds a worker too. It takes its place from the same `places`
(`graft.Clamp`), so both kinds together never have more than three quarters.

With 16 workers, 2 hashes at once and 200 logins with `pbkdf2`, a request for something else waited 90 seconds when
every login could wait, and less than a millisecond when only 10 could.

A listener has 128 workers unless `HEMLOCK_HTTP_POOL_MAX_THREADS` says otherwise, so 96 logins fit in at a time, also
of one realm. Measured with the image, PostgreSQL and one processor for each replica, which is the limit in the Helm chart:

| Replicas | Workers | 100 people at once | Logins a second | Logins without a password a second | Peak memory |
| --- | --- | --- | --- | --- | --- |
| 1 | 32 | 30 get in, 70 get `Busy` | 40 | 140 | |
| 1 | 128 | all get in within 1.7 to 3.1 seconds | 32 to 59 | 118 | 70 MB |
| 2 | 128 | all get in within 1.3 seconds | 75 to 100 | 107 | 63 MB each |

In one of four runs with one replica, one of the 100 got `Busy`. Of 200 people at once, one replica lets some 105 in. The
Helm chart starts three.

One login alone takes 6 ms for the page and 39 ms for the password. With SQLite it is 1.5 ms and 25 ms.

The next turn goes to the realm with the fewest hashes that run. When all places to wait are taken, a realm with fewer of
them gets one from the realm that has the most, whose newest login gets `Busy`. Nothing here knows the address of a client:
limit logins from one address at the gateway, and lock users after too many failures.

## Hostile credentials

A stored hash says itself how much work it is. `clot` has limits for that, and `memory_kib` is one more. A hash above
them is never checked: a login with it is `Broken` after the usual work. The largest one that is checked takes all of
`memory_kib`, so other logins wait for it, and a few seconds of one processor.

A password of any length is hashed. Limit the size of requests, or use the rule `maxLength`.

## Files

| File | Contents |
| --- | --- |
| `antigen.blood` | The rules of a realm, and why something is refused |
| `pathway.blood` to `counter.blood` | [Logging in](#logging-in) |
| `hemostat.blood` | How many hashes run at once, and who is next |
| `policy.blood` | The password policy as text and as rules |
| `password.blood` | Checking and changing passwords |
| `credential.blood` | `CredentialRepresentation`: plain, hashed, and the forms from before Keycloak 7 |
| `otp.blood` | One-time codes |
| `recovery.blood` | Recovery codes |
| `passkey.blood` | Security keys and passkeys: pages, registration, login and stored keys |
| `key_policy.blood` | The two policies of a realm about them |
| `makers.blood`, `makers_table.blood` | Which AAGUID is which model. `mirror.makers` writes the table |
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
- **Security keys.** The id of a key is registered once in a realm. `log_in` compares whether a key can have a backup with
  what it said before. For that, `credentialData` has `backupEligible` and `backupState` in our database. Exports and the
  admin API leave them out, so Keycloak can read them. A key from Keycloak gets them at its first login here.
- **Attestations and algorithms** have the differences that [`epitope`](../epitope/README.md#differences-from-keycloak)
  lists.
- **Many logins at once** get `Busy` when too many wait already.
- **Patterns** have the limits of [`phenotype.pattern`](../phenotype/README.md#differences-from-keycloak).

## Tests

`testdata/` was recorded by `scripts/record-antigen.sh`, which also gives Keycloak credentials that Hemlock made and logs
in with them. The secrets in it belong to nothing.

`testdata/passkeys.json` was recorded by `scripts/record-passkey.sh`: keys that a browser registered in Keycloak, which log
in here. Keycloak also took the keys in `passkeys_made.json`, which the browser had registered with `mirror.passkey`.

`blood test packages/antigen` uses SQLite only. `scripts/test-marrow.sh` also uses PostgreSQL.
