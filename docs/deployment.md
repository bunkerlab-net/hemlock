# Deploy Hemlock

Use this setup for development and testing only. Hemlock's cryptography hasn't been audited.

## Run locally

Install Docker with BuildKit, Bash, `curl`, `openssl`, `sha256sum`, `jq`, and the tools in `mise.toml`. From the repository root, run:

```sh
scripts/cluster-up.sh
KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml" tilt up --context kind-hemlock
```

The first command creates a single-node Kind cluster with Istio 1.32.2, Gateway API and the metrics server. Kind's CNI enforces network policies. The command doesn't change your current context. Tilt starts PostgreSQL 19 from the subchart and three replicas, rebuilds the image when Blood sources change, and selects `pretty` logs. `deploy/kind/values.yaml` has the settings. The database keeps its data until you delete the cluster.

All three replicas share the control-plane node, so you can test pod failures but not node failures. On larger clusters, the scheduler prefers to spread replicas across nodes.

In another terminal, forward the gateway to a free local port:

```sh
KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml" kubectl --context kind-hemlock \
  -n istio-system port-forward service/istio-ingressgateway 8080:80
```

Tilt also starts [Mailpit](https://mailpit.axllent.org), a mail server that keeps every mail and delivers none. Read the mails at `http://localhost:8025`. In a realm's email settings, use the host `mailpit-smtp` and port `25`, without encryption or login. Mailpit is for local development and isn't part of the Hemlock chart. In production, use your own mail server or a service such as Amazon SES.

To try the login, open the following address and sign in as `admin` with the password `admin`. This account exists only on the local cluster.

```text
http://hemlock.localhost:8080/realms/master/protocol/openid-connect/auth?client_id=security-admin-console&redirect_uri=http://hemlock.localhost:8080/admin/master/console/&response_type=code&scope=openid&code_challenge=_MCqxv6x_t74HKKKFMYYgDLWXLgQXrG12ugAr-WbWgU&code_challenge_method=S256
```

Stop Tilt and the port forward, then run `scripts/cluster-down.sh`.

For the end-to-end tests, run `mise exec -- scripts/cluster-e2e.sh` instead, without an existing `hemlock` cluster. It creates and deletes its own cluster. Use OpenSSL 3.5 or later. The Kerberos test needs the MIT KDC and client tools, and curl with SPNEGO. To run just one part, add `login`, `certificate`, `kerberos`, `rollout`, `database`, `chart` or `operator`. To reuse a local development build, set `OPERATOR_BINARY` to its path for that command.

## Run one container with SQLite

SQLite needs no other server, but it supports one replica only. Hemlock creates the file if it doesn't exist. Keep it on a volume:

```sh
docker run --rm -it -p 127.0.0.1:8080:8080 -v hemlock:/home/hemlock \
  -e HEMLOCK_DB_URL=sqlite:hemlock.sqlite -e HEMLOCK_LOG_FORMAT=pretty \
  -e HEMLOCK_HOSTNAME=http://localhost:8080 \
  -e HEMLOCK_BOOTSTRAP_ADMIN_USERNAME=admin -e HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD=change-me \
  ghcr.io/bunkerlab-net/hemlock:latest
```

The two `HEMLOCK_BOOTSTRAP_ADMIN_*` settings [create the first administrator](#create-the-first-administrator) and count only at the first start, when the volume has no database yet.

The server runs as the user `hemlock`, number 65532, and never as root. `/home/hemlock` is its home and working directory. Everything else in the image belongs to root, so a file directly in `/` can't be created. `sqlite:hemlock.sqlite` is relative to the working directory, and `sqlite:/home/hemlock/hemlock.sqlite` and `sqlite:///home/hemlock/hemlock.sqlite` are absolute. Stop the server before you replace the file, because it stays open.

## Install the chart

Use Kubernetes 1.33 or later with native sidecars, Istio sidecar injection, the metrics API, and a CNI or controller that enforces `NetworkPolicy`. The chart uses Istio `Gateway`, `VirtualService` and `DestinationRule` with the existing `istio: ingressgateway` deployment. This avoids separate Gateway API CRDs and limits retries to reads.

For [Kubernetes Gateway API](https://istio.io/latest/docs/tasks/traffic-management/ingress/gateway-api/), see [the local Gateway and HTTPRoute](../deploy/kind/gateway.yaml). They use the same ingress deployment with another hostname. Restrict routes to the namespace you trust, replace forwarded headers, and set `hostname` to the public URL. Keep the gateway service account and pod selector in the chart's policies in sync with that deployment.

Local traffic uses HTTP on port 80. To terminate TLS at the gateway, create a TLS Secret in the ingress gateway namespace, set `gateway.tls.credentialName` to its name, and set `gateway.tls.enabled=true`. The gateway redirects HTTP to HTTPS on port 443 and requires TLS 1.2 or later.

On the local cluster, use the following commands **instead of Tilt**:

```sh
export KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml"
docker build -t ghcr.io/bunkerlab-net/hemlock:local .
kind load docker-image --name hemlock ghcr.io/bunkerlab-net/hemlock:local
helm dependency update deploy/helm/hemlock
helm --kube-context kind-hemlock install hemlock deploy/helm/hemlock \
  --namespace hemlock --values deploy/kind/values.yaml --wait
```

For other clusters, set `image.digest` and `gateway.host`, and [name the first administrator](#create-the-first-administrator) before you install the chart. If users reach the gateway under another URL, for example with another port, set `hostname` to it. Use the digest of a release, because the registry deletes older images of single commits. The chart defaults to `ecs` logs.

Choose where the database runs. SQLite isn't supported by the chart:

- **Your own PostgreSQL 19.** Create the Secret `hemlock-db` in the release namespace with the connection URL in key `url`, or set `database.existingSecret` and `database.existingSecretKey`. Never pass a URL to Helm.
- **PostgreSQL from the subchart.** Set `postgresql.enabled=true`. The chart generates the passwords. This is one server without a replica, so it isn't highly available.

Each replica brings the database schema up to date when it starts. One replica does the work, and the others wait and get no traffic. Kubernetes restarts a replica that waits for longer than two minutes, so raise `startupProbe.failureThreshold` before an update that changes a large database.

See the [chart parameters](../deploy/helm/hemlock/README.md).

## Install the Kubernetes operator

Already run the Keycloak operator? [Move from Keycloak](migration.md) with a separate namespace and database.

Use the operator **instead of** the server chart to run existing `Keycloak` and `KeycloakRealmImport` manifests. Give it a namespace of its own and PostgreSQL 19. Grant permission to edit these resources only to people you trust to run pods and read Secrets in that namespace. A custom image or pod template can mount any Secret there.

**Anyone who can create or change `KeycloakOIDCClient` or `KeycloakSAMLClient` resources can manage any client in any realm of the referenced server, including `master`.** The operator acts as an administrator.

Set `IMAGE` to the full Hemlock release image with its digest and `NAMESPACE` to the namespace for the servers. Install one pair of controllers per namespace. Add `--skip-crds` if another tool or team manages the CRDs:

```sh
helm install hemlock-operator deploy/operator --namespace "$NAMESPACE" --set-string image="$IMAGE"
```

The chart installs all four CRDs by default. Only `Keycloak` and `KeycloakRealmImport` are required. Don't run another operator for the same resources. If you use Operator Lifecycle Manager, run `scripts/operator-bundle.sh "$IMAGE"` instead to generate an own-namespace bundle in `.tmp/operator-bundle`.

1. Adapt [the server example](../deploy/operator/examples/server.yaml). Set the public hostname and reference the database username and password by Secret and key. Don't put passwords in the URL. Set `http.tlsSecret` for TLS or use a gateway.
2. Create the resource and wait for `Ready`. Read `HasErrors.message` for warnings even when `HasErrors` is false. The Secret `NAME-initial-admin` holds the generated username and password unless `bootstrapAdmin.user.secret` names your own.
3. Create a [realm import](../deploy/operator/examples/realm.yaml). Give each placeholder a Secret key. Wait for `Done`. An existing realm isn't replaced, and deleting the import doesn't delete the realm.

By default, all sources can reach the application and management ports. Restrict each port with a list of Kubernetes network policy peers. A missing or empty list allows all sources on that port. Even when the server uses HTTPS, probes and metrics use HTTP on the management port. For example, to admit the chart's Istio gateway and Prometheus pods only, use:

```yaml
spec:
  networkPolicy:
    http: &gateway
      - namespaceSelector:
          matchLabels: {kubernetes.io/metadata.name: istio-system}
        podSelector:
          matchLabels: {istio: ingressgateway}
    https: *gateway
    management:
      - namespaceSelector:
          matchLabels: {kubernetes.io/metadata.name: monitoring}
        podSelector:
          matchLabels: {app.kubernetes.io/name: prometheus}
```

Scale through `spec.instances` or the scale subresource. Changed Secrets and ConfigMaps restart replicas. `RecreateOnImageChange` stops all replicas on an image change. `Explicit` does the same for a changed revision. `Auto` runs the two [compatibility commands](#find-out-if-an-update-can-roll) in a Job and rolls only if the check succeeds. Custom images need the Hemlock entrypoint and `/bin/sh` for Jobs. To suspend changes, set `operator.keycloak.org/pause` to `"true"` and wait for `operator.keycloak.org/paused`.

Run `mise exec -- scripts/operator-e2e.sh` for the lifecycle without Istio, or `mise exec -- scripts/cluster-e2e.sh operator` for the mesh with Prometheus. With [strict mutual TLS](https://istio.io/latest/docs/tasks/security/authentication/mtls-migration/), enable injection in the server namespace. Import Jobs need the same access to PostgreSQL as the server. Use [native sidecars](https://istio.io/latest/blog/2023/native-sidecars/) so the Jobs can finish.

### Upgrade the operator

Update the CRDs first if this chart manages them, because `helm upgrade` doesn't. The [chart's readme](../deploy/operator/README.md#update-the-crds) has the commands for both steps.

### Manage clients (experimental)

1. Set `spec.features.enabled: [client-admin-api:v2]` on the `Keycloak`. Allow the operator to reach its Service. For HTTPS, the certificate in `spec.http.tlsSecret` must have a DNS subject alternative name. The operator trusts that certificate and does not present a client certificate.
2. For a server named `example`, put the ID and secret of a `master` admin service account in Secret `example-admin`, keys `client-id` and `client-secret`. On an empty database, set `spec.bootstrapAdmin.service.secret: example-admin` before first start to create that account. On an existing database, provision it yourself. The initial admin user is separate.
   Give that service account the `kc-admin-api` default client scope.
3. Create the client in the same namespace. For an OIDC secret, label the referenced Secret `operator.keycloak.org/kind=KeycloakOIDCClient`.

```yaml
apiVersion: k8s.keycloak.org/v2alpha1
kind: KeycloakOIDCClient
metadata: {name: till}
spec:
  keycloakCRName: example
  realm: shop
  client:
    enabled: true
    loginFlows: [SERVICE_ACCOUNT]
    auth: {method: client-secret, secretRef: {name: till-login, key: password}}
```

For `KeycloakSAMLClient`, use SAML client fields instead of `auth` and `loginFlows`. The resource name is the client ID. Check `status.uuid` and `HasErrors`. The operator writes on changes to the client or its Secret, not on changes in the admin console. Deleting the resource deletes the client unless the server resource is gone or the feature is off. To move to another server or realm, delete and recreate the resource.

## Create the first administrator

The first replica that starts on an empty database creates the realm `master`. Set these variables before that start. Without them, only a browser on the machine of the server can create the administrator, at `http://localhost:8080/`:

| Variable | Default | Creates |
|---|---|---|
| `HEMLOCK_BOOTSTRAP_ADMIN_USERNAME` and `HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD` | `temp-admin`, and no password | A user with all rights |
| `HEMLOCK_BOOTSTRAP_ADMIN_CLIENT_ID` and `HEMLOCK_BOOTSTRAP_ADMIN_CLIENT_SECRET` | `temp-admin`, and no secret | A client with all rights, for scripts |

If nobody can log in any more, add an administrator at any time. The command needs only the database, so it also works beside a running server:

```sh
kubectl exec -it deploy/hemlock -- hemlock bootstrap-admin user --username rescue
```

It asks for the password, which has to fit the password policy of the realm `master`. In a script, name variables instead: `--password:env PASSWORD --no-prompt`. `hemlock bootstrap-admin service` adds a client with a secret in place of a user.

For the first start in the cluster, put the variables in a Secret and set `extraEnvVarsSecret` to its name. Hemlock ignores them on every later start, so remove the Secret after the first one. Both accounts are temporary: replace them with accounts of your own.

## Bring your realms from Keycloak

To move a server or change operators, follow [Move from Keycloak](migration.md). For later backups and restores, use these commands:

```sh
hemlock import --dir export
hemlock export --dir backup --realm shop --users different_files --users-per-file 1000
```

- Both need `HEMLOCK_DB_URL` or `HEMLOCK_DB_URL_HOST`. Use `--file` for a single file.
- An import replaces a realm that is there already. With `--override false` it leaves that realm alone.
- Realm files keep verifiable credential grants, their saved attributes and issuance history even when `oid4vc-vci` is off. Keep wallet client IDs and user IDs with those records. Import assigns new IDs to individual issuances.
- For existing users, `hemlock apply` adds missing grants. It never withdraws a grant or changes issuance history. Use a realm import to restore that history. For a new user with issuance history, `apply` needs permission to run a partial import.
- A realm goes in completely or not at all. Read the warnings: they name what Hemlock left out or does not use yet.
- A folder needs less memory than one file: 100,000 users took 90 MB from a folder and 620 MB from one file.
- An export contains password hashes, client secrets and private keys. Keep it as safe as the database. Only its owner can read the files.
- The files of an export take their places when all of them are whole. Until then their names end in `.part`. If the command is killed, delete those files: they have secrets too.
- A text of a realm that looks like `${NAME}` takes the value of the environment variable `NAME` when the file comes in, as in Keycloak. Names that start with `HEMLOCK_` stay as they are, so no realm file can read the settings of the server. Keep other secrets out of the environment when you import files of others.

`hemlock start --import-realm`, or `HEMLOCK_IMPORT_REALM=true`, imports the files in `HEMLOCK_IMPORT_DIR` (`data/import`) at the start and skips realms that exist. In these files `${NAME:default}` takes the value of the environment variable `NAME`.

### Keep what older versions allowed

These settings bring back what older versions of Keycloak did, for all realms at once. All are `false`, all are deprecated, and the log names each one that is on. Where the table names a client attribute, set that for the clients that need it instead.

| `HEMLOCK_SPI_...` | Allows | Client attribute |
|---|---|---|
| `LOGIN_PROTOCOL__OPENID_CONNECT__ALLOW_TOKEN_INTROSPECTION_WITHOUT_AUDIENCE_CHECK` | Every client with a secret can ask about every access token | `allow.token.introspection.without.audience.check` |
| `LOGIN_PROTOCOL__OPENID_CONNECT__ALLOW_USERINFO_WITH_LIGHTWEIGHT_ACCESS_TOKEN` | Lightweight access tokens open the UserInfo endpoint | `allow.userinfo.with.lightweight.access.token` |
| `LOGIN_PROTOCOL__OPENID_CONNECT__ALLOW_OIDC_PARAMS_IN_REDIRECT_URIS` | Redirect URIs can have parameters such as `state` and `code` | `allow.oidc.params.in.redirect.uris` |
| `LOGIN_PROTOCOL__OPENID_CONNECT__ALLOW_INITIATING_IDP_LOGOUT_PARAM` | `initiating_idp` in a logout names the identity provider that doesn't need to hear of it |  |
| `LOGIN_PROTOCOL__OPENID_CONNECT__ALLOW_MULTIPLE_AUDIENCES_FOR_JWT_CLIENT_AUTHENTICATION` | The token that a client proves itself with can also be for others |  |
| `EMAIL_SENDER__DEFAULT__ALLOW_LEGACY_IDN_CONVERSION` | Mail addresses can have domains such as `müller.example`, also without SMTPUTF8 |  |

## Refuse common passwords

The password policy `passwordBlacklist(NAME)` refuses every password on a list. The lists are in the database, so all replicas have the same ones. Store a file with one password on each line, or a `.bloom` file of Keycloak:

```sh
hemlock build-password-denylist common.txt
```

The policy names the list by its file name, here `passwordBlacklist(common.txt)`. `-o NAME` chooses another name. `--fpp` says how many other passwords the list may refuse by mistake; the default is `0.0001`, which is one in 10,000. The same command with a new file replaces the list for every replica at once. Store the lists of a realm before you import it.

## Work with the admin API from a shell

`hemlock admin` has the commands of `kcadm.sh`, and `hemlock registration` those of `kcreg.sh`. Scripts work when you change the name of the program:

```sh
hemlock admin config credentials --server https://id.example.org --realm master --user admin
hemlock admin update realms/shop -s registrationAllowed=true
```

Trust stores and keys have to be PEM files, and `--insecure` is refused. [The page of `scalpel`](../packages/scalpel/README.md) lists all differences. For completion in bash, run `source <(hemlock completion)`; `hemlock completion zsh` and `fish` work too.

## Change the settings

Hemlock reads its settings from environment variables. `hemlock start --help` lists them all with their defaults, `hemlock show-config` prints those that count now, and `hemlock start --dry-run` checks them and starts nothing. Most have the name of the Keycloak option: `--http-port` becomes `HEMLOCK_HTTP_PORT`. The [parity list](parity/configuration.md) shows every Keycloak option and its replacement.

If you already run Keycloak, start with the same environment variables. Follow the warnings to switch from `KC_*`, `KEYCLOAK_ADMIN` and `KEYCLOAK_ADMIN_PASSWORD` to `HEMLOCK_*`. If you set both names, `HEMLOCK_*` wins. `hemlock show-config` names the source. The operator passes `additionalOptions` in Keycloak's format too.

Keep `jdbc:` in `KC_DB_URL` but leave it out of `HEMLOCK_DB_URL`. For example, `KC_SHUTDOWN_DELAY=1m` becomes `HEMLOCK_SHUTDOWN_DELAY_MS=60000`. Hemlock warns and ignores options it doesn't have, such as cluster cache settings. An invalid value or a database other than PostgreSQL in `KC_DB` stops the start.

- Hemlock doesn't start if a `HEMLOCK_*` name is unknown, or if a setting has no effect without another one. This way a spelling mistake can't switch off a protection.
- `HEMLOCK_HOSTNAME` is required, because links and the `iss` claim of tokens contain it. For tests, set `HEMLOCK_HOSTNAME_STRICT=false` instead, and Hemlock uses the host name of the request.
- `HEMLOCK_PROFILE=dev` is for trying things: unless you set them, the database is `sqlite:hemlock.sqlite` and `HEMLOCK_HOSTNAME_STRICT` is false.
- `HEMLOCK_TRANSACTION_DEFAULT_TIMEOUT` limits request transactions (default `5m`). Allow more time for migrations, imports and exports with `HEMLOCK_TRANSACTION_SETUP_TIMEOUT` (default `30m`). Both include waits for database locks. SQLite finishes a running statement before rolling back.
- A PostgreSQL pooler must pass the startup parameter `options=-c transaction_timeout=...` to the server. Hemlock checks the effective limit at startup and refuses to start if the pooler drops it.
- `HEMLOCK_FEATURES` and `HEMLOCK_FEATURES_DISABLED` take the feature names of Keycloak. `HEMLOCK_FEATURE_<NAME>` takes `enabled`, `disabled` or a version. The [feature list](parity/features.md) shows what works. Hemlock doesn't start if you turn on a feature that it doesn't have yet.
- For wallet discovery, add `oid4vc-vci` to `HEMLOCK_FEATURES` and set `verifiableCredentialsEnabled` to `true` on the realm. Wallets read `/.well-known/openid-credential-issuer/realms/<realm>` and `/.well-known/jwt-vc-issuer/realms/<realm>`. With `Accept: application/jwt`, the first document is signed when the realm has an active key for `oid4vci.signed_metadata.alg` (default `RS256`). Set `oid4vci.signed_metadata.lifespan` in seconds (default `3600`). If signing is unavailable, the answer is JSON.
  Realm attributes `oid4vci.request.encryption.required` and `oid4vci.response.encryption.required` require encryption separately. Leave `oid4vci.request.zip.algorithms` unset: the issuer does not yet accept compressed requests. `oid4vci.batch_credential_issuance.batch_size` advertises batches of two or more. `oid4vci.issuer_info` takes a JSON array of objects with `format` and `data`.
  A wallet obtains a fresh `c_nonce` by posting to `/realms/<realm>/protocol/oid4vc/nonce`. The realm attribute `vc.c-nonce-lifetime-seconds` sets its lifetime (default `60`). A successful request uses up its nonce on every replica.
  Create an `oid4vc` client scope for each credential configuration. Set `vc.format` to `dc+sd-jwt` or `jwt_vc_json`. The scope name is the default `vc.credential_configuration_id`. `vc.expiry_in_seconds` defaults to `31536000`; `vc.refresh_interval_in_seconds` cannot be longer than that lifetime. Assign the scope as optional to the wallet's OpenID Connect client and set its `oid4vci.enabled` attribute to `true`.
  For mobile documents, also enable `oid4vc-mdoc`. Set `vc.format` to `mso_mdoc` and `vc.verifiable_credential_type` to the document type. Give each claim mapper an `mdoc.namespace`. For holder binding use `cose_key` in `vc.cryptographic_binding_methods_supported`. Install a signing key with a CA-issued certificate, not a self-signed one.
  For an attested holder key, configure a `default-trust` identity provider with its public JWKS as the `publicKeySignatureVerifier` setting. On each wallet client, list its allowed provider aliases in `oid4vci.attester_trust_idps`, separated by commas.
  To create offers by REST, also enable `oid4vc-vci-rest-credential-offer`. Send a bearer token to `GET /realms/<realm>/protocol/oid4vc/create-credential-offer` with `credential_configuration_id`. Set `type` to `uri` (default), `qr` or `uri_qr`. Only holders of the realm role `credential-offer-create` can set `target_user` to another username. The target must already have the credential.
  Enable `oid4vc-vci-preauth-code` for `pre_authorized=true`. This defaults the target to the signed-in user. Share the URL or QR code only with the intended recipient: the wallet can redeem the code once without signing in. The realm attribute `credentialOfferLifespanS` sets the maximum offer lifetime in seconds (default `300`). Use `expire` to end an offer earlier, in Unix seconds.
- Set `HEMLOCK_FEATURES=parameterized-scopes` to let clients request optional scopes such as `project:42`. Under **Client scopes**, turn on **Parameterized scope**, select a type and assign the scope as optional. Use `{0}` in the consent text for the requested value. The **Allow user data access** switch lets a username mapper read the named user's properties without `view-users`.
- Set `HEMLOCK_FEATURES=ipa-tuura-federation` to let users of a FreeIPA, Active Directory or LDAP log in through an [IPA-Tuura](https://github.com/freeipa/ipa-tuura) bridge. This is experimental, and nobody has tried it with a real bridge yet. Under **User federation**, add a provider of the kind `ipatuura`. Enter the server as `HOST:PORT` without `https://`, and the name and password of an administrator of the bridge. Hemlock always uses HTTPS. If a private authority signed the certificate of the bridge, add it to `HEMLOCK_TRUSTSTORE_PATHS`.
  Every new user of the realm is also created in the directory. A new password is stored in Hemlock only, and from then on the password of the directory no longer works for that user. For Kerberos tickets, also turn on the step **Kerberos** in the login flow.
- Set `HEMLOCK_FEATURES=client-types` to use client templates. Read `GET /admin/realms/REALM/client-types` to see the global types and the types for that realm. Use `PUT` on the same path to replace the realm list. Under **Clients** > **Create client**, select **Client type** or leave it empty. You cannot change the type after you create the client. A change to the type applies to existing clients too.
- Set `HEMLOCK_FEATURES=parameterized-scopes,token-exchange-delegation` and enable standard token exchange on the requesting client. In new realms, grant the actor the `delegate` permission for the subject. On a client that requires consent, request `delegation:user:USERNAME` or `delegation:client:CLIENT_ID` to name that actor in `may_act`. Exchange the subject and actor access tokens together. The resulting access token carries `act` and cannot be refreshed. The actor chain can have up to eight actors and take up to 4 KiB in JSON.
- Set `HEMLOCK_FEATURES=resource-indicators` to let clients name the one resource that a token is for, in the parameter `resource` (RFC 8707). Give the client of the resource its address in **Resource URL**, or name it as `urn:client:CLIENT_ID`. It must also be in the audience of the token, through a role or an audience mapper. Every refresh leads to a token for the same resource.
- Set `HEMLOCK_FEATURES=identity-assertion-jwt` for identity assertions in the JWT authorization grant. An assertion with header `typ` set to `oauth-id-jag+jwt` must name the calling client in `client_id` and include `iat`. It works only once, even when the provider permits reuse of other assertions. Link the account to the provider before using the grant.
- Set `HEMLOCK_FEATURES=cimd` to let clients describe themselves at the address that is their client ID (OAuth Client ID Metadata Document), as MCP clients do. In **Client policies**, add a profile with the executor `client-id-metadata-document` and a policy with the condition `client-id-uri`. Set the same **Trusted domains** in both. Without them, no document counts. Users always see a consent page with the host of the client.
  Hemlock reads a document with HTTPS from public addresses, follows no redirect and waits five seconds at most. All replicas together ask for one document at most once in ten seconds, also after a failure. In a minute they read documents of 120 unknown clients for a realm and 30 from one host. At 1000 such clients, the realm refuses new ones. After a document has expired for 30 days, the cleanup job removes its client only if it is enabled and has no pending login, session or consent.
  A document counts as long as its `Cache-Control` says, within limits. Set them in seconds with `HEMLOCK_SPI_CLIENT_POLICY_EXECUTOR__CLIENT_ID_METADATA_DOCUMENT__MIN_CACHE_TIME` (default `300`) and `..._MAX_CACHE_TIME` (default `259200`). `..._UPPER_LIMIT_METADATA_BYTES` is the size of the largest document (default `5000`).
- Set `HEMLOCK_FEATURES=token-exchange:v1,admin-fine-grained-authz:v1` for legacy token exchange with permission checks on `realm-management`. The standard token exchange provider still handles requests it supports. The first version of admin permissions replaces version 2. It supports only `token-exchange` for clients and identity providers, and `impersonate` and `user-impersonated` for users. Turning on a permission does not grant access: assign a policy to it. `user-impersonated` can restrict an existing grant but never grants impersonation.
  - Grant `token-exchange` on each identity provider separately. Use its alias in `subject_issuer` to sign in with an external token, or in `requested_issuer` to get a token for a linked account. Configure UserInfo for opaque tokens. For signed JWTs, enable signature validation and set the provider's issuer and verification key or JWKS URL.
  - For a SAML assertion, set the target client's assertion consumer URL and grant `token-exchange` on that client. Send its client ID as `audience` and `urn:ietf:params:oauth:token-type:saml2` as `requested_token_type`. The `access_token` field contains the base64url-encoded assertion.
- With `HEMLOCK_HTTP_ACCESS_LOG_ENABLED=true`, Hemlock logs each public request. The log never contains query strings, cookies, credentials or bodies.
- `HEMLOCK_HOSTNAME_DEBUG=true` adds the page `/realms/<realm>/hostname-debug`, which shows how Hemlock sees its URLs. It shows request headers and settings to everyone, so turn it off again.
- To read the API reference at `/openapi/ui` on the management port, add `openapi` to `HEMLOCK_FEATURES` and set `HEMLOCK_OPENAPI_ENABLED=true` and `HEMLOCK_OPENAPI_UI_ENABLED=true`. For just the document at `/openapi`, leave the second switch off.
  With `client-admin-api:v2` enabled, `/openapi` serves the client API document for `kcadm.sh --v2` and `/openapi/full` serves the full document. The reference page offers both.

In the cluster, put such variables in a ConfigMap and set `extraEnvVarsCM` to its name.

### Find out if an update can roll

Before you update, describe the replicas that run now. Then compare the new version, with the new settings, with that description:

```sh
hemlock update-compatibility metadata --file old.json
hemlock update-compatibility check --file old.json
```

The second command ends with 0 if replicas can be replaced one after the other, and with 3 if all have to stop first. That is so for another major or minor version, another schema of the database, and features that no two replicas may disagree about.

### Trust a reverse proxy

`X-Forwarded-*` headers tell Hemlock the address of the client and the public URL. Anyone can send them, so set `HEMLOCK_PROXY_TRUSTED_ADDRESSES` to the addresses of your proxies whenever you set `HEMLOCK_PROXY_HEADERS`. Like Keycloak, Hemlock takes the **first** address in `X-Forwarded-For`. The proxy must therefore replace the header and not append to it.

The chart does this for you. Hemlock trusts only `127.0.0.6`, the address from which the Istio sidecar connects. That is safe because the sidecar accepts only mutual TLS, the authorization policy lets only the gateway reach the public port, and the gateway replaces the headers that a client sent.

The gateway must know the address of the client itself. Behind another load balancer, set `numTrustedProxies` in Istio's [gateway topology](https://istio.io/v1.32/docs/ops/configuration/traffic-management/network-topologies/). Otherwise all users seem to have the address of that load balancer, and one attacker can lock out everyone.

### Let clients prove who they are with a certificate

A client can use a TLS certificate in place of a secret, and its tokens can belong to one (`tls.client.certificate.bound.access.tokens`). The proxy that ends TLS checks it and passes it on in a header. Choose the proxy with `HEMLOCK_SPI_X509CERT_LOOKUP__PROVIDER`: `rfc9440`, `envoy`, `traefik`, `haproxy`, `apache` or `nginx`. The last three also need the name of the header, for example `HEMLOCK_SPI_X509CERT_LOOKUP__NGINX__SSL_CLIENT_CERT`.

- **Whoever can send this header can be any client, and use its tokens.** So Hemlock starts with these settings only if `HEMLOCK_PROXY_HEADERS` is set and `HEMLOCK_PROXY_TRUSTED_ADDRESSES` names your proxies. Your proxy must remove the header from every request that comes in. Hemlock takes no certificate from a request with two of them.
- A client that names an authority (`x509.casubjectdn`) needs a certificate below an authority from `HEMLOCK_TRUSTSTORE_PATHS`. The authorities of the system don't count here.

### Let users log in with a certificate

Users can log in with the certificate of a smart card. Set up the proxy and its header as [for clients](#let-clients-prove-who-they-are-with-a-certificate). Then add the step `X509/Validate Username Form` to a browser flow, or `X509/Validate Username` to a direct grant flow, with the settings that you know from Keycloak.

1. Let the proxy ask for a certificate without insisting on one. Then everybody else still gets the page for the password.
   - **nginx.** Set [`ssl_verify_client optional_no_ca`](https://nginx.org/en/docs/http/ngx_http_ssl_module.html#ssl_verify_client), and pass on [`$ssl_client_escaped_cert`](https://nginx.org/en/docs/http/ngx_http_ssl_module.html#variables) with `proxy_set_header`. That also replaces a header from outside. nginx sends no authorities, so put those between the certificate and the root into `HEMLOCK_TRUSTSTORE_PATHS` too. It answers an expired certificate with an error page of its own. `scripts/test-certificates.sh` has a whole example.
   - **Istio.** Configure the [gateway](https://istio.io/latest/docs/ops/configuration/traffic-management/network-topologies/#configuring-x-forwarded-client-cert-headers) with `gatewayTopology.forwardClientCertDetails: SANITIZE_SET` and `proxyHeaders.setCurrentClientCertDetails.cert: true`, as in [the local example](../deploy/kind/istio.yaml). Give it the [client CA](https://istio.io/latest/docs/tasks/traffic-management/ingress/secure-ingress/#configure-a-mutual-tls-ingress-gateway). Set `gateway.tls.clientCertificate=true` with TLS enabled in the chart. This selects `OPTIONAL_MUTUAL` and makes the server sidecar forward the header without appending its own certificate. Set `HEMLOCK_SPI_X509CERT_LOOKUP__PROVIDER=envoy` on Hemlock.
2. Add the root of your certificates to `HEMLOCK_TRUSTSTORE_PATHS`, and write its name into **Certificate Authority subject DN** in the step, such as `CN=Clinic Root,O=Clinic,C=DE`. Without it, every certificate counts that the proxy lets through, and the log warns about that. An old root that signed itself with SHA-1 works too. Everything below it needs a newer signature.
3. Choose what identifies a user. An address or a number that your authority gives out only once is safer than a pattern for the whole name.
4. Turn on a check for revoked certificates:
   - **Enable CRL Distribution Point** fetches the list that the certificate names. **CRL Checking Enabled** has to be on too. All replicas share the list until the next one is due. The admin API empties this cache with `POST /admin/realms/{realm}/clear-crl-cache`.
   - **CRL Path** names a file below `HEMLOCK_CRL_DIR`. Mount that folder on every replica.
   - **OCSP Checking Enabled** asks the responder of the authority at every login. If nobody answers, nobody gets in, unless **OCSP Fail-Open Behavior** allows it.

Port 8443 of Hemlock asks for no certificates, so this needs a proxy ([CONF-13](parity/conflicts.md#conf-13-client-certificates)).

### Ask users on their phones

A client with OpenID Connect CIBA names a user, and that user agrees on a phone. Hemlock doesn't reach phones itself. It calls a server of yours, the authentication channel. Set its address in `HEMLOCK_SPI_CIBA_AUTH_CHANNEL__CIBA_HTTP_AUTH_CHANNEL__HTTP_AUTHENTICATION_CHANNEL_URI`. It gets the same call as from Keycloak, answers with status 201, and reports what the user said to `/realms/{realm}/protocol/openid-connect/ext/ciba/auth/callback`. Use HTTPS, because each call has a token that can answer for the user.

### Publish Shared Signals Framework metadata

Set `HEMLOCK_FEATURES=ssf`. In each realm that sends security events, set the realm attribute `ssf.transmitterEnabled` to `true`. Receivers can then read `/realms/REALM/.well-known/ssf-configuration` or `/.well-known/ssf-configuration/realms/REALM`. To publish the older document at `/realms/REALM/.well-known/sse-configuration` too, set `HEMLOCK_SPI_WELL_KNOWN__SSE_CONFIGURATION__ENABLED=true`.

The following settings have the prefix `HEMLOCK_SPI_SSF_TRANSMITTER__DEFAULT__`:

| Setting | Default | Purpose |
|---|---|---|
| `SSE_CAEP_ENABLED` | `true` | Allow the older RISC delivery methods. |
| `SUBJECT_MANAGEMENT_ENABLED` | `true` | Let receivers add and remove subjects. |
| `DEFAULT_SUBJECTS` | `NONE` | Notify a receiver only about subjects it subscribes to. Use `ALL` to include subjects by default. |
| `CRITICAL_SUBJECT_MEMBERS` | `user` | List the required members of a complex subject, separated by commas. |
| `SUBJECT_REMOVAL_GRACE_SECONDS` | `0` | Keep sending events for this many seconds after a subscription ends. |
| `USER_SUBJECT_FORMAT` | `iss_sub` | Identify the user by issuer and subject. |
| `SIGNATURE_ALGORITHM` | `RS256` | Sign security event tokens with this algorithm. |
| `SUPPORTED_EVENTS` | All five account and session events | List supported event aliases or URIs, separated by commas. |
| `MIN_VERIFICATION_INTERVAL_SECONDS` | `60` | Minimum time between verification requests. |
| `ALLOW_INSECURE_PUSH_TARGETS` | `false` | Permit HTTP and private addresses for closed networks. The receiver's `ssf.validPushUrls` list still applies. |
| `TRANSMITTER_INITIATED_VERIFICATION_DELAY_MILLIS` | `1500` | Delay automatic verification of a new stream by this many milliseconds. |
| `PUSH_ENDPOINT_CONNECT_TIMEOUT_MILLIS` | `1000` | Limit the time to connect to a receiver. |
| `PUSH_ENDPOINT_SOCKET_TIMEOUT_MILLIS` | `1000` | Limit the wait for the receiver's answer. |
| `OUTBOX_DRAINER_INTERVAL` | `30s` | Wait this long between batches. Set to `0` to stop push delivery and retention on this replica. |
| `OUTBOX_DRAINER_BATCH_SIZE` | `50` | Limit each worker to this many events per batch. |
| `OUTBOX_DRAINER_MAX_ATTEMPTS` | `8` | Move a failed push to dead letters after this many attempts. |
| `OUTBOX_PENDING_MAX_AGE` | `2d` | Move pending and held events older than this to dead letters. Set to `0` to disable expiry. |
| `OUTBOX_DELIVERED_RETENTION` | `24h` | Keep delivered events for this long. |
| `OUTBOX_DEAD_LETTER_RETENTION` | `30d` | Keep dead letters for this long. |
| `METRICS_ENABLED` | `true` | Count events lost when a receiver exceeds 100,000 pending and held events in `hemlock_ssf_events_lost_total`. |

Set `ssf.enabled` to `true` on the client. Use its service account to request `ssf.read` for reading streams or `ssf.manage` for creating, changing and deleting streams and subscriptions. You can require an additional realm role or `client.role` with `ssf.requiredRole`. To accept user tokens too, set `ssf.requireServiceAccount` to `false`. For push, set `ssf.validPushUrls` to permitted HTTPS URLs separated by `##`. An entry ending in `/*` covers paths below it.

### Serve HTTPS without a gateway

Set `HEMLOCK_HTTPS_CERTIFICATE_FILE` and `HEMLOCK_HTTPS_CERTIFICATE_KEY_FILE` to open port 8443 with TLS 1.3. The first certificate must be the one of the server, and not of a certificate authority. Restart Hemlock when the certificate changes. The TLS code hasn't been audited, so prefer a gateway.

This port refuses requests with more than 8 KiB or 32 lines of headers ([CONF-28](parity/conflicts.md#conf-28-large-request-heads-on-the-https-port)). Browsers with Kerberos tickets of Active Directory and clients with ML-DSA tokens can send more. Port 8080 has the limits of Keycloak, so put a gateway in front of it for them.

### Prepare for quantum computers

Whoever records encrypted traffic today can decrypt it once a large quantum computer exists. A hybrid key exchange such as `X25519MLKEM768` prevents that. Signatures are less urgent, because nobody can forge them later for a login of today.

- **Gateway.** [Istio offers `X25519MLKEM768` by default](https://istio.io/latest/blog/2026/pqc-update/) from version 1.32, and still accepts older key exchanges. To refuse those, set `gateway.tls.ecdhCurves={X25519MLKEM768,P-384}` in the chart. That locks out clients that know neither, among them `hemlock apply`. The setting is [`ecdhCurves`](https://istio.io/latest/docs/reference/config/networking/gateway/#ServerTLSSettings) of the Istio `Gateway`. For all gateways at once, use [`meshConfig.tlsDefaults.ecdhCurves`](https://istio.io/latest/docs/reference/config/istio.mesh.v1alpha1/#MeshConfig-TLSConfig-ecdh_curves).
- **Traffic between pods.** Istio has no list of key exchanges for mutual TLS in the mesh. Only the policy [`COMPLIANCE_POLICY=pqc`](https://istio.io/latest/docs/reference/commands/pilot-discovery/#compliance-policy) refuses the older ones. It also limits the gateways to `X25519MLKEM768`, whatever their own setting says.
- **Certificates of the mesh.** Give Istio [your own certificate authority](https://istio.io/latest/docs/tasks/security/cert-management/plugin-ca-cert/) with a P-384 key.
- **Hemlock's own connections.** Port 8443 and calls to databases, directories, mail servers and other servers use only X25519 or P-256 until Blood offers more. Every server that Hemlock calls must accept one of the two, so keep one in `ssl_groups` of PostgreSQL.
- **Tokens.** New realms sign with a 2,048-bit RSA key. For more, add a larger RSA key or an [ML-DSA key](parity/decisions.md#post-quantum-cryptography) to the realm. Check first that every client can verify it.

### Reach other servers

Hemlock calls other servers for identity providers, logout, keys of clients and traces. It trusts the certificate authorities of its image, those of the cluster and your own. The same ones count for mail servers and directories with TLS, and for PostgreSQL with `HEMLOCK_DB_TLS_MODE=verify-server`. The settings start with `HEMLOCK_SPI_CONNECTIONS_HTTP_CLIENT__DEFAULT__`, like the options of Keycloak:

- **Your own certificate authority.** Mount its files with `extraVolumes` and `extraVolumeMounts` of the chart, and set `HEMLOCK_TRUSTSTORE_PATHS` to the files or folders. They can be PEM, or PKCS12 if the name ends with `.p12`, `.pfx` or `.pkcs12`. Nobody can give a password for PKCS12, so make the file with `keytool -importcert -storetype PKCS12 -J-Dkeystore.pkcs12.certProtectionAlgorithm=NONE`. The log names each file that counts, and each one with certificates that don't. Restart Hemlock when the files change, also those of the cluster. `HEMLOCK_DB_TLS_TRUST_STORE_FILE` replaces all of them for the database.
- **Names on certificates.** A certificate must have the name of its server as a subject alternative name. `*.example.org` stands for `a.example.org` and not for `a.b.example.org`. Hemlock can't skip this check, so it doesn't start with `HEMLOCK_TLS_HOSTNAME_VERIFIER=ANY`.
- **A proxy.** Set `https_proxy` and `no_proxy`, or give `PROXY_MAPPINGS` a list such as `.*\.example\.com;http://proxy:3128,.*;NO_PROXY`. For a URL that a user or client chose, the proxy gets a `CONNECT` with the address that Hemlock checked, in place of the name. It must allow that, also for port 80 if your clients use `http`.
- **Private addresses.** Users and clients can make Hemlock call a URL of their choice. Such calls can't reach private networks. If your clients run there, set `ALLOWED_PRIVATE_ADDRESSES` to their addresses, for example `10.20.0.0/16`, and never to more than you need. URLs that an administrator sets, such as those of identity providers and the logout and key addresses of a client, have no such limit, but a redirect to another host does. A server that a client registers itself (`clients-managements/register-node`) may be in a private network, but not on the machine of Hemlock or at a link-local address, unless the setting allows that address. If your cluster uses public addresses for its own services, block them for Hemlock with a network policy.
- **Limits.** Each call ends after 30 seconds (`TOTAL_TIMEOUT_MILLIS`) and takes at most 10 MB.

### Accept only some makers of security keys

A realm can ask security keys for an attestation, or list the models that it accepts. Then the certificate of the maker has to lead to one that you trust, and no image has these. Put the root certificates that the makers publish into the files of `HEMLOCK_TRUSTSTORE_PATHS`. Without them, such a realm accepts only keys that vouch for themselves, and with a list of models none at all.

### Log in with Kerberos

Add a user federation provider of the kind `kerberos`, or turn on `allowKerberosAuthentication` in an LDAP provider. Both also turn on the step `auth-spnego` in the login flows, which asks browsers for a ticket. A browser without one goes on to the next step.

- **The key table.** Export the key of `HTTP/login.example.org@EXAMPLE.ORG` with AES, and mount the file from a Secret at the path that the provider names in `keyTab`. The host is the one in the address of the browser.
- **`krb5.conf`.** Mount it from a ConfigMap and set `HEMLOCK_KRB5_CONFIG` to its path. Without it, Hemlock reads `/etc/krb5.conf` if that exists.
- **A slow server.** `HEMLOCK_KERBEROS_TIMEOUT_MS` limits a password check with the Kerberos server. The default is 10000.

Hemlock reads both files at each login, so a new key counts without a restart. Every replica needs them. Use a gateway or the HTTP port, because tickets of Active Directory are too large for the [HTTPS port](#serve-https-without-a-gateway).

### Read secrets from files

Realm settings can name a secret as `${vault.smtp}` and leave the value in Kubernetes. Create a Secret with one key for each: `main_smtp` is the secret `smtp` of the realm `main`, and an underscore inside a name is doubled. Mount it with `extraVolumes` and `extraVolumeMounts`:

```yaml
extraVolumes:
  - name: vault
    secret: {secretName: hemlock-vault}
extraVolumeMounts:
  - {name: vault, mountPath: /vault, readOnly: true}
```

Then set `HEMLOCK_VAULT=file` and `HEMLOCK_VAULT_DIR=/vault`. Hemlock reads the file at each use, so a changed Secret counts without a restart. A line break at the end of a file is part of the secret. The name of a secret can't start with an underscore, and an empty file counts as a missing one.

For a key store of passwords, set `HEMLOCK_VAULT=keystore`, mount the file read-only at `HEMLOCK_VAULT_FILE` and supply `HEMLOCK_VAULT_PASS` from a Secret. The file is PKCS12, or JCEKS with `HEMLOCK_VAULT_TYPE=JCEKS`. Use a secret key entry, as `keytool -importpass` makes it, not a certificate or private key. Hemlock reads the store again at each use.

## Send logs and metrics

Set `HEMLOCK_FEATURES=opentelemetry-logs,opentelemetry-metrics` to make both exporters available. You can also choose just one. Each stays off until you enable it.

- Set `HEMLOCK_TELEMETRY_LOGS_ENABLED=true` to send the same masked entries that go to the server log. `HEMLOCK_TELEMETRY_LOGS_LEVEL` can narrow that selection. For example, `warn` sends warnings and errors. The default is `all`.
- Set `HEMLOCK_METRICS_ENABLED=true` and `HEMLOCK_TELEMETRY_METRICS_ENABLED=true` to send counters, gauges and histograms. `HEMLOCK_TELEMETRY_METRICS_INTERVAL` sets the time between exports. The default is `60s`.

Use `HEMLOCK_TELEMETRY_ENDPOINT` and `HEMLOCK_TELEMETRY_PROTOCOL` for all signals, including traces. The defaults are `http://localhost:4317` and `grpc`. For HTTP, use `http/protobuf` and usually port 4318. Set `HEMLOCK_TELEMETRY_HEADER_AUTHORIZATION` in a Secret if the collector needs a token.

To change these for one signal, use `HEMLOCK_TELEMETRY_LOGS_ENDPOINT`, `HEMLOCK_TELEMETRY_LOGS_PROTOCOL` and `HEMLOCK_TELEMETRY_LOGS_HEADER_<HEADER>`, or their `HEMLOCK_TELEMETRY_METRICS_` counterparts. If the collector stops, the server continues to answer requests. Check `hemlock_logs_lost_total` and `hemlock_metric_points_lost_total` on the management port for records that could not be queued or delivered.

## Send traces

Set `HEMLOCK_TRACING_ENABLED=true`. That is the only setting that turns traces on: without it, the server refuses to start if any other setting for traces is there, such as an endpoint alone.

`HEMLOCK_TRACING_ENDPOINT` is the URL of the OpenTelemetry collector. It is optional, and the default is `http://localhost:4317`, which fits a collector in the same pod. Hemlock sends spans over gRPC, or over HTTP with `HEMLOCK_TRACING_PROTOCOL=http/protobuf`. For HTTP set the endpoint too, because collectors usually take it on port 4318. A header with a password, such as `HEMLOCK_TRACING_HEADER_AUTHORIZATION`, belongs in the Secret of `extraEnvVarsSecret`.

- Each request has a span with its database calls and its calls to other servers. The spans hold the names of realms and clients and the ids of sessions. They never hold users, addresses, secrets or query strings.
- By default every trace is kept. `HEMLOCK_TRACING_SAMPLER_RATIO=0.1` keeps every tenth.
- A caller can send a `traceparent` header, and then Hemlock continues that trace. The ratio decides by the id of the trace, so whoever chooses the id can choose that a request is kept. With a sampler that starts with `parentbased_`, the header decides outright. If your gateway serves the internet and you keep only a part of the traces, let the gateway remove the header or set its own.
- A slow collector costs spans and never delays a request. `hemlock_spans_lost_total` in the metrics counts the lost ones.

Log lines then have `trace.id` and `span.id`. To add the realm, client and session of the request too, set `HEMLOCK_LOG_MDC_ENABLED=true`. `HEMLOCK_LOG_MDC_KEYS` can also add users and their addresses, which are personal data.

## Scrape metrics

Discover pods using `prometheus.io/*` annotations, or set `metrics.serviceMonitor.enabled=true` with Prometheus Operator. Use the `prometheus` service account in `monitoring` and label the scraper pod `app.kubernetes.io/name: prometheus`. To change the identity, set `metrics.namespace` and `metrics.serviceAccount`.

Follow [Istio's STRICT mTLS scrape configuration](https://istio.io/v1.32/docs/ops/integrations/prometheus/#tls-settings). Scrape each pod IP directly over HTTPS on port 9000 at `/metrics` with Istio-issued client certificates. The `scrape` pod in `deploy/kind/probes.yaml` shows the certificate mounts. Metrics merging is off to prevent a second, plaintext scrape endpoint. Istio rewrites kubelet probes locally and stops its native sidecar after Hemlock exits.

The operator's ServiceMonitor describes Hemlock's HTTP listener. For strict mutual TLS, configure Prometheus to use HTTPS on the wire. [The example scrape class](../deploy/kind/prometheus.yaml) applies only to monitors in Hemlock's namespace and uses certificates from the Prometheus sidecar.

Alert on `hemlock_restarts_total`. It counts how often the server stopped by a fault and was started again inside its container. Kubernetes doesn't count these restarts. The log has an error for each one, and every one is a mistake in Hemlock, so please report it.

Look at `hemlock_connections_closed_total` too. It grows when clients together make a replica keep more than 64 MB of requests and answers that they send or read too slowly, or open more than 8,192 connections. The replica then closes those that stand still, and goes on. If it grows without an attack, add replicas.

### Count logins and other events

Set `HEMLOCK_FEATURES=ldap-metrics` to measure LDAP requests. `keycloak_ldap_requests_seconds` reports counts, total time and a recent maximum by `operation`, `outcome` and `error`. The error label is an exception class, not a message. To stop these measurements, set `HEMLOCK_SPI_USER_STORAGE__LDAP__METRICS_ENABLED=false` or disable metrics. Connection tests in the admin console do not count.

Set `HEMLOCK_EVENT_METRICS_USER_ENABLED=true` to count user events in `keycloak_user_events_total`, as Keycloak does. `HEMLOCK_EVENT_METRICS_USER_TAGS` takes the labels `realm`, `idp` and `clientId`, and `HEMLOCK_EVENT_METRICS_USER_EVENTS` limits the events, for example `login,logout`. Each combination of labels is a series of its own, so add `clientId` only if you have few clients. A replica keeps at most 10,000 series. After that it counts events with a new combination only in `hemlock_user_events_uncounted_total`. If that number grows, take a label away.

Alert on `hemlock_events_lost_total`. It counts events that the database did not take. Their requests failed, and the log names the events.

Alert on `hemlock_logout_notices_lost_total` too. It counts clients that did not hear that a user signed out, because they were down or took longer than 5 seconds. The log names each of them. Their users may still be signed in there until the access token expires.

Failed events are in the log as warnings, from the logger `org.keycloak.events` and with the text of Keycloak. Set `HEMLOCK_SPI_EVENTS_LISTENER__JBOSS_LOGGING__SUCCESS_LEVEL=info` to log the others too.

## Run without a container

CI builds `hemlock-<version>-<triple>.zip` for Linux on amd64 and arm64. They are in the artifacts of each run. A build without a tag has its commit in the version.

The binary is static, so it runs on every distribution.

To build the same file yourself, run `scripts/build-binary.sh <version>` on Linux. It needs `musl-tools`.
