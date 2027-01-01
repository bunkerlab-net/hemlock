# marrow

Storage for Hemlock. All state is in the database, so any replica can serve any request. The same code
and the same migrations run on SQLite and PostgreSQL 19.

The functions are grouped by entity, for example `marrow.client.find`. They declare
`needs { sql.Db }`, and take and return `plasma` types.

## Use

- Pass the realm's id. An id from another realm finds nothing, so a caller cannot reach across. A test
  tries every function with such an id: add new functions to `isolation_tests.blood`.
- Pass new ids (`plasma.new_id()`) and the time. The functions do not make their own.
- `create` fails with `UniqueViolation` for a taken name. A write to a missing row, or a link to one,
  fails with `NotFound`. Removing a link that is not there does nothing. `Usage` means that a field the
  entity cannot do without is unset.
- An update leaves unset fields alone, unless its comment says that it replaces the entity.
- `Page` has no default size. Keycloak's endpoints have defaults that differ, so the caller sets them.
- A nested list in `plasma.Realm`, such as `clients`, is not stored with the realm. An importer walks
  the lists and calls the function for each kind of entity.
- To add many rows, call the function that takes a list, such as `client.create_all` or
  `role.add_children`. It is one round trip, where a loop over `create` makes several for each row.
- `client.create` and `client.update` refuse a client that has `authorizationSettings`, and fail with
  `client.Unsupported`, which names the client and the field. Take them out, and give them to
  `lymph.server.restore` when everything that they name is there.
- Lists of users, groups, clients and organizations take a `Sight`, which says what an administrator may
  see. The functions of `lymph.ward` pass it. The admin API calls those and never these.
- `organization.of_user` lists the organizations of one account, including disabled ones.
  Pass `true` as its third argument to omit their attributes.
- Call `organization.accept` in the transaction that checks the account or creates it. The invitation is good for one address and one organization.
  Pass `.Managed` for an account created during registration. Existing accounts join as unmanaged members.

## Transactions

Each function is atomic by itself. To join several, open one transaction and provide it as the
database:

```blood
sql.tx_write(|mut tx: sql.Tx| -> () {
    provide { sql.InTx(tx.id()) } {
        marrow.user.create(realm_id, id, user, now)?
        marrow.user.add_role(realm_id, id, role_id)?
    }
})?
```

- Use `sql.tx_write` for anything that writes. With `sql.tx`, two SQLite writers can fail each other.
- Do no other I/O inside a transaction. It holds locks and a connection.
- A function that changes a realm's configuration calls `marrow.realm.touch` first. That raises the
  realm's version, and makes concurrent changes to one realm wait for each other. A new writer must do
  the same.
- Cache configuration together with `marrow.realm.version`, and load it again when the version differs.
  Read the version before the configuration. The other way round, a change in between would leave the
  old configuration under the new version for good.
- `realm.mark` turns a realm's name into its id and version, which is all that a request needs for a
  realm that is in memory. `hilum` does this for every endpoint.
- Changes to users, sessions and events do not raise the version. Do not cache those.
- `event.record_all` belongs in the transaction of the change that the events are about. Use the `transact`
  of [`hilum`](../hilum/README.md#events), which does that.
- `is_in_transaction` tells whether the caller runs inside `sql.InTx`. What a transaction reads may be
  rolled back, so never cache it.
- Never read a value and then write a decision that depends on it, unless a lock or a condition
  protects it. The tools for that are:

| Need | Tool |
| --- | --- |
| Use a value once | `once.consume`, `once.put` |
| Change state that a request read earlier | `session.save`, `session.save_client`, `login.save`, `credential.replace_data` |
| Count failed logins | `failure.lock` and `failure.store` in one transaction |
| Change a user by what the user is now | `user.lock` |
| Give a user a username or an email address | `user.claim`, which also finds who has it. `user.namesakes` only looks |
| Do a job on one replica | `lease.acquire`, then `lease.guard` in each transaction of the job |
| Run a workflow step | `workflow.run` guards the lease and commits the resource changes, mail instructions and next step in the same transaction. Realm exports contain the definitions, not the pending steps. |
| Send a mail later | `mailbox.put` in the transaction of what it is about. `mailbox.take` gives it to one replica at a time |
| Store or read all users of a realm | `census.settle` and `census.page`, as many at a time as you like. `stand_still` keeps an export at one moment |

`once.consume` belongs in a transaction of its own. Inside a larger one, a rollback would make the
value usable again.

## Migrations

`marrow.migrate_postgres(url)` applies them on PostgreSQL, and `marrow.migrate()` on the database that
is provided. Call it at startup, before the server is ready. One replica migrates and the others wait,
however long that takes. Therefore a migration must not run under `Tourniquet`, which limits how long
a database may take to answer.

To add one:

1. Append a `sql.Migration` with the next version to `migrations()` in `src/schema.blood`. Never change
   one that was released, because `sql.migrate` compares checksums and refuses to start.
2. Keep the old replicas working. During a rolling update they still run on the new schema, so add
   first, and remove in a later release. They skip a new field in a `settings` column, but cannot read
   a new value of an enum: release the version that reads it before the one that writes it.
3. Run `scripts/test-marrow.sh`.

## Schema

- One text for both databases. Use `TEXT`, `BIGINT`, `BOOLEAN` and `BYTEA`, and no SQL that only one of
  them has.
- An id is a UUID as text. A time is a `BIGINT` with milliseconds since 1970.
- A value gets a column if something looks it up, joins on it, sorts by it, requires it to be unique or
  updates it alone. Everything else goes in the `settings` column, as the JSON of a `plasma` type.
- The database enforces relations and uniqueness. Every foreign key names what happens on delete, and
  has an index that starts with its columns. A test checks the index.
- `user_session`, `login_failure` and events have no foreign key to `user_account`, because users of an
  external store have no row there. `user.delete` removes their sessions and failures.
- Usernames and email addresses are stored in lower case. Client ids and the names of realms, roles and
  groups keep their case and are compared exactly. A `*_lower` column serves searches that ignore case.
- `user_account.unique_email` is `NULL` where the realm allows duplicate addresses. The unique index
  skips those rows.

Blood's SQLite does not support `WITH RECURSIVE`, indexes on expressions, an alias in `DELETE`, or a
subquery in `VALUES`.

### A few rows of a large realm

Find them by an index, on both databases. `src/lookup_tests.blood` counts what the lookups read. `src/crowd_tests.blood` asks
everything that the other tests ask of SQLite again in a large realm, and fails if a statement reads more than a few pages. Add
each new check to its list `CHECKS`. A statement that has to read much goes into `READERS`, with the reason.

| You have | Use |
|---|---|
| One key | `u.realm_id = $realm_id AND u.username = $name` |
| A list of keys | `FROM ${marrow.given(ids)} CROSS JOIN user_role l WHERE l.user_id = w.value` |
| A list of keys of a realm or another owner | `FROM ${marrow.given_in(realm_id, names)} CROSS JOIN user_account u WHERE u.realm_id = w.owner AND u.username = w.value` |
| A query that finds the keys | `marrow.given_from(realm_id, sql"SELECT role_id AS value ...")`, with the same conditions |
| A list of rows to change | One statement for each condition of `marrow.each_among(column, ids)` |
| A query that finds the rows to change | One statement for each condition of `marrow.each_found(column, sql"SELECT id ...")` |
| One row that belongs to one of the realm | `x.client_id = $id AND ${marrow.in_realm(sql.frag("client"), id, realm_id)}` |
| The realm as a condition on rows that are found already | `c.id = a.client_id AND ${marrow.also(sql.frag("c.realm_id"), realm_id)}` |

With 100,000 users in a realm, two names take 0.05 ms this way, and 50 to 200 ms in others:

- In a join, SQLite looks up an index only by columns that equal other columns. A realm that is a parameter ends the lookup
  before it gets to the name. `IN (...)` and `IN (SELECT ...)` read the whole table, also if the subquery finds one row.
- If a statement has a key that finds one row and also the realm or an `ORDER BY`, SQLite can choose the index for the realm or
  for the order, and read all of it. `marrow.also` keeps a column away from every index, so that the key is left.
- A join uses no index at all if its condition can fail, as `LIKE`, `instr` and JSON functions can. Put the join into a
  subquery and such a condition outside of it, or return the value as a column.
- `EXISTS (...)` and `(SELECT count(*) ...)` for each row use an index only with one table, with nothing nested, and if the
  statement finds one row or has a `LIMIT`. Ask for all rows at once in a statement of the same batch instead.
- PostgreSQL keeps a plan after five calls, and that plan expects a realm of average size. A realm that is a parameter then
  makes it read the whole realm, even to find users by id. `w.owner` hides the realm from it. Put a fixed name that few rows have,
  such as that of an attribute, into the text and not into a parameter.

## Sharing resources

Account pages call `marrow.sharing.list(realm, server, filter, page)` and `count(realm, server, filter)`.
Use the internal client ID as `server`. For a list across clients, pass an empty server ID and set
`filter.owner` or `filter.requester` to the signed-in user's ID. Set `filter.granted` to `false` for
requests and `true` for grants. A ticket identifies the resource, owner, requester, scope and server.

Use `offer(realm, server, resource, owner, requester, scope, granted)` once per scope. Pass `.None`
for a resource without scopes. A duplicate returns `false` and leaves the existing decision alone.
Only the owner can call `change(realm, server, id, owner, granted)` to approve or withdraw a grant.
The owner or requester can call `remove(realm, server, id, actor)`. Pass the signed-in user's ID as
`owner` or `actor`. These writes require an owner-managed resource.

## Secrets

This package stores the bytes it gets. It does not encrypt, and it cannot tell what is secret.

- Realm keys are components of type `org.keycloak.keys.KeyProvider`. Their key material goes in
  `component.put_secret`, and `component.realm_keys` loads all of a realm's keys. `stem` writes it
  there without encryption, as Keycloak does, so who can read the database can sign tokens.
- A credential is stored as `secret_data` and `credential_data`. A plain `value` is refused.
- Single-use values are stored under a digest, so a copy of the database holds no usable codes.

## Tests

`blood test packages/marrow` uses SQLite only, and hides the notice that says so. `scripts/test-marrow.sh`
runs every test on SQLite and on PostgreSQL 19 in a container, and fails if PostgreSQL was not used.
To use a server of your own, set `HEMLOCK_TEST_PG_URL`. Each test leaves a schema behind there.

Set `HEMLOCK_KEYCLOAK_SRC` to a Keycloak checkout to also store the realms from its test resources.
