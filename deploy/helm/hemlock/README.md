# Hemlock Helm chart

Use the [deployment guide](../../../docs/deployment.md) to install the chart. You need Kubernetes 1.33 or later, Istio with native sidecars, and an existing database Secret. This chart has no chart dependencies and creates no database or volumes.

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

### Hemlock parameters

The Secret must contain the complete PostgreSQL connection URL. The chart rejects `HEMLOCK_` variables in `extraEnvVars`. Explicit server settings take precedence over environment imports.

| Name | Description | Default |
| --- | --- | --- |
| `image.registry` | Image registry. | `ghcr.io` |
| `image.repository` | Image repository. | `bunkerlab-net/hemlock` |
| `image.tag` | Image tag. | `local` |
| `image.digest` | SHA-256 digest instead of a tag. | `""` |
| `image.pullPolicy` | Image pull policy. | `IfNotPresent` |
| `image.pullSecrets` | Registry Secret names. | `[]` |
| `database.existingSecret` | Database Secret in the release namespace. | `hemlock-db` |
| `database.existingSecretKey` | Key containing the database URL. | `url` |
| `database.readTimeoutMs` | PostgreSQL reply timeout in milliseconds. | `10000` |
| `shutdown.delayMs` | Delay before closing the public listener in milliseconds. | `5000` |
| `shutdown.drainMs` | Request drain limit in milliseconds. | `20000` |
| `logFormat` | `ecs` or `pretty`. | `ecs` |
| `logLevel` | Minimum log severity. | `info` |
| `extraEnvVars` | Additional container environment variables. | `[]` |
| `extraEnvVarsCM` | ConfigMap to import environment variables from. | `""` |
| `extraEnvVarsSecret` | Secret to import environment variables from. | `""` |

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
| `resources.requests.memory` | Memory request. | `64Mi` |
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
