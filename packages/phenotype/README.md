# phenotype

The user profile of a realm: which attributes users have, who sees and changes them, which values are
valid, and how users are created, changed and found. The behaviour is that of Keycloak 26.8.4. The tests
take the steps that `scripts/record-profile.sh` took with a real one, and compare every answer.

## Use

```blood
// Keep one plan for each realm. It is only a copy: every function below that reads or writes the
// database notices an old one and reads the realm again, so replicas do not have to tell each other
// about changes. `show`, `metadata` and `unmanaged_attributes` take the plan as it is: call
// `plan.is_current` before them.
let plan = phenotype.plan.load(realm_id)?

let request = phenotype.Request { context: .UserApi }
let edit = phenotype.person.Edit.of_admin(plasma.decode(body)?)
let done = phenotype.person.create(plan, request, plasma.new_id()?, edit, now) catch {
    phenotype.Refused.Invalid { violations } => return respond(phenotype.admin_error(.Invalid { violations })),
    phenotype.Refused.Duplicate => return respond(phenotype.admin_error(.Duplicate)),
    _ => ?,
}
```

| Task | Call |
| --- | --- |
| Create or change a user | `person.create`, `person.update` |
| Read a request | `Edit.of_admin`, `Edit.of_account`, `Edit.of_form` |
| Show a user | `person.find`, or `person.show` for a loaded one |
| Attributes that the document does not name | `person.unmanaged_attributes` |
| Check the data from an identity provider without storing it | `person.review`, and `person.apply` for the result |
| Whether a login must ask the user to correct something | `person.needs_correction` |
| Details for an event | `person.event_details(done.changes)` |
| What a form needs to know | `person.metadata` for a new user, `Profile.metadata` for others |
| Find and count users | `search.list`, `search.count` |
| Read, check and store the document | `document.parse`, `document.save`, `plan.document` |
| Answer a refused request | `admin_error`, `account_error`, `search.Malformed.response` |

`Request.context` says for what a user is edited: a page of the login, the account console, the admin API
or SCIM. During a login, also set `scopes`, `in_login`, and `locale` if the realm has other languages.

A write takes one transaction. Someone who creates a user with credentials, identities or groups calls
the functions of `marrow` in the same transaction. Roles, groups and required actions that every new user
gets are already there. These belong to the caller:

- permissions, password policies, admin events, and the names of groups in a request;
- `enabled: true` for a registration, and the attribute that says when someone accepted the terms;
- taking the required action away when its page is done. Only `UPDATE_EMAIL` goes by itself;
- `access`, `federatedIdentities` and `disableableCredentialTypes` in a response, and the lock after too
  many failed logins.

## Two replicas at once

A username of one user may not be the email address of another, and no index can prevent that. So
`marrow.user.claim` locks the names in a request until the transaction ends. `person.update` also locks
the user, and decides by what it reads after that.

## Hostile requests

- A pattern runs on an engine without backtracking where possible. The others have a limit on their work.
  A text that is too hard for a pattern does not match it.
- All patterns together may do a fixed amount of work in one request, about half a second. `cost.blood` estimates
  what each value takes before it is compared, so the answer does not depend on how busy a replica is. When nothing
  is left, or after one text that was too hard, the other values do not match either.
- The patterns of one document have at most 100,000 bytes together.
- A validator reports at most 100 errors about one attribute.

## Files

| File | Contents |
| --- | --- |
| `plan.blood` | What the rules of a realm and its document mean in each context |
| `profile.blood` | The plan applied to one user in one request |
| `person.blood`, `search.blood` | Users in the database |
| `document.blood` | The document that administrators edit |
| `validator.blood` | Values and settings of the validators |
| `pattern.blood`, `charset.blood` | Java's regular expressions and sets of characters |
| `cost.blood` | How much work a pattern is for a text |
| `number.blood`, `date.blood`, `email.blood`, `idna.blood`, `uri.blood` | Values as Java reads them |
| `household.blood` | What an organization says about an email address |

## Differences from Keycloak

- **Patterns.** Saving a document fails with a clear message for `\p{In...}`, `\X`, `\G`, `\b{g}`, `\N{...}`, `(?c)`,
  a back-reference that ignores case, a look-behind without a limit or of more than 256 characters, more than 10,000
  bytes, more than 100 levels, and a pattern that gets too large. Java refuses some look-behinds with a group that
  repeats, and some spellings of scripts such as `\p{Is_Latin}`, which work here. These can differ: `\b` and `\B` next
  to a combining mark, a group that repeats and once takes nothing, a back-reference to a group in an alternative that
  failed, and a look-behind over characters beyond the first plane.
- **Documents.** `up-readonly-attribute-unchanged` is refused. A default value next to `multivalued` works,
  where Keycloak answers with status 500. A document that is not the right JSON gets status 400 as in Keycloak,
  with another text.
- **Long names.** A first name, last name, email address or attribute name of more than 255 characters gets
  status 400. Keycloak answers with 500 when it creates such a user. A value with a zero character gets 400 too.
- **Order of errors.** Keycloak lists errors in the order of Java's maps, and Hemlock does the same. Two
  attribute names can share a place in such a map. Hemlock then takes them by name, and Keycloak in the order of the
  request. More than eight names in one place can also differ.
- **Searches.** The first 32 words and the first 32 attributes of a query count. With `exact=false`, Keycloak still
  compares values of more than 255 characters whole.
- **Values.** `double` refuses hexadecimal numbers. In a domain name, characters that IDNA replaces count as they
  are, which matters near 63 characters. `local-date` uses the English form for a language that Keycloak has no
  texts for. The last sigma of a word can differ next to digits and quotes.
- **Users from other stores.** The attributes that LDAP adds to a profile come with that unit.
- **SCIM.** The context follows the source, but no answers were recorded. Each realm has SCIM off until an administrator turns it on.
