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
| `step_key`, `duty_key` | Security keys and passkeys: the steps, the passkeys next to a password, and the registration |
| `step_ticket`, `porter` | Kerberos tickets, and who has one. `Porter.user_of` finds nobody until there are users from Kerberos and LDAP |
| `guard` | The lock after failed logins |
| `identity` | The cookies |
| `library` | Flows, rules and gates of each realm, kept while the version of the realm is current |
| `desk`, `desk_page` | Runs the engine for a request, stores the login, and draws the screen with `skin` |
| `direct` | The same for a program that sends a name and a password, without cookies and pages |
| `counter`, `counter_*` | The endpoints below `/realms/{realm}/login-actions` |
| `duty`, `duty_*` | [Required actions](#required-actions) |
| `desk_duty`, `desk_task` | Runs an action for a request, and draws its page |
| `desk_reset`, `step_reset` | A forgotten password |
| `desk_register`, `step_register`, `captcha` | Registration |
| `sheet` | The fields of a user profile on a page |
| `link`, `counter_link` | [Links in mails](#links-in-mails) |
| `letter`, `courier`, `order` | [Mails](#mails) |

The endpoint of a protocol begins a login like this. `vein.doorstep` is the example:

```blood
antigen.desk.open(stay, "LOGIN", { d, mut t =>
    let tab = d.new_tab(mut t, client)?
    tab.state = state           // what the client wants
    d.set_restart(mut t, client, tab)?
    d.attend(mut t, client, tab, .None)?
})
```

In a realm with enabled organizations, `organization` asks for the address first. The account and its organization decide what comes next:

| Who | Next page |
| --- | --- |
| Somebody whose account is disabled, also through their organization | An error page |
| A managed member without a password or passkey | The provider that the account came from |
| A member with a password or passkey | The password page |
| Anybody else, in a domain with `autoRedirect` | The provider of the domain |
| Anybody else | The password page |

The password page shows the providers of the organization that are not hidden. A login that began with an invitation can go on at any provider, and keeps the invitation.
After authentication, `select-organization` asks which membership to use for a client that requests `organization`.
An `ORGIVT` link lets an existing user confirm membership or a new user register, even if the realm has registration switched off. The realm's email verification policy still applies.
With `requiresUserMembership` set to `true`, a user must be a member of the selected organization to finish the login.

What the next units add, and where:

| Unit | Place |
| --- | --- |
| Users from Kerberos and LDAP | `Porter.user_of`: the user of a provider for a principal whose ticket was right |
| Identity providers | The screen `Broker` sends the browser to `/realms/{realm}/broker/{alias}/login`. `graft` comes back with an `antigen.guest.Guest`, and calls `Desk.admit` or `Desk.greet` |
| Another protocol | A layer for `antigen.Protocol` |

Rules for steps:

- **A flow in which nothing succeeded lets nobody in**, and neither does one without a user.
- **A step that proves who the user is calls `Passage.prove`**, after it has checked the secret. A step that finds a user by
  name, or lets everybody pass, never does. Without that call the engine lets nobody through. Say in `Kind.can_prove` whether
  the step could, so that a flow which never can is refused before it asks for a name.
- **A step takes the turn of the user with `guard.take` before it checks a secret.** `Desk` counts the failure and gives the turn back.
- **A change with an event waits in `deeds`**, such as a lock or a login that has to end. `Desk.run` stores both in one transaction.
- **Unknown names take the work of known ones**, down to the number of queries. `cost_tests.blood` in `heart` compares them.
- **Every change of a login in progress is stored once**, at the end of the request.

## Required actions

`duty.next` says which action comes next: what the user has, what the realm asks for, and last what the client wants with
`kc_action`. To add one:

1. Give it a `Kind` in `duty.blood`, with Keycloak's id in `Kind.of`, and say in `Kind.may_be_wanted` whether a client can ask for it.
2. Write a file `duty_name.blood` with a function that shows it and one that takes its form. `duty_code.blood` is an example.
   Each answers with a `Verdict`: done, a page, or that the user does not want to.
3. Add its page to `screen.blood` and draw it in `desk_task.blood`.

Rules for actions:

- **Call `duty.claim` first in the transaction of a change.** It locks the user, uses up the link that began the login,
  and fails if the link or the login has ended. `duty.hold` does the same and leaves the link: use it for a change that
  can happen twice without harm.
- **Write the events in the same transaction**, with `duty.happening` and `desk.write`.
- **Take secrets from the login**, never from the form.
- **After `logout-sessions`** call `duty.log_out_others`.

An administrator who turns off the feature `recovery-codes` or `update-email` takes the action and the step away: see
`library.blood`.

## Links in mails

A link is a token that the realm signs: for one purpose, one user and one address, until a time, and often for one login. Its names
are those of Keycloak's action tokens.

- **In the browser that asked**, the link goes on with that login. In another one it begins a login that ends without a
  session, so nobody is logged in by a link.
- **Where somebody else is logged in**, it does nothing.
- **It works once.** The first change that it allows uses it up, in the same transaction (`duty.claim`). Until then it
  can be opened again, because the first one may have been a program. After that it belongs to that login: other
  browsers hear that it has ended, and the same one goes on where it was. To confirm the address of the user alone
  does not use it up.
- **It ends** when the user is disabled or has another address, and one for a new password also when the user has another
  password. That also holds for a form that is open already.
- **A program that looks at links** changes nothing. In a browser without a part in the login, a link that would change
  something shows a page with a button first.

## Mails

| Mail | When it goes out |
| --- | --- |
| For an address (`duty_email.blood`) | In the request, outside of a transaction. If that fails, the page says so |
| For a forgotten password | Later. The request stores what somebody typed, and does the same for every name |
| Of the event listener `email` | Later. The mail is stored in the transaction of the event |
| For a workflow | Later. The step queues a notice or invitation. The courier signs the invitation link when it sends the mail. |
| For an administrator (`order.blood`) | In the request, with Keycloak's status and text if it fails |

`courier.deliver` sends one mail that waits, and `heart` calls it in the background. A row in the database never holds a
link. If the mail server is away or busy, the mail waits, at first two seconds and in the end two minutes, eight tries in all.
When the server may have taken a mail, it is not sent again. Only if a replica dies between the two, another one sends it once
more. After eight tries a mail is gone, whatever went wrong. The realm with the fewest mails on their way comes first, so one
with thousands of them does not hold up the others.

The admin API sends mails like this:

```blood
antigen.order.send_actions(stay, user, ["UPDATE_PASSWORD"], antigen.order.Order { client_id, redirect_uri, lifespan })?
antigen.order.send_verification(stay, user, antigen.order.Order {})?
```

Both check what the caller sent, and fail with an `aorta.Fault` whose `error` is Keycloak's message.

## Registration

The step `registration-page-form` shows one page, and its flow has the parts: the user, the password, the terms and a captcha.
Google is asked before anything is stored, and without an answer nobody gets through. The user and the event are stored in one
transaction (`guard.Deed.Register`), so of two people who want one name, one gets it and the other one sees the form again.
A form without the part that makes the user lets nobody in, and the page says so.
`prompt=create` begins here too.

## Use

```blood
// One for the whole replica. All listeners share it, and so its limits hold for all of them. `options` is
// `antigen.HemostatOptions.fit(processors, workers)`, and `places` is a `std.sync.Semaphore` with
// `options.places()` permits, which `trocar.Clamp` gets too.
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
| Register a security key or a passkey | `passkey.begin_registration`, then `passkey.register`, or `passkey.check` and `Found.store` in a transaction |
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
  `passkey.register`, `passkey.check` and `passkey.log_in` must not run inside one. The first three are slow. A code or a challenge that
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
  after it whether the account is enabled. A temporary lock and refusals do not matter, because nobody guesses a key.
- **Give `Site.of_url` the address that the browser sees**, from the configured host name. Never take it from a header that
  a client can set.
- **Pass the certificates of the makers** that the administrator trusts to `register` as `roots`: `Cannula.authorities`. They
  count only for a realm that asks for an attestation or lists accepted AAGUIDs. With none, a realm that asks for one
  accepts only keys that vouch for themselves.
- **Offer passkeys on the login page** if `Rules.passkeys.is_offered` and the feature `passkeys` is on.
- **Ask for the password again** before somebody registers or deletes a key, as Keycloak's `max_auth_age` does.
- **Write `Report.event` and `Report.detail`** in the event, with `web_authn_registration_error` or
  `web_authn_authentication_error` for the key of the message. What the browser said is part of it, so clients choose
  that text.

## Two replicas at once

- A TOTP code is stored when it is used, until its time is over. Only one login can store it. The time is that of the
  database, so replicas agree on it.
- Accepting an organization invitation and adding the member happen in one transaction. Only one browser can use the link, including when registration creates the account.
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
(`trocar.Clamp`), so both kinds together never have more than three quarters. One server gets half of the places, and
all servers three quarters of them, so a password of our own finds one next to servers that hang.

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
| `pathway.blood` to `counter_*.blood`, `duty_*.blood`, `desk_*.blood` | [Logging in](#logging-in) |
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
- **Actions, links and registration** have the differences that [decisions.md](../../docs/parity/decisions.md#logging-in) lists.
- **Patterns** have the limits of [`phenotype.pattern`](../phenotype/README.md#differences-from-keycloak).

## Tests

`testdata/` was recorded by `scripts/record-antigen.sh`, which also gives Keycloak credentials that Hemlock made and logs
in with them. The secrets in it belong to nothing.

`testdata/passkeys.json` was recorded by `scripts/record-passkey.sh`: keys that a browser registered in Keycloak, which log
in here. Keycloak also took the keys in `passkeys_made.json`, which the browser had registered with `mirror.passkey`.

`blood test packages/antigen` uses SQLite only. `scripts/test-marrow.sh` also uses PostgreSQL.
