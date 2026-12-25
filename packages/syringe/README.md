# syringe

Sends the mails of a realm: the settings of the mail server, the SMTP client, and the format of a mail. The texts and the
look come from `packages/skin`.

## Send a mail

```blood
let link = skin.MailLink { url, minutes: std.num.max(lifespan / 60, 1) }
syringe.send(stay.realm(), user, skin.Mail.ResetPassword { link }, syringe.Occasion { wishes }) catch { fault =>
    stay.record_error(report, plasma.error.EMAIL_SEND_FAILED)
    ..
}
```

`send` returns when the mail server has taken the mail, and fails with a `Fault` otherwise. It tries once and keeps nothing
for later, as in Keycloak. The caller decides what the failure means for the person who waits.

| Question | Answer |
| --- | --- |
| Can the same mail work later? | `fault.may_work_later()`: true for a server that is away, slow or busy |
| Could the mail have arrived all the same? | `fault.is_unsure()`: only the answer to the finished mail is missing |
| Why did it fail? | `send` has written a warning with `fault.reason()`, one English sentence without passwords, tokens and links. It is for whoever runs the server, so do not show it on a page or in the admin API |
| What if too many mails go out at once? | `Fault.Busy`, see [below](#when-a-mail-server-is-slow) |

## What callers must do

- **Provide** `cannula.Cannula`, `spleen.Vault` and `syringe.Syringe.Live(cannula.Cannula.roots(), syringe.at_once(workers))`,
  once for the whole server. `Live` keeps the tokens of mail servers in memory.
- **Call it outside of a transaction and on a worker.** It takes up to 20 seconds with everything in it. Set
  `Occasion.limit_ms` for less.
- **Do not let the wait tell whether a user exists.** A page that says "if there is such a user, a mail is on its way" must
  answer before the mail is sent, or take as long without one.
- **Limit how often** a person can cause a mail. `VerifyEmail`, `UpdateEmail` and `ResetCredentialEmail` have a cooldown.
- **Language.** Fill `Occasion.wishes` from the request. Leave it empty for mails that an administrator or a job causes. The
  `locale` of the user is added here, and a realm without internationalization gets English.
- **Links** must be absolute. The time is in whole minutes. For links from an administrator, Keycloak shows at least one.
- **Events.** `event_mail` gives the mail for an event, if it has one. Send it only to a user whose address is verified, and
  after the transaction.
- **A page that failed** shows `emailSendErrorMessage`, except where that would tell something about the user.
- **Saving a realm:** call `check(server)` and answer 400 with its `fault.reason()`, which is about the addresses that were
  sent. Store `stored_settings(posted, stored)`.
- **The test route** (HTTP-RLM-23 and 24): read the body with `posted_settings`, check `manage-realm`, call
  `try_settings`, and answer 204, or `mishap.status` with `mishap.message` as `errorMessage`.

A test uses `Syringe.Tray(tray)`, which keeps the mails in a list, or `Syringe.Off`, which sends nothing. There is no layer by default.

## When a mail server is slow

A mail holds its worker until the mail server has answered. So all listeners share one `Syringe.Live`, and it lets only so
many mails go out at the same moment. Whoever comes then gets `Fault.Busy` at once: answer with status 503. One realm cannot
take the last quarter of the places, so a realm with a slow server does not keep out the others.

`syringe.at_once(workers)` is an eighth of the workers, and at least 1. Passwords leave a quarter of the workers alone
(`antigen`), so with 8 workers or more some are always free for everything else. With 32 workers, 4 mails go out at once,
3 of them for one realm. That is 6 in a second if each takes half a second. Raise `HEMLOCK_HTTP_POOL_MAX_THREADS` for
more.

## Settings

The setting `smtpServer` of a realm has Keycloak's names. A switch is on with the text `true`, in any case.

| Setting | Meaning | Default |
| --- | --- | --- |
| `host`, `port` | The server | `localhost`, 25, or 465 with `ssl` |
| `from`, `fromDisplayName` | The sender. The address is required | |
| `replyTo`, `replyToDisplayName` | Where answers go | The sender |
| `envelopeFrom` | Where reports about failures go. `<>` asks for none | `from` |
| `ssl` | TLS from the start | off |
| `starttls` | TLS after the greeting. If that fails, no login and no mail leave | off |
| `auth`, `authType` | Login with `basic` or `token` | off, `basic` |
| `user`, `password` | For `basic`: `AUTH PLAIN` or `AUTH LOGIN`. A password can be `${vault.key}` | |
| `authTokenUrl`, `authTokenClientId`, `authTokenClientSecret`, `authTokenScope` | For `token`: a client credentials grant, then `AUTH XOAUTH2` | |
| `timeout`, `connectionTimeout`, `writeTimeout` | Milliseconds for one answer, for the connection and for sending | 10000 |
| `allowutf8` | Addresses with letters beyond ASCII, for servers with SMTPUTF8 | off |
| `debug` | Writes the conversation to the log, without passwords and mails | off |

## Safety

- The certificate and the host name are always checked. A server without TLS 1.3 cannot be used, and the reason says so.
- Whatever a server sends before TLS counts for nothing after it, and more than the reply to `STARTTLS` ends the
  connection.
- A name or a subject that is not plain is encoded, so it cannot add a header. Addresses are checked before.
- Every line of a mail ends the same way, so no server can see its end too early.
- What a server says is quoted on one line. Words that look like a link or a token are left out, and so is a text that
  repeats a secret.
- A reply has at most 64 KB.

### Which servers it reaches

The host, the port and the token URL are free text, and Hemlock connects wherever they lead: also to loopback, private and
link-local addresses. Mail servers usually stand on such addresses, and `localhost` is the default. So whoever has
`manage-realm` can make Hemlock open a connection inside its network. These rules limit what that gives away:

- The mail host gets nothing in clear text before it has greeted like a mail server. With `ssl`, TLS starts first.
- The token URL gets one form with the id and the secret of the client. Its answer is never shown.
- The test of the settings answers only that it failed. The reason is in the log, for whoever runs the server.

To allow fewer servers, use a network policy.

## Differences from Keycloak

- A mail also has a limit for everything together, 20 seconds.
- With `allowutf8`, a display name alone does not need SMTPUTF8, because it is encoded.
- `EHLO` has the domain of the sender instead of the name of the machine.
- `AUTH PLAIN` comes before `AUTH LOGIN`. `DIGEST-MD5` and `NTLM` are not there.
- A masked password that no longer fits its server is an error before anything is sent.
- `allow-legacy-idn-conversion` is the field `Occasion.converts_domains`. No setting of the server sets it yet. It uses the
  current rules for domains, so `straße.example` keeps its own domain.
- Mails say `Auto-Submitted: auto-generated`, so that out-of-office replies stay away.

## Tests

`blood test packages/syringe` uses a scripted server that refuses, stalls and cheats. `scripts/test-syringe.sh` sends to
Mailpit in a container, and reads the mails back. It also takes a login through its mails and opens their links.
