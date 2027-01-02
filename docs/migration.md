# Move from Keycloak

`hemlock migrate` copies the PostgreSQL database of a running Keycloak 26.8.4 into Hemlock's own database, as often as you like until the hostname moves. People stay signed in, because the cookies and tokens that Keycloak gave out also work at Hemlock. For other versions and databases, [move with files](#other-versions-and-databases). Rehearse with test data only. [Hemlock is not ready for production](../README.md#state).

## Keep the settings

Start with the same `KC_*` variables and follow the warnings to rename them. `HEMLOCK_*` takes precedence. Check the result with `hemlock show-config` and `hemlock start --dry-run`. See [Change the settings](deployment.md#change-the-settings).

Change the database address first. `KC_DB_*` and `HEMLOCK_DB_*` both describe the **destination**, also for `import`, `export` and `migrate`. Only `HEMLOCK_MIGRATE_FROM_*` and `--from` select the source. Don't reuse the source schema.

## Copy the database

Give Hemlock an empty database on PostgreSQL 19, or SQLite. It must not be the schema of Keycloak, and the command refuses that. Keycloak's database can have PostgreSQL 14 or later. Create a user there who can only read:

```sql
CREATE ROLE hemlock_reader LOGIN PASSWORD 'choose-one';
GRANT CONNECT ON DATABASE accounts TO hemlock_reader;
GRANT USAGE ON SCHEMA public TO hemlock_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO hemlock_reader;
```

This user can read every secret of Keycloak. After the move, remove it with `DROP OWNED BY hemlock_reader` and `DROP ROLE hemlock_reader`.

Set `HEMLOCK_DB_URL` as for `hemlock start`, and say where Keycloak has its database. Look first, and then copy:

```sh
export HEMLOCK_MIGRATE_FROM_URL_HOST=keycloak-db.internal
export HEMLOCK_MIGRATE_FROM_URL_DATABASE=accounts
export HEMLOCK_MIGRATE_FROM_USERNAME=hemlock_reader
export HEMLOCK_MIGRATE_FROM_PASSWORD_FILE=/etc/hemlock/reader-password
export HEMLOCK_MIGRATE_FROM_TLS_MODE=verify-server
hemlock migrate --dry-run
hemlock migrate
```

`HEMLOCK_MIGRATE_FROM_URL` takes a whole address instead, also the one in `KC_DB_URL`. `--from` takes it on the command line, where others on the machine can see a password. Authorities in `HEMLOCK_TRUSTSTORE_PATHS` also count for this connection. `hemlock migrate --help` lists all settings.

| Option | Effect |
| --- | --- |
| `--dry-run` | Reads and checks everything, writes nothing, and tells what a copy would bring, replace and leave behind |
| `--realm NAME` | Copies only this realm. Repeat it for more |
| `--override` | Also replaces realms that somebody changed in Hemlock, or that did not come from a copy |
| `--skip-sessions` | Leaves sessions out, so everybody signs in again |
| `--skip-events` | Leaves user events and admin events out |

Everything that the command reads is from one moment, and it writes nothing into Keycloak's database. Each realm is one transaction: after an interruption it is there completely or as it was, and the next run finishes the work.

### Copy again

Each run replaces a realm with what Keycloak has now. Hemlock can run meanwhile. It refuses requests in a realm with status 503 while that realm is being replaced.

If somebody has changed a realm in Hemlock since the last copy, the command stops before it changes anything, and names the realm and the reason. Settings, clients, roles, groups, keys, users, credentials and consents count as changes. Signing in does not. Sessions and events that began in Hemlock go away with the next copy.

What was used or ended in Hemlock stays so: sessions, refresh tokens that work once, revoked tokens, one-time codes, recovery codes and links in emails. An account that failed logins have locked stays locked. In everything else, Keycloak wins. Realms that Keycloak no longer has stay in Hemlock, and the command names them.

On one workstation, a first copy of 100,000 users, 100,000 sessions and 1,000,000 events took 50 seconds and 43 MB of memory. Replacing it took 160 seconds. For that time, one transaction stays open in Keycloak's database, and old versions of rows wait for the next vacuum. For realms that take longer than 30 minutes, raise `HEMLOCK_TRANSACTION_SETUP_TIMEOUT`.

### What comes along

- Everything that `kc.sh export` writes: settings, keys, clients and their secrets, roles, groups, flows, identity providers, organizations, and users with their credentials. All ids stay the same.
- Sessions, offline sessions, revoked tokens, locked accounts, events, stored tokens of identity providers, tokens for client registration, invitations, requests for shared resources and workflow steps that wait.
- One-time code devices, roles, groups, consents and linked accounts of LDAP users who are not imported.

### What stays behind

- Logins that are not finished.
- Which links in emails and which one-time codes somebody has already used at Keycloak. They are only in its memory. Such a link works once more until it ends.
- Online sessions, if Keycloak runs without the feature `persistent-user-sessions`.
- Verifiable credentials and requests for shared resources of LDAP users who are not imported, and signals that wait to be sent.
- Themes, extensions, their tables, and users of their user stores. The command names the tables.

## Move a plain installation

1. Copy while Keycloak runs, and start Hemlock under another address to [check it](#check-before-you-move-the-hostname). Copy again whenever you like.
2. Stop Keycloak, so that nobody signs in there any more.
3. Copy once more, with the same settings.
4. Start Hemlock with the hostname, port and path of Keycloak, and move the hostname.

To go back, stop Hemlock and start Keycloak with its own database. What people changed in Hemlock does not go back.

## Move with the operator

### Prepare the two operators

This example uses Keycloak 26.8.4 in `keycloak`. The server resource is `login`. Both namespaces have a PostgreSQL Service `database`, a database `accounts` and a Secret `database` with keys `username` and `password`. Set up **separate** databases and credentials. Use PostgreSQL 19 for Hemlock. Put the password of `hemlock_reader` into a Secret `keycloak-reader`, key `password`, in the namespace that gets the copy.

1. Check which namespaces the Keycloak operator watches. The standard `kubectl apply -k` installation watches its own namespace. The cluster-wide installation and the 26.8.4 Helm chart watch all namespaces. With OLM, check the OperatorGroup. If the operator watches `target`, narrow its scope first or use another cluster with separate contexts. Never let two operators manage one resource.
2. Keep the four shared CRDs. Both operators use `v2beta1` for servers and realm imports and `v2alpha1` for OIDC and SAML clients. Validation differs. Helm can report a conflict on `.spec.versions` without `--skip-crds`. Don't force an update or delete a CRD. Deletion removes its resources across namespaces. Use the [chart's CRD update command](../deploy/operator/README.md#update-the-crds) only after you transfer ownership and check all namespaces.
3. Run Bash with `kubectl`, Helm and `jq` from the repository root. Set `IMAGE` to the full Hemlock image with its digest. In the prepared `target` namespace, install only the operator:

```bash
set -euo pipefail
helm install hemlock-operator deploy/operator -n target --skip-crds --set-string image="$IMAGE"
```

Back up the database. Record the issuer, signing keys and user and client counts. Finish import Jobs. If the operator manages Ingress, disable the source route before you stop the operator:

```bash
kubectl -n keycloak patch kc login --type=merge -p '{"spec":{"ingress":{"enabled":false}}}'
kubectl -n keycloak wait --for=delete ingress/login-ingress --timeout=90s
```

### Copy into another namespace

Run the command as a Job without an API token. Keycloak keeps running.

```bash
copy() { # NAMESPACE DATABASE NAME
  jq -n --arg image "$IMAGE" --arg database "$2" --arg name "$3" '{apiVersion:"batch/v1",kind:"Job",metadata:{name:$name},
    spec:{backoffLimit:0,template:{spec:{automountServiceAccountToken:false,restartPolicy:"Never",containers:[
      {name:"migrate",image:$image,args:["migrate"],env:[
        {name:"HEMLOCK_DB_URL_HOST",value:"database"},
        {name:"HEMLOCK_DB_URL_DATABASE",value:$database},
        ("username","password"|{name:("HEMLOCK_DB_"+ascii_upcase),valueFrom:{secretKeyRef:{name:"database",key:.}}}),
        {name:"HEMLOCK_MIGRATE_FROM_URL_HOST",value:"database.keycloak"},
        {name:"HEMLOCK_MIGRATE_FROM_URL_DATABASE",value:"accounts"},
        {name:"HEMLOCK_MIGRATE_FROM_USERNAME",value:"hemlock_reader"},
        {name:"HEMLOCK_MIGRATE_FROM_PASSWORD",valueFrom:{secretKeyRef:{name:"keycloak-reader",key:"password"}}}]}]}}}}' |
    kubectl -n "$1" create -f -
  kubectl -n "$1" wait --for=condition=Complete "job/$3" --timeout=30m
  kubectl -n "$1" logs "job/$3"
}
copy target accounts copy-1
```

Start Hemlock. Keep the public URL, including scheme, port and path. Keep the resource name and point `spec.db` at the new database. Here the same names resolve inside each namespace. Recreate any TLS and other referenced Secrets. Remove the Keycloak image, build options and pod overrides. Review custom providers and themes separately. Keep the second Ingress off until cutover.

```bash
kubectl -n keycloak get kc login -o json |
  jq '{apiVersion,kind,metadata:{name:.metadata.name},spec} |
    del(.spec.image,.spec.unsupported,.spec.startOptimized) | .spec.ingress.enabled=false' |
  kubectl -n target create -f -
kubectl -n target wait --for=condition=Ready kc/login --timeout=3m
kubectl -n target port-forward service/login-service 18281:8080
```

### Stop Keycloak and copy once more

Stop every replica, and pause other controllers that might restart them. These commands stop reconciliation in the whole scope of the source operator.

```bash
kubectl -n keycloak scale deployment/keycloak-operator --replicas=0
kubectl -n keycloak wait --for=delete pod -l app.kubernetes.io/name=keycloak-operator --timeout=3m
kubectl -n keycloak scale sts/login --replicas=0
kubectl -n keycloak wait --for=delete pod/login-0 --timeout=3m
```

```bash
copy target accounts copy-2
```

Switch the gateway backend to `login-service` in `target`. Never serve both databases behind the same hostname. With operator-managed Ingress, enable the destination route:

```bash
kubectl -n target patch kc login --type=merge -p '{"spec":{"ingress":{"enabled":true}}}'
kubectl -n target wait --for=create ingress/login-ingress --timeout=90s
```

In a rehearsal with one replica and a few users, nobody could sign in for 15 seconds, including this copy.

To go back, stop traffic to Hemlock. Restore the source operator's original replica count and route traffic back after Keycloak is ready. Changes made in Hemlock do not go back. Reconcile those changes before you reopen access.

```bash
kubectl -n target patch kc login --type=merge -p '{"spec":{"ingress":{"enabled":false}}}'
kubectl -n target wait --for=delete ingress/login-ingress --timeout=90s
kubectl -n keycloak scale deployment/keycloak-operator --replicas=1
kubectl -n keycloak wait --for=create pod/login-0 --timeout=3m
kubectl -n keycloak wait --for=condition=Ready pod/login-0 --timeout=3m
kubectl -n keycloak patch kc login --type=merge -p '{"spec":{"ingress":{"enabled":true}}}'
kubectl -n keycloak wait --for=create ingress/login-ingress --timeout=90s
```

### Replace the operator in place

An in-place switch is supported with the steps below. Prefer separate namespaces. In place, every `Keycloak` in the namespace changes operators at once. Hemlock refuses the official Keycloak image. It cannot recognise custom images, which can enter `CrashLoopBackOff`. Review sidecars, volumes, service accounts and environment variables before you restore any pod overrides.

1. Back up the original resource and pod template. Protect these files like Secrets. Keep the source CRDs. Do not delete the `Keycloak` resource. Its dependants include the initial admin Secret.

```bash
umask 077
mkdir -p .tmp
kubectl -n keycloak get sts login -o json | jq '{uid:.metadata.uid,spec:.spec}' >.tmp/saved
kubectl -n keycloak get kc login -o json | jq '.spec' >.tmp/saved-spec
```

2. Create a **new** database `destination`. Run `copy keycloak destination copy-1` while Keycloak runs. Then [stop Keycloak and its operator](#stop-keycloak-and-copy-once-more) and run `copy keycloak destination copy-2`. Check that no controller can start the old server again.
3. Change the database, remove the image override and request adoption. Here only the database name changes. Update the host and Secret references too if necessary.

```bash
kubectl -n keycloak patch kc login --type=merge -p '{
  "metadata":{"annotations":{"operator.keycloak.org/adopt":"true"}},
  "spec":{"image":null,"unsupported":null,"startOptimized":null,"db":{"database":"destination"}}}'
helm install hemlock-operator deploy/operator -n keycloak --skip-crds --set-string image="$IMAGE"
if [[ $(kubectl -n keycloak get pod login-0 --ignore-not-found -o jsonpath='{.spec.containers[0].image}') != "$IMAGE" ]]; then
  kubectl -n keycloak wait --for=delete pod/login-0 --timeout=3m
fi
kubectl -n keycloak wait --for=create pod/login-0 --timeout=3m
kubectl -n keycloak wait --for=condition=Ready pod/login-0 --timeout=3m
kubectl -n keycloak wait --for=condition=Ready kc/login --timeout=3m
```

4. Check the new pod image and the database. Repeat the checks above. Hemlock removes the annotation after takeover. It keeps the existing admin Secret. If ownership or immutable fields differ, read `HasErrors.message` and use separate namespaces. For a failed pod, check `kubectl -n keycloak logs login-0 --previous`.

In a Kind rehearsal with one replica and a few users, no server was ready for 17 seconds, including the last copy. The way back took 45 seconds. Allow extra time for larger realms, image pulls and routing changes.

To go back, stop traffic. Restore the original pod template as well as the server settings. Otherwise Hemlock's security context can remain on the StatefulSet.

```bash
kubectl -n keycloak scale deployment/hemlock-operator --replicas=0
kubectl -n keycloak wait --for=delete pod -l app=hemlock-operator --timeout=3m
kubectl -n keycloak scale sts/login --replicas=0
kubectl -n keycloak wait --for=delete pod/login-0 --timeout=3m
kubectl -n keycloak patch kc login --type=json --patch-file <(jq -c '[{op:"replace",path:"/spec",value:.}]' .tmp/saved-spec)
kubectl -n keycloak patch sts login --type=json --patch-file <(jq -c '[
  {op:"test",path:"/metadata/uid",value:.uid},
  {op:"replace",path:"/spec/template",value:.spec.template}]' .tmp/saved)
kubectl -n keycloak scale deployment/keycloak-operator --replicas=1
kubectl -n keycloak wait --for=create pod/login-0 --timeout=3m
kubectl -n keycloak wait --for=condition=Ready pod/login-0 --timeout=3m
```

## Check before you move the hostname

- Compare discovery `issuer` and JWKS for each realm.
- Test administrator access, password and OTP login, public and confidential clients, group and role claims, organisations and identity providers. Compare user and client counts.
- Use the old administrator credentials. The new `login-initial-admin` Secret does not reset them.
- Check client resources separately before you recreate them. Neither a copy nor realm files transfer Kubernetes resources or their Secrets.

## Other versions and databases

`kc.sh export` and `hemlock import` move realms from older versions, and from databases other than PostgreSQL. Files have no sessions, events, workflow state or revoked tokens, so everybody signs in again. You can also upgrade Keycloak to 26.8.4 first.

Stop all Keycloak servers that use the database. With the source database settings, run `kc.sh export --dir export --users different_files --users-per-file 1000` under `umask 077`. Transfer the directory securely. With `HEMLOCK_DB_URL` set to the empty destination, run `hemlock import --dir export` before `hemlock start`. See [backups and restores](deployment.md#bring-your-realms-from-keycloak) for import options.

In a cluster, use temporary pods with no API token, and restrict access to them and their logs. The export contains password hashes, client secrets and private keys. Add any required certificates or mounted configuration to the source pod. The pods expire after an hour, and the loop accepts simple file names only.

```bash
kubectl -n keycloak get sts login -o json | jq '{
  apiVersion:"v1",kind:"Pod",metadata:{name:"out"},
  spec:{automountServiceAccountToken:false,restartPolicy:"Never",containers:[
    (.spec.template.spec.containers[0] | {name:"out",image,
     env:[.env[]|select(.name|startswith("KC_DB"))],command:["/bin/bash","-c","sleep 3600"]})]}
}' | kubectl -n keycloak create -f -
kubectl -n keycloak wait --for=condition=Ready pod/out --timeout=3m
kubectl -n keycloak exec out -- bash -ec 'umask 077; mkdir /tmp/export; /opt/keycloak/bin/kc.sh export --dir /tmp/export --users different_files --users-per-file 1000'
```

```bash
kubectl -n target run in --restart=Never --image="$IMAGE" --dry-run=client -o json --command -- sleep 3600 |
  jq '.spec.automountServiceAccountToken=false | .spec.containers[0].env=[
    {name:"HEMLOCK_DB_URL_HOST",value:"database"},
    {name:"HEMLOCK_DB_URL_DATABASE",value:"accounts"},
    ("username","password"|{name:("HEMLOCK_DB_"+ascii_upcase),valueFrom:{secretKeyRef:{name:"database",key:.}}})]' |
  kubectl -n target create -f -
kubectl -n target wait --for=condition=Ready pod/in --timeout=3m
kubectl -n target exec in -- mkdir -m 700 /tmp/export
files=$(kubectl -n keycloak exec out -- bash -c 'cd /tmp/export && printf "%s\n" *.json')
while IFS= read -r file; do
  [[ $file =~ ^[a-zA-Z0-9_.-]+\.json$ ]] || exit 1
  kubectl -n keycloak exec out -- cat "/tmp/export/$file" |
    kubectl -n target exec -i in -- sh -ec 'umask 077; cat > "/tmp/export/$1"' sh "$file"
done <<< "$files"
kubectl -n target exec in -- hemlock import --dir /tmp/export
```

Check the log for every realm and user file, and delete the pods:

```bash
kubectl -n keycloak delete pod/out
kubectl -n target delete pod/in
```

To start with new administrators instead, export only application realms with `--realm` and [set up the first administrator](deployment.md#create-the-first-administrator). For a small new realm, you can also [create a `KeycloakRealmImport`](deployment.md#install-the-kubernetes-operator) after the server starts. Use Secret placeholders, and wait for `Done`. It skips existing realms. Don't put a full export in a resource: it can exceed the cluster size limit (about 1 MB) and expose secrets.
