# serum

The admin REST API below `/admin`. You test it and inject it, and it changes everything in the body.

```blood
connect(mut all, "serum", serum.routes())   // the routes, for the server
serum.answer(visit)?                        // answers one of them, or one of `serum.strays()`
serum.describe(mut atlas)                   // the JSON types, for the OpenAPI document
```

It needs what [`Tools`](src/serum.blood) lists. The server provides that in `packages/heart/src/start.blood`.

## Doors

Every endpoint is a `Door` in a table:

```blood
Door { act: .DeleteGroup, method: .Delete, path: "/realms/{realm}/groups/{group-id}", need: .ManageGroup, deed: .Change, summary: "Deletes a group with everything below it" },
```

| Field | Meaning |
|---|---|
| `act` | The function behind the door. Its name is also the operation id in the OpenAPI document. |
| `method`, `path` | The path below `/admin`. |
| `need` | The right that opens the door. |
| `deed` | `Look` changes nothing, `Change` changes something and records it, `Silent` changes something that Keycloak does not record either. |
| `summary` | One sentence for the OpenAPI document. |
| `query`, `takes`, `gives` | The query parameters, the body and the answer, for the same document. |

The first five have no default, so a door without a right or without a deed does not compile.

## A request

`gate.blood` takes every request through the same steps, in Keycloak's order:

1. The token has to count in the realm that made it, with the audience and the scope of the admin API. Otherwise the answer is 401.
2. The origin of a browser has to be one of the token.
3. The realm in the path has to exist, and the administrator has to come from that realm or from `master`.
4. The right of the door has to be there. For a door about one user, group, client, scope or role, the gate finds it by the path, always inside the realm, and hands it to the function. Whoever may not look for such objects gets 403, whether it exists or not. A group that a body or a second parameter names follows the same rule with `closed_group`.
5. A door that changes something first runs `prepare`, for what takes long, such as a password hash or a new key. Then `change` runs in one transaction, together with the admin events. If somebody else deleted the object since the gate found it, the answer is 404.
6. `follow_up` tells clients what they have to hear, such as the end of a session. A call to a client can take 20 seconds, so it never runs inside the transaction.

A door with `need: .Later` decides itself, because its right depends on the body. It has to call `turn.allow(...)`. If it does not, nothing is committed and the answer is 500. The same happens to a `Change` that records no event, unless it says with `turn.leave()` that nothing changed.

## Clients and client scopes

Client and scope updates accept individual fields, including individual entries in `attributes`. A mapper update replaces `config`. Read the mapper again before saving to keep settings that another administrator changed.

Use `GET /admin/realms/{realm}/clients/{id}/installation/providers/{provider}` to download a service provider configuration. SAML clients can request `saml-sp-descriptor` for metadata, `keycloak-saml` for adapter XML, or `keycloak-saml-subsystem` and `keycloak-saml-subsystem-cli` for WildFly. Only administrators who can manage the client get its private keys.

## Files

`import_realms`, `export_realms` and `import_at_start` in `bank.blood` serve the commands. `POST /admin/realms` takes the same way in:

1. `rejuvenate.blood` gives the file of an older Keycloak the form of today.
2. `read_in` checks everything, adds what every realm has, and makes the keys and password hashes.
3. `take_in`, `settlers.blood` and `finish_in` store the realm in one transaction, with 1,000 users at a time. The master realm comes last, because changes to it wait from then on.

`implant.blood` adds the parts of a file to a realm that exists (`partialImport`). Each step can add a note about what was left out or is not used yet. The notes end up in the log.

## Adding a door

1. Add a line to the table of its file, and a name to `Act` in `act.blood`.
2. Write its function, and add it to `look` or `change` in `act.blood`. A test finds a door without one.
3. Record what it changes: `t.record(t.report(.Update, .Group))`. `report_new` is for a new object, and `representation` adds the body without its secrets.
4. Add a new JSON type to `sketch_types`. It derives `plasma.Transfuse`, and the OpenAPI document has the field names and the comments from there.

The tests in `gate_tests.blood` walk through all doors. They check that none opens without a token, without a right, or for an administrator of another realm, and that no path finds an object of another realm. An id that a body or a query takes needs a line in `check_foreign_bodies`.

| In a function | |
|---|---|
| `t.slot("group-id")` | A path parameter |
| `t.text`, `t.flag`, `t.number`, `t.page` | Query parameters |
| `t.body<T>("GroupRepresentation")` | The JSON body, with Keycloak's message for a field that it does not know |
| `t.ward` | What the administrator may do, from [`lymph`](../lymph/README.md) |
| `t.user`, `t.group`, `t.client`, `t.scope`, `t.role` | What the gate found |
| `show(value)`, `done()`, `t.made(id)` | 200 with JSON, 204, and 201 with `Location` |
| `fail wrong(text)` | 400 with `errorMessage` |
| `fail thrown(status, text)` | A status with `error` |

`src/providers.blood` describes the steps of flows and the required actions. `scripts/record-providers.sh` writes it.

Use `/admin/realms/{realm}/client-policies/profiles` to manage profiles and `/admin/realms/{realm}/client-policies/policies` to select the clients they apply to. Pass `include-global-profiles=true` to read the built-in profiles too. Their definitions are shared by all realms. The `secret-rotation` executor sets the life of a secret and how long the previous one works after renewal.

## Admin console

Open `/admin/` to sign in to the `master` realm. To sign in to another realm, open `/admin/REALM/console/` with its name in place of `REALM`.

Choose your name to manage your account or sign out. If you sign in to `master`, choose the realm name to search for a realm or return to a recent one. You stay in the same area if your roles in the new realm allow it. Otherwise, the console opens its home page.

You can bookmark a page or share its address. Each administrator sees only the areas that their roles allow.

### Find and create users

Choose **Users**. Enter part of a username, name or email address in **Search user**. Choose **Next** or **Previous** to see another page. **Refresh** keeps your search.

Choose **Create user**, fill in the required fields and choose **Save**. The realm's user profile determines which fields you can fill in.

To delete one user, choose **Delete** on that row. To delete several users, select their rows and choose **Delete** above the table. **Select all** selects the current page. Your selections stay in place when you search or change pages. Check the names before you confirm.

### Manage a user

Choose a username to open **Details**. You can enable or disable the account, mark the email address as verified and choose actions for the next sign-in. Choose **Save**. If the realm allows attributes outside the profile, **Attributes** lists them separately.

On **Credentials**, choose **Set password** to enter a new password twice. Leave **Temporary** selected to require a change at the next sign-in. To send a link instead, choose **Send Email**, select the actions and send the message. The realm needs an email server. You can also label, reorder and delete credentials.

Use **Groups** to join or leave a group, **Consents** to revoke a client's access and **Identity provider links** to link or unlink an external account. On **Sessions**, sign out one session or all sessions. If you choose **Impersonate** in the realm you signed in to, the new session replaces your own.

### Manage groups and roles

Choose **Groups**. Expand a group to see its children or choose its name to edit it. Use **Create child group** to add a group beneath it. **Move to** changes its parent. **Root** moves it to the top level. On **Members**, you can add or remove users.

On **Role mapping** for a user or group, choose **Assign role** and search by name. For a client role, choose **Client roles** and select the client first. To remove an inherited role, change the group or composite role that grants it.

Choose **Realm roles** to create a role or open one by name. You can edit its description and attributes, add or remove **Associated roles** and see **Users in role**.

**Default groups** under **Groups** and **Default roles** under **Realm roles** determine which groups and roles new users receive.

### Manage clients and client scopes

In the admin console, open **Clients** to create an OpenID Connect or SAML client. To import a client instead, choose **Import client**. Hemlock accepts a client representation, OpenID Connect registration metadata or a SAML service provider descriptor.

The client’s `access` map distinguishes `view`, `configure` and `manage`. For example, you need `manage` to read the client secret. Open **Credentials** and choose **Show** to copy it. Copy a registration access token before closing the dialog. You can generate another token, but you can’t retrieve the old one.

Use **Client scopes** in the navigation menu to edit a shared scope. On a client’s **Client scopes** tab, assign it as **Default** to include it automatically or **Optional** to let the client request it. Choose **Evaluate** to check the effective mappers and role mappings. Select a user to see example tokens. Changes to a dedicated mapper apply only to that client.

On **Roles**, create a client role, assign associated roles or check which users have it. **Service account roles** controls which roles the client can use when it requests a token on its own behalf. Choose **Download adapter config** to get the installation file for your application.

## Realm search and profile settings

The admin console uses these endpoints under `/admin/realms/{realm}/ui-ext`:

- `GET /realms/names` lists the realms you can administer. `search` matches the name or display name. `first` skips results and `max` limits the page size to 10 by default.
- `GET /info` tells realm administrators whether the realm has an enabled user storage provider.
- `PUT` on `ui-ext` saves realm settings and an optional user profile together. To include the profile, put the contents of `GET /admin/realms/{realm}/users/profile` in `upConfig`. You need `manage-realm`.

## Authorization services

To protect a client, set `authorizationServicesEnabled` to `true`. Hemlock makes the client confidential, enables its service account and grants that account the client's `uma_protection` role. A new resource server starts empty and enforces its permissions.

Use `/admin/realms/{realm}/clients/{client-uuid}/authz/resource-server` with the internal client ID. `GET settings` exports the configuration. `POST import` merges it by ID or name. You can also send `authorizationSettings` with the client. In a realm file, policies can name users, roles and groups from the same file.

Use `resource` and `scope` for the objects to protect. For example, add a role policy at `policy/role` and bind it to a resource at `permission/resource`. `POST policy/evaluate` explains the decision for a user and resources. Policies can refer to other policies. Cycles and JavaScript policies are refused.

The role `view-authorization` lets an administrator read all of this, and `manage-authorization` lets him change it. To evaluate policies for a user, he must also be allowed to view that user.

An administrator cannot change a client whose service account has admin rights that he lacks. He sees the client without its secret.

## Fine-grained admin permissions

Set `adminPermissionsEnabled` to `true` on a realm. Read `adminPermissionsClient.id` from the realm and use that ID in the [authorization API](#authorization-services). Define a policy for the administrators, then create a scope permission that names the policy. Set `resourceType` to `Users`, `Groups`, `Clients`, `Roles` or `Organizations`. An empty `resources` list means all objects of that type. For example, `view-members` on one group lets an administrator see members of that group and its children.

Use `POST policy/evaluate` with `userId`, `resourceType` and `resources` to check the decision. List requests filter the rows before pagination. A realm role still grants access even if a policy denies it. Turning off the realm switch stops applying the policies but keeps them for the next time you enable it.

To sign in as a user, send `POST /admin/realms/{realm}/users/{user-id}/impersonation` with the `impersonation` role or an `impersonate` permission. Keep the response cookies and open the URL in `redirect`. If `sameRealm` is `true`, the new login replaces your session. An administrator from `master` keeps the original login when switching to another realm. The new session records the administrator's ID and username.

## Organizations

The realm switch `organizationsEnabled` opens `/organizations` for administrators with organization permissions.
Membership lists also require access to users. Linking a provider requires `manage-identity-providers`.
Role mappings on an organization group list only the roles that the administrator can see. `manage-organizations` alone shows no roles.
To change the mappings, the administrator must be able to manage the organization and assign the roles.
`GET /organizations/{org-id}/invitations` lists invitations without the links that recipients use to join.

## Workflow administration

Only a realm administrator can manage workflows. A workflow can assign roles and delete users or clients. Check its conditions before you enable it.

Use `/workflows` below the realm URL. List definitions with `GET`, create one with `POST`, and read, change or delete a definition at `/workflows/{id}`. Use `application/json` or `application/yaml`. To copy a definition without IDs, use `?includeId=false`.

- Set `on` to an event such as `user-authenticated(portal)`. Under `concurrency`, set `cancel-in-progress` or `restart-in-progress` to the event that cancels or restarts a pending workflow.
- Use `if` to restrict a workflow to users. Combine `has-role(editor)`, `is-member-of(/staff)`, `has-user-attribute(region:west)` and `has-identity-provider-link(provider)` with `and`, `or`, `not` and parentheses.
- For a periodic scan, set `schedule.after` and `schedule.batch-size`. To delay an individual step, set its `after`, for example to `7d`. A final `restart` step can repeat a sequence that contains a delay.
- To start one execution, post to `/workflows/{id}/activate/{type}/{resourceId}`. The type is `USERS` or `CLIENTS`. Use `deactivate` instead of `activate` to cancel it.
- When a step has pending executions, move them with `POST /workflows/migrate?from={stepId}&to={stepId}` before you change the sequence.

## What is not there yet

- Users: links to a user store.
- Clients: Java key stores under `certificates`, example SAML responses and Docker installation files.
- `serverinfo` does not describe the settings of component types and mappers.
- keycloak-config-cli and `hemlock apply` also ask for components that store users.
- A sector identifier URI of a pairwise mapper is checked for its form. Nobody reads the document behind it.
- A new name of a role does not reach the mappers of identity providers.
