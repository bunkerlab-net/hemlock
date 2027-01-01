# Architecture

Hemlock is a reimplementation of Keycloak 26.8.4 in Blood. Existing Keycloak clients, realm exports and admin API callers must work unchanged, so every path, parameter, JSON field, claim, error code and cookie on the wire keeps its Keycloak name. The blood names below are for our own code.

This page describes the target design. It does not report what works today.

## Rules

1. **All code is Blood.** Configuration formats such as YAML, HCL, Pkl, SQL and Dockerfiles, and small shell scripts, are the exceptions. So are the JavaScript loader of Blood's `ui.web` and Scalar, both shipped unchanged, and one small JavaScript file of our own, for what a browser offers no other way to do. [decisions.md](parity/decisions.md) says exactly when.
2. **Only official packages.** Dependencies come from `std` and Blood's own packages.
3. **All state is in the database.** A replica keeps nothing that another replica needs: no files, no volumes, no sticky sessions. This covers user sessions, authentication sessions, authorization codes, action tokens, replay caches, login failures, signing keys and job leases.
4. **Memory holds only disposable copies.** A cache entry must be safe to lose at any moment, and its version in the database decides whether it is current.
5. **A trap kills the server.** A handler must never index, add or convert request data with an operation that can trap. Use `get_view`, `checked_add` and the other forms that return an error.
6. **Handlers run on workers.** The reactor thread only answers liveness and routes requests. Database work, hashing and signing run under `http.BodyPlan.Worker`. Logins that hash a password or wait for a directory [share one limit](../packages/antigen/README.md#when-many-log-in-at-once), so that some workers always stay free for everything else.
7. **SQL runs on both databases.** Every query works on SQLite and PostgreSQL and is tested on both.
8. **Secrets never reach logs, errors or metrics labels.**

## Databases and availability

PostgreSQL 19 is the production database, and high availability requires it. SQLite is one local file, so it supports exactly one replica and is for development and single-node use. The server keeps its connections to the file open, one for each worker and at most 16, and opens them when a request first needs the database. The connection that was used last is used next, because it still knows the statements. Requests that write wait for each other before they take a connection, so the others stay free for readers.

**A choice at start is a value in a layer, never another layer in a `provide`.** Blood compiles everything below a `provide` once for each combination of layers, so two layers for the database, the log, the tracer or the vault each compile nearly the whole program twice. That is why all code reaches either database through the one layer `Cava` in `packages/heart/src/cava.blood`, which asks at run time which one it has, and also gives statements their spans and their lines in the log. `scripts/build-binary.sh` fails when the number of compiled functions jumps.

A realm can have 100,000 users, so a statement that looks for a few of them must read only a few rows. Neither database does that by itself for a list of keys. [The page of `marrow`](../packages/marrow/README.md#a-few-rows-of-a-large-realm) has the form for each case.

Replicas may start, stop and fail in any order:

- One replica at a time applies migrations, under a PostgreSQL advisory lock. The others wait and stay unready.
- Scheduled jobs take a lease row with an expiry. If the holder dies, another replica takes over when the lease expires.
- One-time values, such as authorization codes, are consumed by a single conditional `UPDATE` or `DELETE`. The affected row count decides which replica won.

## Ports

| Port | Purpose | Reachable from |
|---|---|---|
| 8080 | Public HTTP: realms, admin API, login pages | Istio gateway |
| 8443 | Public HTTPS, only when a certificate is set | Clients, without a gateway |
| 9000 | Management: `/health/started`, `/health/ready`, `/health/live`, `/metrics`, and `/openapi` if it is on | kubelet and Prometheus only |

The public port answers 404 for every management path.

Probes never query the database themselves. A background task checks it and records the result, and the probes read that record, so a stalled database cannot block liveness and make Kubernetes restart healthy replicas.

## Clients that take their time

A client can send a request slowly, or not read its answer, and the server has to keep the bytes until it does. Blood limits each connection: 10 MB for a request, 60 seconds until it has arrived, and 2 minutes to read an answer. All public ports together have two limits of their own, in `packages/heart/src/congestion.blood`:

- **64 MB** for requests that are not complete and answers that wait. Above it, the connection goes that kept the most for the longest time without moving on. If all of them have just begun, the one that came last goes. A client that moves on, however slowly, is the last to be chosen. An answer of more than 16 MB counts for 16 MB, because only an administrator can get one, so a large export can always leave.
- **8,192 connections**. A new one takes the place of the one that did nothing for the longest time.

A file that is the same for everybody belongs in a `File` of `packages/heart/src/drip.blood`. The server has it in memory once. If it is longer than 128 KB, it leaves in pieces of 16 KB, and a client that does not read holds up to 80 KB of it. Such an answer has no `Content-Length`, and the connection closes after it, because Blood sends answers in pieces only that way. It may take as long as it needs, if the client reads something every 2 minutes. A packaged file without gzip is unpacked once, when somebody first asks for it so.

`hemlock_client_bytes` in the metrics is what the server keeps for its clients now, and `hemlock_connections_closed_total` counts the connections that had to go.

## Endpoints

A package declares its endpoints as a table and answers them with one function. It depends on `aorta` and never on `heart`:

```blood
pub const REALM: u32 = 1

pub fn routes() -> Vec<aorta.Route> { [aorta.Route { id: REALM, method: .Get, pattern: "/realms/{realm}", operation: .Some(..) }] }

pub fn answer(visit: aorta.Visit) -> aorta.Reply needs { sql.Db, hilum.Memory, std.Log } fails { aorta.Fault } {
    match visit.route {
        REALM => hilum.within(visit, { stay => try show(stay) })?,
        _ => fail aorta.Fault.not_found(),
    }
}
```

`packages/heart/src/vessels.blood` lists each package once. `heart` then does the rest: it checks the path, limits the body, runs `answer` on a worker with a database, counts the request under its pattern, turns a `Fault` into Keycloak's error JSON or, for a browser, into a page, and adds the browser headers. A `Visit` has the path and query parameters, the JSON or form body, the client address, the base URLs, the cookies and a request id that is unique across replicas.

An endpoint in a realm starts with `hilum.within`. It finds the realm with one short query, takes its settings and keys from memory if their version is still current, and offers URLs, cookies, pages and events. [Its page](../packages/hilum/README.md) has the calls.

Anyone can send `X-Forwarded-*` headers, so only `aorta.Caller` may read them. Use `visit.caller.address` for the client and `visit.frontend(...)` for URLs.

### The OpenAPI document

Each route describes itself in its `operation` field: an id, a tag, a summary, the parameters, the body, the answers and what a caller must show. JSON types describe themselves with `@derive(std.Json, aorta.Described)`, which reads the same names as the JSON code and takes the descriptions from the doc comments. A route refers to a type by name, `aorta.Content { schema: .Named("Realm") }`, and the package adds its types in `pub fn describe(mut atlas: aorta.Atlas)`.

`aorta.openapi` makes an OpenAPI 3.1 document from both ports, and `heart.openapi()` returns the one for all endpoints of this version. Tests in `packages/heart/src/atlas_tests.blood` fail if a listener has a route that is in no table, or if a description is missing or refers to an unknown type. See [API description](#api-description) for how people get it.

## Logging in

1. A client sends a browser to the authorization endpoint, `vein.doorstep`. It checks the request, and puts what the client wants into a login in progress (`authentication_session`), one for each tab.
2. `antigen.desk` runs the flow of the realm or the client. The engine in `antigen.cascade` knows no HTTP: it answers with a screen, or says that the user got through.
3. The page posts its form to `login-actions/authenticate`, `antigen.counter`. The address holds a code that works once. Whoever stores the login first has the form, whichever replica it is, and a second copy of it goes to the current step.
4. Required actions and consent come next. Then one transaction ends the login in progress, makes the user session, puts the client into it, stores the code for the client and writes the events.

Mails that no request may wait for are rows in the table `waiting_mail`: those for a forgotten password, and those of the event listener `email`. Two background tasks in each replica send them (`heart/src/dispatch.blood`, `antigen.courier`). A replica that stops loses none, because another one takes the row a minute later.

`antigen` does not know the protocol of the client. It asks the service `antigen.Protocol`, which `vein.Reception` answers for OpenID Connect. A second protocol gets a layer that asks the right one by `tab.state.protocol`.

A browser finds its login by a signed cookie, and its session by a signed token in another one. Both name rows in the database, so any replica can answer the next request. A user session never has the id of the login that led to it.

## Users from directories

A realm can take users from LDAP directories. Each is a component of the kind `UserStorageProvider`, a *store*, and each user of one has a row in `user_account` like everybody else. So sessions, tokens, groups, roles, policies and searches read one table, and only a few places know that stores exist.

**One way to find a user.** `phenotype.kin` finds users by name, address or id, and nothing outside of `phenotype` and `marrow` may look for a username or an address in the table itself. It reads the database first. If the plan of the realm has no store, that is the end, and nothing costs more than before. Otherwise it asks the service `phenotype.Kin`, which `graft` answers:

1. Somebody whom the database has and who came from no store is taken as they are. No directory hears of them.
2. Somebody from a store is read again there, by the id that the directory gave the entry. An entry with another id never takes the place of the user, whatever name it has. Whoever is gone there is removed here, or cannot log in while `removeInvalidUsersEnabled` is off. A store that is switched off lets nobody in.
3. A name that nobody has goes to the stores of this realm, in the order of their priority, and the first one that knows it gets a new row.

| Setting | What the row is |
|---|---|
| `importEnabled` on | The user, with an id of our own and `federationLink`. Mappers decide what follows the directory at each login, and what only a sync changes |
| `importEnabled` off | A copy, with Keycloak's id `f:STORE:NAME`. All of it follows the directory. A sweep removes it a day after it was last read, unless the user has a session, a device, a consent or something else here |

A row remembers when it was read (`seen_at`). `cachePolicy` says how old it may be when a token is renewed or a login goes on, an hour by default. Roles and groups that a mapper brings are ordinary rows that also name the mapper, so the next reading can replace them and leave those of an administrator alone. A change of a store or a mapper makes all its rows count as old. The members of a group or a role are asked for in the directory when an administrator looks at them, in the order of our lists and as many as the page needs. So a page is complete before any sync has run. If the directory is away or takes longer than 5 seconds, the page shows the rows that are here, and the log says so.

A password is only checked at the entry that has the id of the user at that moment. When the name and the password come on two pages, the second one reads the entry again, because it can have another name by then.

**What a login costs.** With an imported user, in one directory that has no group mapper: one search and one bind. The search uses a connection that is kept. The bind has a connection of its own, because a connection with a user's rights must serve nothing else. Each mapper for groups or roles adds one search, and none if it reads `memberOf` for a user without groups. In the database it is one round trip more than for a local user if nothing has changed, and one transaction if something has. An unknown name costs one search for each store.

**Kerberos.** A browser's ticket names a *principal*, such as `john@EXAMPLE.ORG`. `valve` checks the ticket once with the key table of the first store that takes it, and then each store is asked whose principal it is, if it allows that realm. An LDAP store asks its directory every time, by `krbPrincipalAttribute` or by the name, so the row here never decides who comes in. A store of the kind `kerberos` has no directory. The first ticket or password of a principal makes a row with the attribute `KERBEROS_PRINCIPAL`, and that row is all there is. A typed password goes to the Kerberos server if the store says so, with the same places and limits as a search in a directory.

**IPA-Tuura.** With the feature `ipa-tuura-federation`, a store of the kind `ipatuura` asks a bridge over SCIM and HTTPS. `graft.pons` does that with `cannula` and never follows a redirect. The bridge knows people by their username alone, so there is no id that could tell a new person with an old name apart. Names, address and whether the account is active come from the bridge at the first login, names and address at each later one, and groups only at the first. New passwords are stored here and then count alone. The bridge reads tickets itself, so `valve` has no part in it. Each login, search or change logs in at the bridge anew, and its cookies end with it. That is two requests more, but nothing is left that another store or realm could use. There is no sync. Whoever is gone from the bridge stays here and cannot log in until they are back.

**Changes** go to the directory first and to the database after it, never inside of a transaction. `phenotype.echo` has the only way to do it, in three steps:

1. The transaction runs as a rehearsal and is rolled back. Every check of rights, names and the user profile has its say here, before a directory hears of anything.
2. The user before and after it are compared, with their roles and groups. The difference goes to the directory, or is refused if the store or a mapper may not write.
3. The transaction runs for real.

Just before the first write the row gets a random mark, and step 3 removes the mark only if it is still the same. A row with a mark is read again as a whole by whoever finds the user next. So a replica that dies halfway, a directory that stops answering and two changes at once all end with what the directory has. The caller hears of every failure. An entry for a new user whom the database then refuses is deleted again, and the log names it if that fails too.

| `editMode` | A field that a mapper knows | The password |
|---|---|---|
| `READ_ONLY` | Cannot change | Cannot change |
| `WRITABLE` | Changes in the directory | Is only in the directory, which has its own policy unless `validatePasswordPolicy` is on |
| `UNSYNCED` | Changes here, until a sync | Is stored here from the first change on, and counts alone from then on |

New users go into the first store that has `syncRegistrations` and `WRITABLE`. A role or a group goes to the directory if its mapper is in the mode `LDAP_ONLY`.

**Several replicas.** Two of them can meet a new user at the same moment. Both insert a row, the unique username lets one of them win, and the other one reads that row. Connections, and what a replica knows about a directory that is down, are in memory and can be lost at any time.

**A directory that is slow or down.** A login that waits for one holds a worker, so it takes a place of `trocar.Clamp` first, like those that wait for identity providers. One directory gets half of the places, all other servers together three quarters, and a quarter of the workers never waits for any. A login waits 5 seconds at most for one answer. Changes have the same limits, and so has each search for an administrator. A sync that an administrator waits for takes a place as long as it runs. A directory that did not answer is left alone for 5 seconds, so the next logins hear at once that it is away.

| Who logs in while a directory is away | What happens |
|---|---|
| A local user | Nothing changes, because the database knows them before anybody asks a directory |
| A user of this directory, and a name that nobody else has | Status 503, the same for both. It counts as no failure, so it locks nobody |
| A user of another directory with a lower priority | The same, because the name could belong to the first one |
| Somebody who has a session | Goes on with the row as it is |

**Syncs** go through all users of a directory in pages, and write each page in one transaction. Groups and roles take one search for each mapper, whatever the number of users. A sync holds the lease `sync:STORE` and renews it with each page, so one runs at a time. If its replica dies, the next one can begin two minutes later. After a full sync, the directory is asked once more about everybody whom it did not name, and who is really gone is removed. If a directory shows nobody whom the settings can read, that is taken for a wrong setting, and nobody is removed. Somebody whose entry is there and cannot be read stays too.

**Who may change a store.** A store says who somebody is, like an identity provider does, so `serum` guards both in the same way. If an administrator comes from a store, only an administrator with every right in the realm changes whom it lets in. And a mapper that could give admin roles takes the same right, whether anybody has got one through it or not.

**Secrets.** The bind password is a setting of the component, or `${vault.key}`. No answer of the admin API and no log line has it. A request that keeps it cannot change the address or the account that it was stored for, and neither can a test of a connection.

## Admin API

Every endpoint below `/admin` is a line in a table of `serum`: its path, the right that opens it, whether it changes something, and its description. One function takes all requests through the same steps: the token, the realm, the right, the work. So an endpoint without a right does not compile, and a test finds one that opens too early. [The page of `serum`](../packages/serum/README.md) tells how to add one.

- `lymph.ward` decides what an administrator may do, also with fine-grained permissions. `serum` never looks at roles itself, except where Keycloak asks for a certain one.
- A change and its admin events are one transaction. What takes long runs before it: password hashes and new keys. Clients hear of ended sessions through `vein.farewell`, after the transaction.
- Two administrators can change the same object at once, on any two replicas. The row of the realm is locked while a change reads and writes, so none of the changes is lost.
- A realm comes in as a file through the API, `hemlock import` or `--import-realm`, always by the same way in `serum`. `stem` plants it, and `marrow.census` stores its users 1,000 at a time, in one transaction for the whole realm. An export reads one moment of the database, however long it takes.
- Whoever locks several rows of a login takes the browser first (`root_authentication_session`), then its sessions by id and online before offline, and the client last. Two requests that keep this order never wait for each other. A new login passes the row of its client before it takes a browser, so that a deletion of the client can stop it there.
- Whoever changes a user takes the row of the user first, then what belongs to him: roles, groups and places in workflows. Several users go by id.

## Features

`packages/aorta/src/genome.blood` has one row for each feature of Keycloak, with its level and dependencies. When a unit finishes a feature, it sets `present: true` in that row. From then on Keycloak's default applies, and administrators can switch it. Until then the server refuses to start if someone turns the feature on.

- An endpoint that belongs to a feature names it: `aorta.Route { ..., gene: .Some(.Docker) }`. It answers 404 while the feature is off, unless Keycloak's endpoint itself says that the feature is off.
- Other code asks `aorta.Genome.is_on(.Docker)`.

## Settings

`heart.settings()` lists every setting with its help text and default, from `config.blood`, `config_telemetry.blood` and `config_outbound.blood` in `packages/heart/src`. `hemlock start --help` prints it, and a `HEMLOCK_*` variable that is not in it stops the server. A new setting needs one line there, one field in `Config`, and a test for a bad value. A name that ends with `<...>` stands for a family, such as one header each.

## Shutdown

`SIGTERM` or `SIGINT` starts these steps:

1. Readiness fails, so Kubernetes stops sending traffic. Liveness still succeeds.
2. After a short delay for endpoint updates, the public listener closes and open requests finish, up to the drain limit.
3. The workers stop, and this replica releases its job leases. Clients that still have to hear of a logout get 5 seconds. Then the last spans go to the collector, and the database pool closes. A collector that does not answer holds this up for about 7 seconds: 5 for a call that is under way, and 2 for the rest.
4. The management port closes last, and the process exits with status 0.

No wait on a database socket lasts longer than `HEMLOCK_DB_READ_TIMEOUT_MS`, 10 seconds by default, so a frozen database cannot hold a worker or block these steps. If they still take 15 seconds longer than the shutdown delay and drain limit together, the process ends with status 70.

`hemlock start` is a small parent process that runs the server as its child. If the server stops by a fault after it opened its ports, the parent starts it again: at once if it ran for 10 seconds or longer, and otherwise after a pause that grows from 100 ms to 2 seconds. Every other end passes through with its exit code, also a fault at the start, a kill, and running out of memory. Signals go to the child. The parent reads no settings and opens nothing. `heart.pacemaker` has the details, and `scripts/test-pacemaker.sh` checks them with real processes.

## Logs, metrics and traces

Logs go to stderr. `HEMLOCK_LOG_FORMAT` chooses the format: `ecs` writes one Elastic Common Schema JSON object per line and is the default, and `pretty` writes plain text for people. The category of a line is the package that answers the request, such as `vein`, and administrators can set a level for each.

`/metrics` serves OpenMetrics 1.0.0 by default and Prometheus 0.0.4 when `Accept` includes `text/plain`. Route labels are route patterns, never raw paths, so callers cannot create new series.

With `HEMLOCK_TRACING_ENABLED=true`, each request that a package answers gets a span, and so does each of its database calls and each call to another server. `HEMLOCK_TRACING_ENDPOINT` names the collector, by default `http://localhost:4317`, and stops the start if traces are off. `pulse` keeps the spans, and `cannula` sends them to an OpenTelemetry collector from a task of its own. A request never waits for the collector. At most 2048 spans wait, and `/metrics` counts the ones that were lost.

Each request has a chart, `pulse.Chart`. `hilum` notes the realm on it, and an event notes its client, user and session. Code that finds out more writes it there too, and the server adds it to the log lines and the span as far as the settings allow:

```blood
pulse.Chart.note(.RealmName, .Some(realm.name))
pulse.charted("hash password") { hash(password) }
```

The second line gives a piece of work its own span. **Never put a secret, a code, a token, a path or a query string into a span or a log line.** The span of a request has its route pattern, the span of a database call has the statement with its placeholders, and the span of an outbound call has the host. User ids, addresses and organizations stay out of spans.

`scripts/test-traces.sh` sends traces to a real collector over both protocols. Blood's allocator does not reuse a small block that another thread freed until everything around it is free too. So a worker that hands many small values to a background task must write them into one buffer, as `pulse` does with spans.

## Calls to other servers

All HTTP calls go through `cannula.Cannula`, so that the administrator's proxies, certificates and limits apply to each of them:

```blood
let answer = cannula.Cannula.send(cannula.Request.get(url)) catch { fault => ... }
```

- **Say who chose the address.** Without a mark, a call cannot reach private, loopback or link-local addresses, by name or by redirect, unless the administrator allows them. The server connects to the very addresses that it checked. That is right for every URL that comes from a user, a client or another server, for example a sector identifier or the JWKS URL of a client that registered itself. Only a URL that an administrator set, who may name internal servers, gets `from_administrator()`.
- **Behind a proxy**, a call without the mark goes through a `CONNECT` tunnel to the address that was checked, also for `http`. The proxy looks up names only for the calls of an administrator.
- **Redirects** are off by default. If they are on, only a `GET` or `HEAD` without a body goes to another address, no secret goes to another server, and another host counts as the choice of a stranger.
- **Repetition.** The settings can repeat a call whose connection broke. That never happens to a `POST` or `PATCH`, because the server may have done its work already.
- **Compression.** The client asks for answers without it. A caller that sends `Accept-Encoding` unpacks the answer itself, and must limit the size.
- **Limits.** Lookup, connection, silence, the whole call and the size of the answer each have a limit in the settings. `within` and `at_most` lower the last two for one call. A call holds a worker for that time.
- **Errors** never hold a path, a query, a header or a body, so they can go to the log.
- **Other protocols** take the certificates from `Cannula.roots()` and addresses from `Cannula.find()`. The database is open before anybody can ask `Cannula` in a command, so it gets them from `Database.trusting`.

A realm setting can hold `${vault.key}` in place of a secret. Use `spleen.Vault.reveal(realm.name, value)` where the secret is needed, and never store, show or log the result. Each use reads the file again, so a changed Secret counts at once.

## Audit trail

An event that a realm keeps is stored before the answer goes out. A change and the events about it share one transaction, so neither exists without the other, whenever a replica dies. The event of a failure stays when the transaction of the request is rolled back. If an event cannot be stored, the request fails, as in Keycloak, and the metric `hemlock_events_lost_total` counts it. [The page of `hilum`](../packages/hilum/README.md#events) has the calls.

Log lines and metrics follow after the event is stored, and a replica that dies at that moment loses them.

Once every 15 minutes, one replica removes expired sessions, codes and events under a lease.

## Command line

There is one binary and one image, `hemlock`. It is the server and the admin tools. `hemlock --help` lists the commands, and each command has its own `--help`. A command is listed only when it works.

| Command | Does | Works on |
|---|---|---|
| `start` | Runs the server. This is the default command of the image | Database |
| `operator` | Reconciles `Keycloak` and `KeycloakRealmImport` in its namespace | Kubernetes API |
| `import`, `export` | Reads and writes realm files, with the options of `kc.sh` | Database |
| `migrate` | Copies realms from the PostgreSQL database of a Keycloak 26.8.4, as often as needed. Servers refuse requests in a realm while it is being replaced | Both databases |
| `apply` | Configuration as code: brings a server to the state of the given files, with the options of keycloak-config-cli | Admin API |
| `bootstrap-admin` | Creates a temporary administrator | Database |
| `build-password-denylist` | Stores a list of passwords that nobody may use | Database |
| `admin` | The commands of `kcadm.sh` | Admin API |
| `registration` | The commands of `kcreg.sh` | Client registration |
| `show-config` | Prints the settings that count, without secrets | Nothing |
| `update-compatibility` | Tells whether replicas can be replaced one after the other | Nothing |
| `completion` | Prints a script for bash, zsh or fish | Nothing |
| `openapi` | Prints the API description | Nothing |

[The page of `scalpel`](../packages/scalpel/README.md) tells about most of them. The server reads its settings from the environment only, and `hemlock start --help` lists them. `hemlock apply` takes its options from the places that keycloak-config-cli reads, which [its page](../packages/suture/README.md) lists.

## API description

The server generates its OpenAPI document from the same route lists that it serves, so the two cannot differ. There is one list for the public port and one for the management port, whose paths carry their own server URL. The document is the same for every server of a version: it also has the endpoints whose feature is off, and host, port and path prefix are variables.

- `hemlock openapi --format yaml|json` prints it, for `openapi.yml` or `openapi.json`.
- `/openapi` on the management port serves it, as in Keycloak, with the feature `openapi` and `HEMLOCK_OPENAPI_ENABLED=true`: YAML, or JSON with `?format=json`. `scripts/build-binary.sh` compares it with the output of the command.
- `/openapi/ui` renders it with [Scalar](https://scalar.com), when `HEMLOCK_OPENAPI_UI_ENABLED` is on. Both are off by default.

Scalar is one JavaScript file, 1.4 MB compressed, with the MIT licence. The image build downloads a fixed version and checks its SHA-256, and our server delivers it. The page must never contact another server: Scalar can send requests through its own proxy, which would show it admin tokens. So the page sets no proxy and no web fonts, and its Content-Security-Policy allows connections only to Hemlock.

## Frontend

Every page is written anew in Blood with one blood-themed design of our own: the sign-in pages, the account console and the admin console. Copy no templates, components, stylesheets, scripts, images or layouts from Keycloak. Read its frontend only to learn what a page must be able to do.

Keep the names that other software depends on: URLs, form fields, element ids and message keys. The message texts and their translations are also Keycloak's, and `packages/skin/NOTICE` credits them.

## Consoles

The admin and account consoles are Blood compiled to WebAssembly, built on `ui` and loaded by the unchanged JavaScript of `ui.web`. They use the same REST APIs as every other client, and the server gives them no special rights.

- **Server calls.** The module may not import anything, so a view cannot reach the network itself. It queues requests, and our small JavaScript file wraps `WebAssembly.instantiate`, sends them with `fetch`, and hands each reply back as an ordinary `Msg`. While a request is open, the view schedules a timer, because the loader sleeps between frames.
- **Secrets.** `ui` has no password field. The view must mask passwords and client secrets itself, and they must never reach the accessibility tree as readable text.
- **Build.** Blood 0.0.30 emits LLVM 23 bitcode. `scripts/console.sh` uses the Clang and `wasm-ld` in WASI SDK 35, pinned in `console/sdk/mise.lock`. It runs in a separate Blood workspace. Only the console build needs the SDK.

Run `scripts/console.sh` after changing the console or its tools. The generated table in `packages/hemlock/src/consoles` contains each file compressed with gzip. The server decodes the table once at startup. The hash in resource addresses lets browsers keep these files across sessions. Run `scripts/console.sh --check` to rebuild and compare every byte, or `scripts/console.sh --test` for the model tests.

## Packages

Each package is laid out like a Rust crate: `packages/<name>/package.blood`, `src/`, and `*_tests.blood` beside the code it tests.

| Package | Owns | Named for |
|---|---|---|
| `hemlock` | The one binary: command line, help and embedded consoles | The poison itself |
| `heart` | Server behind `hemlock start`: settings, listeners, the list of routes from all packages, shutdown | It pumps every request |
| `aorta` | What all endpoints share: routes, requests and replies, base URLs, proxy and origin rules, browser headers, cookies, features | Every request leaves the heart through it |
| `pulse` | ECS logs, metrics, traces, what a log line says about its request, health state | The signs of life |
| `clot` | RSA, elliptic curves, ML-DSA, JOSE, certificate chains, password hashing, OTP, the encryption of Kerberos | It seals |
| `marrow` | Schema, migrations, repositories, leases | It makes the cells |
| `plasma` | Realm, client, user, role, group and session types | It carries everything else |
| `stem` | What a new realm contains, realm keys, the first start | Every other cell grows from stem cells |
| `phenotype` | User profile, validators, creating, changing and finding users | It is what a person shows |
| `hilum` | Where a request enters a realm: realms in memory, URLs, pages and their files, the audit trail | Where vessels enter an organ |
| `vein` | OpenID Connect and OAuth 2.0, and what a realm publishes | It carries tokens back |
| `artery` | SAML 2.0 | It carries assertions out |
| `capillary` | Docker registry, SCIM, OID4VC and other small protocols | The finest vessels |
| `antigen` | Passwords, one-time codes, recovery codes, security keys and passkeys with their policies, authentication flows, authenticators, required actions | It proves self from other |
| `epitope` | The checks of W3C WebAuthn Level 3 for security keys and passkeys, without state | It is the part of an antigen that is recognized |
| `lymph` | Authorization services, UMA, admin permissions | It decides what is allowed |
| `graft` | Identity brokering, LDAP federation, users of other systems | It joins foreign tissue |
| `valve` | Kerberos: tickets of browsers, key tables, passwords that a KDC checks | It lets through in one direction only |
| `serum` | Admin REST API, realm import and export | It is what you test and inject |
| `skin` | Login, account and admin pages, and the text and look of mails | It is what people see |
| `syringe` | Sending mails: SMTP client, mail format, settings of the mail server and their test | It gives one dose to one person |
| `scalpel` | Admin commands: import, export, first administrator, and `kcadm` and `kcreg` equivalents | It operates |
| `donor` | Reads the PostgreSQL database of a Keycloak 26.8.4, for `hemlock migrate` | It gives what the new body needs |
| `suture` | Configuration as code behind `hemlock apply`, compatible with keycloak-config-cli 6.6.0 | It closes the gap between a file and a realm |
| `surgeon` | Kubernetes operator | It holds the scalpel |
| `cannula` | Calls to other servers: HTTP client, proxies, trusted certificates, and the sender of traces | It is a thin tube into another body |
| `trocar` | LDAP client and the rules by which Keycloak reads and writes a directory, below `valve` and `graft` | It opens the way into another body |
| `lumen` | One plain or TLS connection with a limit on every wait, below `cannula` and `trocar` | It is the inside of a vessel |
| `spleen` | The vault: secrets that realm settings name as `${vault.key}` | It keeps a reserve until the body needs it |
| `treadmill` | HTTP load tester behind `scripts/bench.sh`, and the measurement of large authorization services behind `scripts/bench-lymph.sh` | It puts the heart under stress |
| `assay` | Comparison with a real Keycloak, behind `scripts/conformance.sh`, and damaged requests to every endpoint, behind `scripts/challenge.sh` | It tests a sample against a known one |
| `mirror` | Developer tools for `skin` and `antigen`: a preview of every page and mail, pages for trying security keys, and the generators of the tables | It shows the skin |
| `vial` | Prepared databases, requests and other servers in memory for tests, used in `test_deps` and by `assay` only | It holds a sample ready to use |

## Cryptography

Blood's `std.crypto` and `tls` are pre-alpha and unaudited, and their authors say not to use them in production. `clot` adds our own RSA signing and key generation, P-521, Ed448 and ML-DSA, because Blood has none. All of it needs an independent audit before Hemlock protects anything real.
