# Hemlock

Hemlock is Keycloak 26.8.4 reimplemented in [Blood](https://github.com/anomalyco/blood). One binary is the server and its admin tools. It uses Keycloak's endpoints, realm files and admin API, and the goal is that existing clients work unchanged.

Hemlock is an independent project. It has no connection with Keycloak or its owners.

- To see whether it can replace your Keycloak, read [State](#state) and [What differs on purpose](#what-differs-on-purpose).
- To run it, go to [Try it](#try-it).
- To move your realms or change operators, see [Move from Keycloak](docs/migration.md).
- To change the code, go to [Develop](#develop).

## State

Hemlock is at an early stage and is not ready for production. There is no release yet. Nobody has audited its cryptography, which comes from Blood's own packages and from this repository, so don't let it protect real accounts or data.

| Area | Works today | Missing today |
|---|---|---|
| Login | Passwords, one-time codes, recovery codes, security keys, passkeys, OpenID Connect, OAuth 2.0 and SAML identity providers, and the known ones such as Google, GitHub and Microsoft | Wallets (OpenID for Verifiable Presentations) |
| Self-service | Registration, password reset, required actions, [account REST API and console](packages/vein/README.md#account-api) for personal info, credentials, devices, linked accounts, applications and groups, and the organizations API | Organizations in the console, shared resources and verifiable credentials |
| OpenID Connect | Code flow, refresh tokens, client credentials, password grant, logout, DPoP, PAR, device flow, CIBA, token exchange, assertions of identity providers, client registration, client profiles and policies | Client ID metadata documents, token exchange with delegation |
| SAML | Browser and ECP login, artifact resolution, shared logout, metadata, signed and encrypted assertions, installation files for clients | SAML 1.1, which is off by default |
| Administration | Admin REST API for realms, users, groups, clients, client scopes, roles, authentication flows and required actions. [Realm search and profile settings](packages/serum/README.md#realm-search-and-profile-settings), [fine-grained admin permissions and impersonation](packages/serum/README.md#fine-grained-admin-permissions), and [admin console sign-in, realm switching, user search, creation and deletion](packages/serum/README.md#admin-console) | Other admin console pages |
| Move from Keycloak | `hemlock migrate` copies realms from the PostgreSQL database of Keycloak 26.8.4, as often as needed, with users, sessions and events, so people stay signed in | Other databases and versions, which move with realm files |
| Realm files | `hemlock import`, `hemlock export` and `start --import-realm` for whole realms, also from older Keycloak versions. `hemlock apply` with files for keycloak-config-cli, for the objects that the admin API covers | Logins with imported social identity providers |
| Command line | `hemlock admin` and `hemlock registration` for scripts of `kcadm.sh` and `kcreg.sh`, `bootstrap-admin`, `show-config`, `update-compatibility` and [more](packages/scalpel/README.md) | `--v2` of `kcadm.sh` |
| User directories | Users, groups and roles from LDAP directories, changes that go back to them, and syncs on request and on schedule. Kerberos tickets and passwords. Users behind an IPA-Tuura bridge, which is experimental and off by default | |
| [SCIM 2.0](packages/capillary/README.md) | Provision users, groups and memberships through the realm API. Search by profile attributes, request specific fields and apply PATCH operations | |
| [Docker registry](packages/capillary/registry.md) | Tokens for `docker login`, push and pull, clients with the protocol `docker-v2` and their installation files. The feature is off by default | |
| Organizations | Realm files, members, groups, roles, providers, invitations, identity-first login, account API and token scopes | Account console |
| [Workflows](#workflows) | Admin API, realm files, events and scheduled steps for users and clients | Admin console pages |
| Authorization services | Resources, scopes, policies, permissions, evaluation and settings through the [admin API](packages/serum/README.md#authorization-services) and realm files. [UMA 2.0](packages/vein/README.md#uma-20) tickets, grants and protection API. [AuthZEN](packages/vein/README.md#authzen) evaluation with `HEMLOCK_FEATURES=authzen` | |

The [parity list](docs/parity/README.md) has 2,343 rows: 2,133 done, 2 partial, 3 missing and 205 that do not apply to Hemlock.

Hemlock enables all 38 default features of Keycloak 26.8.4. `GET /admin/serverinfo` lists all 80 features and shows which are on. If `HEMLOCK_FEATURES` requests an unsupported feature, Hemlock stops at startup and names it. See [feature settings](docs/parity/features.md).

## Try it

You need Docker, `curl` and `jq`. The image runs on amd64 and arm64, and `latest` is the newest build of `master`.

```sh
docker run -d --name hemlock -p 127.0.0.1:8080:8080 \
  -e HEMLOCK_DB_URL=sqlite:hemlock.sqlite \
  -e HEMLOCK_HOSTNAME=http://localhost:8080 \
  -e HEMLOCK_LOG_FORMAT=pretty \
  -e HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin \
  -e HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=change-me \
  ghcr.io/bunkerlab-net/hemlock:latest
```

The first start creates the realm `master` and the administrator `admin`. When `docker logs hemlock` says `created the temporary admin user admin`, get a token:

```sh
TOKEN=$(curl -s http://localhost:8080/realms/master/protocol/openid-connect/token \
  -d grant_type=password -d client_id=admin-cli \
  -d username=admin -d password=change-me | jq -r .access_token)
```

The token is valid for one minute. If a later command answers 401, get a new one. Create a realm and a user in it:

```sh
curl -i http://localhost:8080/admin/realms \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"realm": "demo", "enabled": true}'

curl -i http://localhost:8080/admin/realms/demo/users \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"username": "ada", "email": "ada@example.com", "firstName": "Ada", "lastName": "Lovelace",
       "enabled": true, "credentials": [{"type": "password", "value": "change-me-too"}]}'
```

Both answer `201 Created`. Now open this address in a browser and sign in as `ada` with the password `change-me-too`:

```text
http://localhost:8080/realms/demo/account/
```

After you sign in, the account console shows your personal information. Open **Device activity** to see the session you just started.

Remove the container and its data with `docker rm -f hemlock`.

For Kubernetes, use the Helm chart as the [deployment guide](docs/deployment.md#install-the-chart) describes. For a local cluster that rebuilds when you change the code, [use Tilt](docs/deployment.md#run-locally).

## Organizations

Set `organizationsEnabled` to `true` in the realm. Use `/admin/realms/{realm}/organizations` to add an organization and its domains.
Link its identity provider before you set `identityProviderAlias` and `autoRedirect` on a domain. A wildcard such as `*.example.org` matches `example.org` and its subdomains.

An administrator with `manage-organizations` manages organizations, their groups and invitations. Memberships, roles and providers need the rights for users, roles and identity providers as well.
Set `requiresUserMembership` on the `organization` step to require membership for login.
If the client requests `organization`, a user with several memberships chooses one after authentication.

Removing a managed member or deleting the organization deletes the managed account. Unmanaged accounts stay.
While an organization is disabled, its managed members cannot sign in, and administrators cannot edit their accounts.

To invite someone, configure SMTP for the realm. Send `email` as form data to `POST /admin/realms/{realm}/organizations/{org-id}/members/invite-user`.
To revoke the invitation, delete it at `organizations/{org-id}/invitations/{id}`.
An existing account joins as an unmanaged member. A new account is managed. It can register even if the realm has registration switched off, or sign in with an identity provider.
Registration leaves the address unverified. Enable `verifyEmail` in the realm to require verification.

Clients can request `organization` for one membership, `organization:alias` for a named one or `organization:*` for all enabled memberships.
A refresh keeps the selected membership. After the user leaves that organization, the client must ask the user to sign in again.
Use `GET /realms/{realm}/account/organizations` with the user's access token to list memberships.

## Workflows

As a realm administrator, send a workflow as JSON or YAML to `POST /admin/realms/{realm}/workflows`. For example, to ask new users to set up a one-time password at their next login, send this body with `Content-Type: application/yaml`:

~~~yaml
name: Set up a second factor
on: user-created
steps:
  - uses: add-required-action
    with:
      action: CONFIGURE_TOTP
~~~

Workflows run in the background. To see which steps are pending for a user, call `GET /admin/realms/{realm}/workflows/scheduled/{user-id}` with the user's internal ID. See [Workflow administration](packages/serum/README.md#workflow-administration) for conditions, delays and cancellation.

## Settings

Hemlock reads its settings from environment variables that start with `HEMLOCK_`. `docker exec hemlock hemlock start --help` lists them all with their defaults. The database is SQLite for one replica, or PostgreSQL 19 for one or more. The deployment guide explains [the settings](docs/deployment.md#change-the-settings) and [the first administrator](docs/deployment.md#create-the-first-administrator).

## What differs on purpose

- All pages have Hemlock's own look. A realm can change the main colour, the logo and the texts. Custom Keycloak themes don't work.
- Java extensions and JavaScript policies, mappers and authenticators don't work.
- Settings are named `HEMLOCK_*`, and Hemlock doesn't read `KC_*`.
- SQLite and PostgreSQL 19 are the only databases. Hemlock has its own schema, so it can't start on the database of a Keycloak server.

[conflicts.md](docs/parity/conflicts.md) explains the reasons, and [decisions.md](docs/parity/decisions.md) lists what was decided, with the smaller differences.

## Develop

Install [mise](https://mise.jdx.dev) and activate it in your shell. It installs the Blood compiler and the other tools. `hk install` adds the commit hook, which checks the code and tests the packages that you changed.

```sh
git clone https://github.com/bunkerlab-net/hemlock.git
cd hemlock
mise install
hk install
blood pkg fetch
blood check
scripts/heavy.sh blood test packages/plasma
```

`scripts/heavy.sh` lets only one worktree run a build or test at a time, because each can take several gigabytes of memory.

Read [AGENTS.md](AGENTS.md) for the working rules and [docs/architecture.md](docs/architecture.md) for the design before you change code. The packages are named after parts of the body and tools of medicine, and [this table](docs/architecture.md#packages) says what each one does.

[Benchmarks](docs/benchmarks.md) compares the speed and memory of Hemlock with Keycloak, and says how to measure them yourself.

## License

Hemlock has the [Apache License 2.0](LICENSE). The message texts and their translations come from Keycloak, as [packages/skin/NOTICE](packages/skin/NOTICE) says. [packages/antigen/NOTICE](packages/antigen/NOTICE) credits Keycloak's list of authenticator names, [packages/suture/NOTICE](packages/suture/NOTICE) credits the realm baselines of keycloak-config-cli, and [packages/epitope/NOTICE](packages/epitope/NOTICE) credits the test data for security keys.
