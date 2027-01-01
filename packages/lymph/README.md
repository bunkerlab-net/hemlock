# lymph

Who may do what. A client can protect resources with policies, and this package stores them, decides requests
for them, and says what a limited administrator may do and see. The behaviour is that of Keycloak 26.8.4. The
tests ask what `scripts/record-lymph.sh` asked a real one, and compare every answer.

The [admin API](../serum/README.md#authorization-services) uses this package for the resource servers of clients.

## Use

| Task | Call |
| --- | --- |
| Read who somebody is from a verified access token | `Identity.of_token` |
| Describe a request to the policies | `Request.attributes` |
| Read `permission` parameters | `wishes`, or `wishes_by_uri` for `permission_resource_format=uri` |
| Decide some requests, or everything that somebody gets | `decide`, `decide_all`, then `Grant.json` |
| Answer the evaluation page | `report.examine` for applications or `ward.evaluate` for admin permissions, then `Report.json` |
| Read and change a resource server, its resources, scopes and policies | `server` |
| Take `authorizationSettings` from an export, or write them | `server.restore`, `server.export` |
| Turn on the admin permissions of a realm | `schema.enable` |
| Ask what an administrator may do with an object | `ward.open`, then `Ward.users`, `Ward.group`, `Ward.client` and so on |
| List, search and count for an administrator | `Ward.find_users`, `Ward.count_users`, `Ward.list_groups` and so on |
| Check a change of roles, groups or members | `Ward.may_assign`, `Ward.may_add_member`, `Ward.may_move_group` and so on |

```blood
let who = lymph.Identity.of_token(realm_id, user_id, claims)?
let seen = lymph.Request { realm: name, address: peer, now }.attributes(who, pushed)
let grants = lymph.decide(realm_id, server, who, seen, lymph.wishes(["album#view"])?, [], .None)?
if grants.is_empty() { return refuse(lymph.refusal()) }
```

```blood
let ward = lymph.ward.open(realm, administrator)?
let users = ward.find_users(marrow.user.Filter { text: .Some(text) }, true, page)?
let access = ward.users(ids_of(users))?
```

## What callers must do

For every request:

- **Check the token first.** `Identity.of_token` and `ward.Administrator` take claims as they are.
- **Answer failures.** `Refused` has a status and a body in `Refused.json`. For `Undecided` answer with status 500
  and `SERVER_ERROR`, and log its reason. Nobody gets anything then.
- **An empty list of grants is a refusal.** Answer with `refusal()`.
- **Take pushed claims only from confidential clients.** Refuse a public client that sends some.
- **Decode JSON strictly.** An unknown field gets status 400. An unknown type of policy in a path gets
  status 404: ask `settings.is_known`.

For imports and clients:

- **Create the client without `authorizationSettings`**, because `marrow.client` refuses them. When
  `authorizationServicesEnabled` is on, turn on `serviceAccountsEnabled`, turn off `bearerOnly` and `publicClient`, make
  the role `uma_protection`, and give it to the service account.
- **Call `server.restore` last**, when users, roles, groups, clients and client scopes are there. Policies name them. Use
  one transaction for the whole import, so that a refused policy leaves nothing behind.
- **Call `schema.enable`** when `adminPermissionsEnabled` is on after a change or an import of a realm, and then
  `server.restore` for the client that it returns.

For administrators:

- **Open a new ward for each request.** It keeps what it has read.
- **Use the lists of the ward**, never those of `marrow`. They refuse somebody who may not ask, and have exactly what he may
  open.
- **Use the functions that begin with `may`** for a change of role mappings, composite roles, scope mappings and
  memberships, for a new user, and before a group, a role or a client is moved or deleted. They look at both sides, and at
  what a group or a role brings along. `Ward.may_give` only says which roles the pages offer.
- **`Ward.authorization`** guards the settings of a client. For the client that grants admin permissions,
  `view-realm` lets an administrator read settings. Only a realm administrator can change them.

For an organization, check `Ward.organization`. For access to its members, also check `Ward.users`.
Use `members_of_organization` with the group id to list only the members of a subgroup that the administrator can see.

## How a decision is made

A permission binds policies to a resource, to a type of resources, or to scopes. Its strategy says how many
of its policies must agree, and the strategy of the server says what happens when permissions disagree. Of the
permissions about the same thing, those that grant are heard first, so the order in the database makes no
difference.

Every policy is asked once for each request. Policies can use others to any depth, because this takes no stack. Saving
a circle is refused.

Everything comes from the database for every decision, so a change by another replica counts at once. Each server has a
version that every change raises. A decision reads it before and after the policies, and begins again
if it changed. Changes to one server wait for each other.

A policy that looks at a claim trusts whoever manages the client that the token comes from. For admin permissions, use
policies that name roles, groups or users.

## What it costs

`scripts/bench-lymph.sh` measures a server with 10,000 resources and 1,000 policies, and a realm with 100,000 users in 100 groups
and 600 admin permissions and policies. This is the shortest of three times on a busy machine with 12 cores:

| What | PostgreSQL 19 | SQLite |
| --- | --- | --- |
| Decide one resource | 6 ms | 7 ms |
| Decide 2,000 resources in one request | 70 ms | 56 ms |
| All permissions of a user | 62 ms | 64 ms |
| Find a resource by its path | 15 ms | 26 ms |
| Find 2,000 resources by their paths in one request | 23 ms | 43 ms |
| Import, export | 2.3 s, 120 ms | 660 ms, 180 ms |
| A page of 20 users without a limit | 1 ms | 17 ms |
| A page of 20 users, with the rights for each, for somebody who may see 10 groups and 5 users | 20 ms | 59 ms |
| The number of these 10,005 users | 28 ms | 46 ms |
| The same page for somebody who may see everybody but 10 groups | 24 ms | 58 ms |
| The same page for somebody with a permission for 20,000 single users | 340 ms | 500 ms |
| Save such a permission | 4.7 s | 3.3 s |

That is quick enough without a cache. Give permissions for groups where there are thousands of users.

## Files

| File | Contents |
| --- | --- |
| `lymph.blood` | Refusals, identities and requests |
| `request.blood` | From wishes to grants |
| `court.blood` | How policies and permissions add up |
| `policy.blood`, `time.blood` | What each type of policy looks at |
| `path.blood` | Which URI pattern fits a path |
| `report.blood` | The evaluation page |
| `settings.blood` | The settings of each type of policy: checked, stored and shown |
| `server.blood` | Reading, changing, importing and exporting a resource server |
| `schema.blood` | What the admin permissions of a realm are about |
| `ward.blood` | What an administrator may do with an object |
| `lists.blood` | What he sees in lists |
| `giving.blood` | Which roles and groups he may give away |
| `legacy.blood` | What the first version of the admin permissions stores, and what it means for a token exchange |
| `ward_old.blood` | What the first version gives an administrator |

## Differences from Keycloak

- **JavaScript policies** are refused by name, at an import too.
- **Settings that no decision could use** are refused with status 400: a time that is no number or date, a pattern that does
  not compile, and names of things that are not there.
- **A policy that cannot be read decides nothing**, whatever its logic, and the request fails. The same holds for a time
  policy that names no time.
- **A request** names at most 2,000 resources and scopes.
- **Texts** have at most 255 characters, as in Keycloak's database.
- **A circle of policies** is refused at any length.
- **A default group** takes the right to give away the roles that it brings along: `Ward.may_make_default`.
- **Patterns** have the limits of [`phenotype.pattern`](../phenotype/README.md#differences-from-keycloak).
- **When the last resource of a permission is deleted**, a permission for scopes goes too. One for the resource stays and says
  nothing.
- **User searches** match direct membership for grants on groups. Denials also cover child groups. When you
  open a user by ID, a grant on a parent group can give access even if the search omits the user.
- **Rights that come from permissions are not enough to get more rights.** Such an administrator cannot manage a
  user, set his password or act for him, if an admin role or a permission gives that user a right that he does not have.
  The same holds for a client with such a service account, and for roles and groups that he gives away. He cannot delete a
  group, a role or a client that an admin policy names. The checks apply even when the right to change
  an account comes from a realm role. A negative policy can give rights to people it doesn't name.
- **The first version of the admin permissions** (`admin-fine-grained-authz:v1`) has the same guards. The client with the admin
  roles keeps its permissions, and only an administrator with every right changes them there. A permission without a policy,
  or with one that cannot be read, gives nothing.

`scripts/bench-lymph.sh --decisions` reports the time and SQL statement count for 1,000 resources and 100 policies on each database.

## Tests

`testdata/` was recorded by `scripts/record-lymph.sh`. The secrets in it belong to nothing.

`blood test packages/lymph` uses SQLite only. `scripts/test-marrow.sh` also uses PostgreSQL. Set `HEMLOCK_KEYCLOAK_SRC` to a
Keycloak checkout to also import the settings from its test resources.
