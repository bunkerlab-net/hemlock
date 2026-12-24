# Kubernetes operator

Group `k8s.keycloak.org`. The names of custom resources, fields, labels and conditions must not change, because users have these resources in their clusters.

## Custom resources

| ID | Kind | Version | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| OPER-CRD-01 | `Keycloak` | `v2beta1`, stored; `v2alpha1`, served with a deprecation warning | Runs a server | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/Keycloak.java` | default | surgeon | missing |
| OPER-CRD-02 | `KeycloakRealmImport` | `v2beta1`, stored; `v2alpha1`, served with a deprecation warning | Imports one realm with a job | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/realmimport/KeycloakRealmImport.java` | default | surgeon | missing |
| OPER-CRD-03 | `KeycloakOIDCClient` | `v2alpha1` | Creates an OIDC client through the admin API v2 | `operator/src/main/java/org/keycloak/operator/crds/v2alpha1/client/KeycloakOIDCClient.java` | experimental | surgeon | missing |
| OPER-CRD-04 | `KeycloakSAMLClient` | `v2alpha1` | Creates a SAML client through the admin API v2 | `operator/src/main/java/org/keycloak/operator/crds/v2alpha1/client/KeycloakSAMLClient.java` | experimental | surgeon | missing |

## Keycloak resource fields

| ID | Field of `spec` | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OPER-SPEC-01 | `instances` | Number of replicas; also the scale subresource | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakSpec.java` | default | surgeon | missing |
| OPER-SPEC-02 | `image`, `startOptimized`, `imagePullSecrets` | Server image | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakSpec.java` | default | surgeon | missing |
| OPER-SPEC-03 | `additionalOptions` | Any server option, as a value or from a secret | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakSpec.java`, `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/ValueOrSecret.java` | default | surgeon | missing |
| OPER-SPEC-04 | `env` | Environment variables | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakSpec.java` | default | surgeon | missing |
| OPER-SPEC-05 | `http` | `tlsSecret`, `httpEnabled`, ports of the pod and the service, `serviceName` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/HttpSpec.java` | default | surgeon | missing |
| OPER-SPEC-06 | `httpManagement` | `port` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/HttpManagementSpec.java` | default | surgeon | missing |
| OPER-SPEC-07 | `ingress` | `enabled`, `className`, `tlsSecret`, `annotations`, `labels` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/IngressSpec.java` | default | surgeon | missing |
| OPER-SPEC-08 | `hostname` | `hostname`, `admin`, `adminUrl`, `strict`, `strictBackchannel`, `backchannelDynamic` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/HostnameSpec.java` | default | surgeon | missing |
| OPER-SPEC-09 | `features` | `enabled`, `disabled` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/FeatureSpec.java` | default | surgeon | missing |
| OPER-SPEC-10 | `db` | `vendor`, `usernameSecret`, `passwordSecret`, `host`, `port`, `database`, `url`, `schema`, pool sizes | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/DatabaseSpec.java` | default | surgeon | missing |
| OPER-SPEC-11 | `transaction` | `xaEnabled` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/TransactionsSpec.java` | default | surgeon | missing |
| OPER-SPEC-12 | `cache` | `configMapFile` with an Infinispan configuration | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/CacheSpec.java` | default | surgeon | missing |
| OPER-SPEC-13 | `truststores` | Certificates from secrets and config maps | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/Truststore.java` | default | surgeon | missing |
| OPER-SPEC-14 | `proxy` | `headers` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/ProxySpec.java` | default | surgeon | missing |
| OPER-SPEC-15 | `bootstrapAdmin` | Secrets for the first user or service | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/BootstrapAdminSpec.java` | default | surgeon | missing |
| OPER-SPEC-16 | `admin` | Client certificate for calls to the admin API | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/AdminSpec.java` | default | surgeon | missing |
| OPER-SPEC-17 | `resources` | CPU and memory | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakSpec.java` | default | surgeon | missing |
| OPER-SPEC-18 | `scheduling` | `affinity`, `tolerations`, `topologySpreadConstraints`, `priorityClassName` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/SchedulingSpec.java` | default | surgeon | missing |
| OPER-SPEC-19 | `startupProbe`, `readinessProbe`, `livenessProbe` | `periodSeconds`, `failureThreshold` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/ProbeSpec.java` | default | surgeon | missing |
| OPER-SPEC-20 | `networkPolicy` | `enabled` and rules for each port | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/NetworkPolicySpec.java` | default | surgeon | missing |
| OPER-SPEC-21 | `serviceMonitor` | `enabled`, `interval`, `scrapeTimeout`, `annotations`, `labels` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/ServiceMonitorSpec.java` | default | surgeon | missing |
| OPER-SPEC-22 | `tracing`, `telemetry` | OpenTelemetry endpoint, protocol, sampler, resource attributes | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/TracingSpec.java`, `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/TelemetrySpec.java` | default | surgeon | missing |
| OPER-SPEC-23 | `import` | Scheduling of import jobs | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/ImportSpec.java` | default | surgeon | missing |
| OPER-SPEC-24 | `update` | `strategy` `RecreateOnImageChange`, `Auto` or `Explicit`; `revision` | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/UpdateSpec.java` | default | surgeon | missing |
| OPER-SPEC-25 | `automountServiceAccountToken` | Token mount in the pod | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakSpec.java` | default | surgeon | missing |
| OPER-SPEC-26 | `unsupported` | `podTemplate` that is merged into the pod | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/spec/UnsupportedSpec.java` | default | surgeon | missing |

## Objects and behaviour

| ID | Object | Does | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|
| OPER-CTL-01 | Stateful set | Runs the server with probes, mounts, options and a rolling or full restart | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakDeploymentDependentResource.java`, `operator/src/main/java/org/keycloak/operator/controllers/KeycloakDistConfigurator.java` | default | surgeon | missing |
| OPER-CTL-02 | Service and discovery service | `{name}-service` and headless `{name}-discovery` | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakServiceDependentResource.java`, `operator/src/main/java/org/keycloak/operator/controllers/KeycloakDiscoveryServiceDependentResource.java` | default | surgeon | missing |
| OPER-CTL-03 | Ingress | `{name}-ingress` | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakIngressDependentResource.java` | default | surgeon | missing |
| OPER-CTL-04 | Network policy | `{name}-network-policy` | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakNetworkPolicyDependentResource.java` | default | surgeon | missing |
| OPER-CTL-05 | Service monitor | Made if the Prometheus operator is there | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakServiceMonitorDependentResource.java` | default | surgeon | missing |
| OPER-CTL-06 | Admin secret | Random first administrator | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakAdminSecretDependentResource.java` | default | surgeon | missing |
| OPER-CTL-07 | Update job | Asks both versions if a rolling update is safe | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakUpdateJobDependentResource.java`, `operator/src/main/java/org/keycloak/operator/update/impl/AutoUpdateLogic.java` | default | surgeon | missing |
| OPER-CTL-08 | Import job and secret | Runs the import with placeholders from secrets | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakRealmImportJobDependentResource.java`, `operator/src/main/java/org/keycloak/operator/controllers/KeycloakRealmImportSecretDependentResource.java` | default | surgeon | missing |
| OPER-CTL-09 | Client controllers | Keep clients equal to the custom resource | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakOIDCClientController.java`, `operator/src/main/java/org/keycloak/operator/controllers/KeycloakSAMLClientController.java` | experimental | surgeon | missing |
| OPER-CTL-10 | Watched secrets | A changed secret or config map restarts the server | `operator/src/main/java/org/keycloak/operator/controllers/WatchedResources.java` | default | surgeon | missing |
| OPER-CTL-11 | Status | Conditions `Ready`, `HasErrors`, `RollingUpdate`, `RecreateUpdateUsed`; `Done`, `Started`; replica count and selector | `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakStatusAggregator.java`, `operator/src/main/java/org/keycloak/operator/crds/v2beta1/deployment/KeycloakStatusCondition.java`, `operator/src/main/java/org/keycloak/operator/crds/v2beta1/realmimport/KeycloakRealmImportStatusCondition.java` | default | surgeon | missing |
| OPER-CTL-12 | Pause and other annotations | `operator.keycloak.org/pause`, `paused`, `migrating`, `update-reason`, `update-hash` | `operator/src/main/java/org/keycloak/operator/Constants.java` | default | surgeon | missing |
| OPER-CTL-13 | Install files | CRDs, RBAC, deployment and an OLM bundle | `operator/src/main/java/org/keycloak/operator/controllers/KeycloakSharedCsvMetadata.java` | default | surgeon | missing |

## Count

Run these commands in `operator/src/main/java/org/keycloak/operator` of the Keycloak source tree.

| What | Command | Keycloak | Rows |
|---|---|---|---|
| Custom resources | `grep -rl 'extends CustomResource' crds \| wc -l` | 4 | 4 (OPER-CRD) |
| Fields of `spec` | `grep -cE '^    private [A-Z].*;' crds/v2beta1/deployment/KeycloakSpec.java` | 31 | 26 (OPER-SPEC); three rows hold 3, 3 and 2 fields |
