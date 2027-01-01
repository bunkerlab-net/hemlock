# Move from Keycloak

Use a separate namespace and an empty database. Keep the old database for rollback. Hemlock reads Keycloak realm files, not Keycloak tables. Rehearse with test data only. [Hemlock is not ready for production](../README.md#state).

## Prepare the two operators

This example uses Keycloak 26.8.4 in `keycloak`. The server resource is `login`. Both namespaces have a PostgreSQL Service `database`, a database `accounts` and a Secret `database` with keys `username` and `password`. Set up **separate** databases and credentials. Use PostgreSQL 19 for Hemlock. Check that no database URL points back to the source.

1. Check which namespaces the Keycloak operator watches. The standard `kubectl apply -k` installation watches its own namespace. The cluster-wide installation and the 26.8.4 Helm chart watch all namespaces. With OLM, check the OperatorGroup. If the operator watches `target`, narrow its scope first or use another cluster with separate contexts. Never let two operators manage one resource.
2. Keep the four shared CRDs. Both operators use `v2beta1` for servers and realm imports and `v2alpha1` for OIDC and SAML clients. Validation differs. Helm can report a conflict on `.spec.versions` without `--skip-crds`. Don't force an update or delete a CRD. Deletion removes its resources across namespaces. Use the [chart's CRD update command](../deploy/operator/README.md#update-the-crds) only after you transfer ownership and check all namespaces.
3. Run Bash with `kubectl`, Helm and `jq` from the repository root. Set `IMAGE` to the full Hemlock image with its digest. In the prepared `target` namespace, install only the operator:

```bash
set -euo pipefail
helm install hemlock-operator deploy/operator -n target --skip-crds --set-string image="$IMAGE"
```

Back up the database. Record the issuer, signing keys and user and client counts. Finish import Jobs. Freeze writes before the final copy. If the operator manages Ingress, disable the source route before you stop the operator:

```bash
kubectl -n keycloak patch kc login --type=merge -p '{"spec":{"ingress":{"enabled":false}}}'
kubectl -n keycloak wait --for=delete ingress/login-ingress --timeout=90s
```

## Get the data across

For a consistent file export, stop all Keycloak servers that use the database. Pause other controllers that might restart them. These commands stop reconciliation in the whole source operator's scope.

```bash
kubectl -n keycloak scale deployment/keycloak-operator --replicas=0
kubectl -n keycloak wait --for=delete pod -l app.kubernetes.io/name=keycloak-operator --timeout=3m
kubectl -n keycloak scale sts/login --replicas=0
kubectl -n keycloak wait --for=delete pod/login-0 --timeout=3m
```

This example has one replica. Wait for every replica to stop. Use temporary pods with no API token. Restrict access to the pods and their logs. The export contains password hashes, client secrets and private keys. The source pod copies only the image and database settings. Add any required certificates or mounted configuration before you run it.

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

Stream the files through `kubectl` without a local copy. The pods expire after an hour. Allow more time for large databases. This loop accepts simple file names only.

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

Check the log for every realm and user file. Import replaces existing realms by default. With `master`, use the old administrator credentials. The new `login-initial-admin` Secret does not reset them. To start with new administrators instead, export only application realms with `--realm` and [set up the first administrator](deployment.md#create-the-first-administrator).

For a small new realm, you can instead [create a `KeycloakRealmImport`](deployment.md#install-the-kubernetes-operator) after the server starts. Use Secret placeholders. Wait for `Done`. It skips existing realms. Don't put a full export in a resource. The object can exceed the cluster size limit (about 1 MB) and expose secrets.

### Without an operator

Stop the source servers. With the source database settings, run `kc.sh export --dir export --users different_files --users-per-file 1000` under `umask 077`. Transfer the directory securely. With `HEMLOCK_DB_URL` set to the empty destination, run `hemlock import --dir export` before `hemlock start`. See [backups and restores](deployment.md#bring-your-realms-from-keycloak) for import options.

## Start Hemlock

Keep the public URL, including scheme, port and path. Keep the resource name and point `spec.db` at the new database. Here the same names resolve inside each namespace. Recreate any TLS and other referenced Secrets. Remove the Keycloak image, build options and pod overrides. Review custom providers and themes separately. Keep the second Ingress off until cutover.

```bash
kubectl -n keycloak get kc login -o json |
  jq '{apiVersion,kind,metadata:{name:.metadata.name},spec} |
    del(.spec.image,.spec.unsupported,.spec.startOptimized) | .spec.ingress.enabled=false' |
  kubectl -n target create -f -
kubectl -n target wait --for=condition=Ready kc/login --timeout=3m
kubectl -n target port-forward service/login-service 18281:8080
```

## Check before you move the hostname

- Compare discovery `issuer` and JWKS for each realm. Verify a source access token with the destination keys. A signature does not prove the session still exists.
- Test administrator access, password and OTP login, public and confidential clients, group and role claims, organisations and identity providers. Compare user and client counts and a fresh configuration export.
- Expect users to sign in again. File export leaves out online and offline sessions, user and admin events, workflow state and revoked tokens. Old refresh tokens cannot restore those sessions. Account for unexpired signed tokens before you switch.
- Check client resources separately before you recreate them. Realm files don't transfer Kubernetes resources or their Secrets.

Delete the temporary pods and any extra copies after you check the import:

```bash
kubectl -n keycloak delete pod/out
kubectl -n target delete pod/in
```

## Move the hostname or go back

Switch the gateway backend to `login-service` in `target`. Keep the public URL unchanged. Never serve both databases behind the same hostname.

With operator-managed Ingress, enable the destination route after the checks:

```bash
kubectl -n target patch kc login --type=merge -p '{"spec":{"ingress":{"enabled":true}}}'
kubectl -n target wait --for=create ingress/login-ingress --timeout=90s
```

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

## Replace the operator in place

An in-place switch is supported with the steps below. Prefer separate namespaces. In place, every `Keycloak` in the namespace changes operators at once. Hemlock refuses the official Keycloak image. It cannot recognise custom images, which can enter `CrashLoopBackOff`. Review sidecars, volumes, service accounts and environment variables before you restore any pod overrides.

1. Back up the original resource and pod template. Protect these files like Secrets. Keep the source CRDs. Do not delete the `Keycloak` resource. Its dependants include the initial admin Secret.

```bash
umask 077
mkdir -p .tmp
kubectl -n keycloak get sts login -o json | jq '{uid:.metadata.uid,spec:.spec}' >.tmp/saved
kubectl -n keycloak get kc login -o json | jq '.spec' >.tmp/saved-spec
```

2. Copy the data into a **new** database. In the file procedure, use `keycloak` instead of `target` for the import pod and `destination` instead of `accounts`. Keep the old server and its operator stopped. If you prepared the database separately, stop the old operator before the next command. Check that no controller can start it again.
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

In a one-replica Kind rehearsal with the data already copied, no pod was ready for 3 seconds. The reverse switch took 45 seconds without a ready pod. Allow extra time for the data transfer, image pulls and routing changes.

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
