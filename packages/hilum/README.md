# hilum

Where a request enters a realm. Every endpoint below `/realms/{realm}` starts here: it gets the realm with its
settings, URLs, keys and cookies, draws its pages, and records what happened.

## An endpoint

```blood
pub fn answer(visit: aorta.Visit) -> aorta.Reply needs { sql.Db, hilum.Memory, hilum.Trail, pulse.Chart, std.Log } fails { aorta.Fault } {
    match visit.route {
        TOKEN => hilum.within(visit, { stay => try issue(stay) })?,
        _ => fail aorta.Fault.not_found(),
    }
}

priv fn issue(stay: hilum.Stay) -> aorta.Reply needs { sql.Db, hilum.Memory, hilum.Trail, std.Log } fails { aorta.Fault } {
    if move stay.refuse_http(cors) is .Some(no) { return move no }
    if move stay.refuse_disabled(cors) is .Some(no) { return move no }
    let user = find_user(stay.estate.id) catch { problem => fail hilum.trouble(stay.visit, problem) }
    ..
}
```

| Need | Call |
| --- | --- |
| Settings of the realm | `stay.realm()`, `stay.attribute(name)`, `stay.estate.id` |
| Issuer and URLs | `stay.issuer()`, `stay.frontend()`, `stay.backchannel()`, `stay.administration()` |
| The addresses for `vein` | `vein.realm.address_of(stay)` |
| Keys that check tokens | `stay.ring()`, then release it |
| A key that signs | `Memory.niche()`, then `ring_for`. Close the niche |
| Cookies | `stay.crumbs()`, then `reply.with_crumbs(crumbs)` |
| Security headers of the realm | `stay.guarded(reply)`. Pages and refusals have them already |

`within` fails with 404 if there is no such realm. A disabled realm is no failure, because Keycloak still tells its
name and keys: call `refuse_disabled` in endpoints for applications, and show the page `realmNotEnabledMessage` to
people.

`within` also notes the realm on the chart of the request, so log lines and traces name it. An event notes its client,
user and session. An endpoint that knows them earlier can note them itself with `pulse.Chart.note`.

## Realms in memory

`Memory.Live` holds up to 4096 realms with their keys, each about 20 KB. Beyond that, a realm that nobody used lately
goes. Every request asks the database for the id and version of the realm by its name, which is one short query, and
loads the realm again if the version differs. So a change on one replica counts on all others from their next request
on, and nothing has to tell them. Inside a transaction nothing new is kept, because the transaction may be rolled back.

An `Estate` is shared between requests. Do not keep parts of it after the request.

## Failures

- `fail aorta.Fault { .. }` becomes JSON, or a page if the client is a browser, with the headers of the realm. Outside of
  `within`, `heart` calls `explain` for that. If the database is away, the page has no look of a realm.
- `hilum.trouble(visit, problem)` turns a failure of the database into 503, into 500, or into 409 if something with that
  name exists already. The caller learns the reason from the log.
- `stay.refusal(fault, cors)` is a reply, and always JSON. Use it where Keycloak throws `CorsErrorResponseException`.

## Pages

```blood
stay.page(200, skin.TongueWishes { client: ui_locales }, { frame =>
    skin.login_page(skin.Frame { action, attempt, ..frame }, view)
})
```

`page` chooses the language, reads and sets the cookie `KEYCLOAK_LOCALE`, and fills in the brand, the addresses of the
files and the headers. `failure_page(status, key)` is the error page with a message of its own.

A realm has these attributes for the look. There are no other themes: see
[decisions.md](../../docs/parity/decisions.md).

| Attribute | Meaning |
| --- | --- |
| `darkMode` | `false` turns the dark pages off, as in Keycloak |
| `hemlock.accent` | The main colour, such as `#1460aa` |
| `hemlock.logo` | The address of a picture in place of the realm's name |

## Events

An event that a realm keeps is in the database before the answer goes out. The log line and the metric follow once it is
stored. If the database does not take it, the request fails with 500 or 503, as in Keycloak. The log then names the
event, and `hemlock_events_lost_total` counts it.

A request that changes something makes the change and records the events about it in one transaction:

```blood
priv fn create_user(stay: hilum.Stay, user: plasma.User, report: hilum.AdminReport) needs { .. } fails { aorta.Fault, sql.Error } {
    stay.transact({ mut diary =>
        provide { sql.InTx(diary.tx()) } { marrow.user.create(stay.estate.id, user.id ?? "", user, now)? }
        diary.record_admin(stay, report)
    })?
}
```

- If the block fails, its changes are gone and so are its events, except those of `diary.record_error`.
- Only a diary takes admin events. It refuses one of a change if nobody asked for `diary.tx()`.
- Make every change inside `provide { sql.InTx(diary.tx()) }`. Blood finds the database where a block is written, so
  `transact` cannot do that for you.
- Call `transact` in a function of its own and not inside another block. That function cannot call itself.

A request without a transaction, such as a failed login, records directly:

```blood
let report = stay.event(.Login)
report.client(client_id)
report.detail(plasma.detail.USERNAME, username)
stay.record_error(report, plasma.error.USER_NOT_FOUND)?   // LOGIN_ERROR
```

Inside a transaction, `stay.record` and `stay.record_error` always fail: use the diary.

- The names are in `plasma.EventType`, `plasma.error` and `plasma.detail`.
- Never put a password, a token, a code or a client secret into a detail.
- Keycloak sends the deprecated types `UpdatePassword`, `UpdateTotp` and `RemoveTotp` next to `UpdateCredential` and
  `RemoveCredential`. Record both.
- `stay.admin_event` starts an admin event. `representation` takes the secrets out of what it gets. A new type needs an
  `impl plasma.Redact`.
- A realm with the listener `email` tells the user about a failed login or a changed credential. The mail is stored with the event, and `antigen.courier` sends it.
- Work without a request takes its realm from `hilum.in_realm(name, { estate => .. })`, and records with `estate.event` and `estate.record`.
- The event of a deleted realm belongs to the realm of the administrator, so record it with the stay of that realm.
