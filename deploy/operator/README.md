# Hemlock operator Helm chart

The operator runs Hemlock servers from `Keycloak` resources, imports realms from `KeycloakRealmImport` resources, and can manage clients from `KeycloakOIDCClient` and `KeycloakSAMLClient` resources. Use the [deployment guide](../../docs/deployment.md#install-the-kubernetes-operator) to install the chart and to create these resources. You need Kubernetes 1.33 or later. Install the chart once per namespace with servers.

Run the commands below in the root of the repository, at the release that you want to install.

## Update the CRDs

Helm installs the CRDs of this chart on the first install only and never updates them. Before each `helm upgrade`, apply them yourself, as someone who can change CRDs in the cluster:

```sh
helm show crds deploy/operator | kubectl apply --server-side --force-conflicts -f -
```

`--force-conflicts` lets `kubectl` take over the fields that Helm owned at installation. Existing resources stay in place. All namespaces share the CRDs, so apply them once per cluster, before you upgrade the first operator.

**Only do this if this chart manages the CRDs.** If you installed with `--skip-crds` because another tool or team manages them, give them the files in `crds/` instead.

The operator needs the CRDs of `Keycloak` and `KeycloakRealmImport`. Without the CRDs for clients, it only leaves client resources alone and says so once in its log. If it can't list them (HTTP 403), its Role is older than the chart.

## Upgrade the operator

Set `IMAGE` to the full Hemlock release image with its digest and `NAMESPACE` to the namespace of the operator. Then upgrade each operator:

```sh
helm upgrade hemlock-operator deploy/operator --namespace "$NAMESPACE" --reuse-values --set-string image="$IMAGE"
```

`--reuse-values` keeps the values of the previous release, except for the image.

## Parameters

| Name | Description | Default |
| --- | --- | --- |
| `image` | Full Hemlock image with its digest. Required. | `""` |
| `bundle` | Render a ClusterServiceVersion for Operator Lifecycle Manager instead of the installation. `scripts/operator-bundle.sh` uses it. | `false` |
