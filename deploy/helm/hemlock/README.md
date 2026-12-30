# Hemlock Helm chart

Use the [deployment guide](../../../docs/deployment.md) to install the chart. You need Kubernetes 1.33 or later, Istio with native sidecars, and a PostgreSQL 19 database: either an existing one, or the optional subchart. Hemlock itself uses no volumes.

## Parameters

### Global parameters

| Name | Description | Default |
| --- | --- | --- |
| `global.imageRegistry` | Override the image registry. | `""` |
| `global.imagePullSecrets` | Additional registry Secret names. | `[]` |

### Common parameters

| Name | Description | Default |
| --- | --- | --- |
| `nameOverride` | Replace the chart name in resource names. | `""` |
| `fullnameOverride` | Replace the full resource name. | `""` |
| `commonLabels` | Labels for managed resources. | `{}` |
| `commonAnnotations` | Annotations for managed resources. | `{}` |
| `clusterDomain` | Kubernetes service DNS suffix. | `cluster.local` |
| `extraDeploy` | Additional Kubernetes objects. Helm evaluates templates in these objects. | `[]` |

### PostgreSQL subchart parameters

With `postgresql.enabled`, the release installs PostgreSQL 19 from the [groundhog2k chart](https://github.com/groundhog2k/helm-charts/tree/master/charts/postgres), and accepts all of its values. It is one server without a replica, so a node failure stops Hemlock until the database pod runs again. For high availability, use an external database.

Hemlock's pods are the only ones that may connect. Traffic to the database isn't encrypted.

Empty passwords are generated once and stored in the Secret. Helm keeps this Secret after an uninstall, like the volume that has the same password. To remove all data, delete both. Tools that render the chart without access to the cluster, such as Argo CD, generate a new password each time, so set the passwords there, or create the Secret yourself and set `postgresql.auth.createSecret=false`.

| Name | Description | Default |
| --- | --- | --- |
| `postgresql.enabled` | Install PostgreSQL with this release. | `false` |
| `postgresql.auth.createSecret` | Create the credentials Secret. When false, it must exist with the five keys below and `url`. | `true` |
| `postgresql.auth.postgresPassword` | Superuser password. | `""` |
| `postgresql.auth.username` | Database user for Hemlock. | `hemlock` |
| `postgresql.auth.password` | Password for that user. | `""` |
| `postgresql.auth.database` | Database name. | `hemlock` |
| `postgresql.settings.existingSecret` | Credentials Secret. | `hemlock-postgresql` |
| `postgresql.settings.superuser.secretKey` | Key of the superuser name. | `POSTGRES_USER` |
| `postgresql.settings.superuserPassword.secretKey` | Key of the superuser password. | `POSTGRES_PASSWORD` |
| `postgresql.userDatabase.existingSecret` | The same Secret. | `hemlock-postgresql` |
| `postgresql.userDatabase.name.secretKey` | Key of the database name. | `POSTGRES_DB` |
| `postgresql.userDatabase.user.secretKey` | Key of the user name. | `USERDB_USER` |
| `postgresql.userDatabase.password.secretKey` | Key of the user's password. | `USERDB_PASSWORD` |
| `postgresql.image.repository` | Database image. | `postgres` |
| `postgresql.image.tag` | Database version. | `19-alpine@sha256:6b82e2d3451fb17269ec8993e3aaad8e02f8d729c8c207a0a3cb83a3e938b6b8` |
| `postgresql.podSecurityContext.fsGroup` | Group of the volume. 70 is `postgres` in the Alpine image. | `70` |
| `postgresql.podSecurityContext.supplementalGroups` | Further groups of the database pod. | `[70]` |
| `postgresql.securityContext.runAsUser` | Numeric user ID of `postgres`. | `70` |
| `postgresql.securityContext.runAsGroup` | Numeric group ID of `postgres`. | `70` |
| `postgresql.podLabels` | Labels for the database pod. | `{sidecar.istio.io/inject: "false"}` |
| `postgresql.storage.requestedSize` | Volume size. | `8Gi` |

### Hemlock parameters

The Secret must contain the complete PostgreSQL connection URL. The chart rejects `HEMLOCK_` variables in `extraEnvVars`. Put [other settings](../../../docs/deployment.md#change-the-settings) in a ConfigMap and name it in `extraEnvVarsCM`. Explicit server settings take precedence over environment imports.

| Name | Description | Default |
| --- | --- | --- |
| `image.registry` | Image registry. | `ghcr.io` |
| `image.repository` | Image repository. | `bunkerlab-net/hemlock` |
| `image.tag` | Image tag. | `local` |
| `image.digest` | SHA-256 digest instead of a tag. | `""` |
| `image.pullPolicy` | Image pull policy. | `IfNotPresent` |
| `image.pullSecrets` | Registry Secret names. | `[]` |
| `hostname` | Public host name or base URL. If empty, use the scheme and host of the gateway. | `""` |
| `database.existingSecret` | Database Secret in the release namespace. Ignored when `postgresql.enabled` is true. | `hemlock-db` |
| `database.existingSecretKey` | Key containing the database URL. | `url` |
| `database.readTimeoutMs` | PostgreSQL reply timeout in milliseconds. | `10000` |
| `shutdown.delayMs` | Delay before closing the public listener in milliseconds. | `5000` |
| `shutdown.drainMs` | Request drain limit in milliseconds. | `20000` |
| `logFormat` | `ecs` or `pretty`. | `ecs` |
| `logLevel` | Minimum log severity. | `info` |
| `extraEnvVars` | Additional container environment variables. | `[]` |
| `extraEnvVarsCM` | ConfigMap to import environment variables from. | `""` |
| `extraEnvVarsSecret` | Secret to import environment variables from. | `""` |
| `extraVolumes` | Additional volumes, for a [vault](../../../docs/deployment.md#read-secrets-from-files) or [certificates](../../../docs/deployment.md#reach-other-servers). | `[]` |
| `extraVolumeMounts` | Where to mount those volumes. | `[]` |

### Deployment parameters

Kubernetes allows the shutdown delay, the drain limit, 15 seconds for server cleanup, and 10 seconds for the sidecar. Custom probes take precedence over the standard probes, even when the standard probes are disabled. Disable a security context only if an admission policy supplies equivalent settings.

| Name | Description | Default |
| --- | --- | --- |
| `replicaCount` | Fixed replica count when autoscaling is disabled. | `3` |
| `containerPorts.http` | Public HTTP listener port. | `8080` |
| `containerPorts.management` | Management listener port. | `9000` |
| `startupProbe.enabled` | Enable the startup probe. | `true` |
| `startupProbe.initialDelaySeconds` | Delay before the first startup check. | `0` |
| `startupProbe.periodSeconds` | Startup check interval. | `2` |
| `startupProbe.timeoutSeconds` | Startup check timeout. | `1` |
| `startupProbe.failureThreshold` | Startup failures before restart. | `60` |
| `customStartupProbe` | Replace the startup probe. | `{}` |
| `readinessProbe.enabled` | Enable the readiness probe. | `true` |
| `readinessProbe.initialDelaySeconds` | Delay before the first readiness check. | `0` |
| `readinessProbe.periodSeconds` | Readiness check interval. | `2` |
| `readinessProbe.timeoutSeconds` | Readiness check timeout. | `1` |
| `readinessProbe.failureThreshold` | Failures before removal from endpoints. | `1` |
| `customReadinessProbe` | Replace the readiness probe. | `{}` |
| `livenessProbe.enabled` | Enable the liveness probe. | `true` |
| `livenessProbe.initialDelaySeconds` | Delay before the first liveness check. | `0` |
| `livenessProbe.periodSeconds` | Liveness check interval. | `5` |
| `livenessProbe.timeoutSeconds` | Liveness check timeout. | `1` |
| `livenessProbe.failureThreshold` | Liveness failures before restart. | `3` |
| `customLivenessProbe` | Replace the liveness probe. | `{}` |
| `podSecurityContext.enabled` | Apply pod security settings. | `true` |
| `podSecurityContext.seccompProfile.type` | Pod seccomp profile. | `RuntimeDefault` |
| `containerSecurityContext.enabled` | Apply container security settings. | `true` |
| `containerSecurityContext.runAsNonRoot` | Require a non-root user. | `true` |
| `containerSecurityContext.runAsUser` | Numeric user ID. | `65532` |
| `containerSecurityContext.runAsGroup` | Numeric group ID. | `65532` |
| `containerSecurityContext.readOnlyRootFilesystem` | Make the root filesystem read-only. | `true` |
| `containerSecurityContext.allowPrivilegeEscalation` | Allow privilege escalation. | `false` |
| `containerSecurityContext.capabilities.drop` | Linux capabilities to remove. | `[ALL]` |
| `containerSecurityContext.seccompProfile.type` | Container seccomp profile. | `RuntimeDefault` |
| `resources.requests.cpu` | CPU request. | `100m` |
| `resources.requests.memory` | Memory request. | `128Mi` |
| `resources.limits.cpu` | CPU limit. | `1` |
| `resources.limits.memory` | Memory limit. | `256Mi` |
| `podAffinityPreset` | Pod affinity: `soft`, `hard`, or empty. | `""` |
| `podAntiAffinityPreset` | Pod anti-affinity: `soft` or empty. | `soft` |
| `nodeAffinityPreset.type` | Node affinity: `soft`, `hard`, or empty. | `""` |
| `nodeAffinityPreset.key` | Node label key. | `""` |
| `nodeAffinityPreset.values` | Accepted node label values. | `[]` |
| `topologySpreadConstraints` | Spread rules. Select release pods unless a selector is provided. | `[{maxSkew: 1, topologyKey: kubernetes.io/hostname, whenUnsatisfiable: ScheduleAnyway}]` |
| `updateStrategy.type` | PostgreSQL deployment strategy. | `RollingUpdate` |
| `updateStrategy.rollingUpdate.maxUnavailable` | Replicas unavailable during an update. | `0` |
| `updateStrategy.rollingUpdate.maxSurge` | Extra replicas during an update. | `1` |
| `pdb.create` | Create a disruption budget. | `true` |
| `pdb.maxUnavailable` | Maximum voluntary disruptions. | `1` |
| `autoscaling.enabled` | Enable CPU-based autoscaling for PostgreSQL. | `true` |
| `autoscaling.minReplicas` | Minimum replica count. | `3` |
| `autoscaling.maxReplicas` | Maximum replica count. | `9` |
| `autoscaling.targetCPU` | Target CPU utilisation percentage. | `70` |
| `serviceAccount.create` | Create a service account. | `true` |
| `serviceAccount.name` | Account name. If empty, use the generated name or `default` when creation is off. | `""` |
| `serviceAccount.annotations` | Additional service account annotations. | `{}` |

### Networking parameters

| Name | Description | Default |
| --- | --- | --- |
| `service.type` | Internal public service type. | `ClusterIP` |
| `service.ports.http` | Public service port. | `8080` |
| `service.annotations` | Additional public service annotations. | `{}` |
| `gateway.host` | Ingress hostname. | `hemlock.localhost` |
| `gateway.namespace` | Ingress gateway namespace. | `istio-system` |
| `gateway.serviceAccount` | Ingress gateway service account. | `istio-ingressgateway-service-account` |
| `gateway.tls.enabled` | Terminate TLS at the gateway and redirect HTTP to HTTPS. | `false` |
| `gateway.tls.credentialName` | TLS Secret in the ingress gateway namespace. | `""` |
| `gateway.tls.clientCertificate` | Ask for a client certificate and pass the gateway's XFCC header to Hemlock. Configure [certificate forwarding](../../../docs/deployment.md#let-users-log-in-with-a-certificate) on the gateway first. | `false` |
| `gateway.tls.ecdhCurves` | The only key exchanges that the gateway accepts, such as `X25519MLKEM768` and `P-384`. If empty, use the defaults of Istio. | `[]` |
| `networkPolicy.enabled` | Enforce network ingress restrictions in addition to Istio policies. | `true` |
| `networkPolicy.gatewayPodSelector` | Pod labels for the gateway and ingress policy. | `{istio: ingressgateway}` |
| `networkPolicy.prometheusPodSelector` | Prometheus pod labels. | `{app.kubernetes.io/name: prometheus}` |

### Metrics parameters

The default discovery mechanism uses pod annotations. For a ServiceMonitor, mount Istio-issued certificates in Prometheus and configure the operator to allow file references. Istio certificates identify workloads by SPIFFE URI rather than DNS name. The default TLS settings skip server identity verification.

| Name | Description | Default |
| --- | --- | --- |
| `metrics.namespace` | Scraper namespace. | `monitoring` |
| `metrics.serviceAccount` | Scraper service account. | `prometheus` |
| `metrics.serviceMonitor.enabled` | Use a ServiceMonitor instead of pod annotations. | `false` |
| `metrics.serviceMonitor.labels` | Additional ServiceMonitor labels. | `{}` |
| `metrics.serviceMonitor.interval` | Scrape interval. | `30s` |
| `metrics.serviceMonitor.scrapeTimeout` | Scrape timeout. | `10s` |
| `metrics.serviceMonitor.tlsConfig.caFile` | Mesh certificate authority file. | `/etc/prom-certs/root-cert.pem` |
| `metrics.serviceMonitor.tlsConfig.certFile` | Scraper certificate chain. | `/etc/prom-certs/cert-chain.pem` |
| `metrics.serviceMonitor.tlsConfig.keyFile` | Scraper private key file. | `/etc/prom-certs/key.pem` |
| `metrics.serviceMonitor.tlsConfig.insecureSkipVerify` | Skip DNS verification for SPIFFE identities. | `true` |
