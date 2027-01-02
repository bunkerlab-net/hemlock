# Configuration

Every server option, CLI command and provider option of Keycloak 26.8.4, and what it becomes in Hemlock.

Hemlock reads server settings from the environment. Start with Keycloak's `KC_*` names and values, then follow the warnings to switch to the `HEMLOCK_*` names below. `HEMLOCK_*` wins when both are set. `KCKEY_*` names the option explicitly and `KCRAW_*` preserves literal dollar signs. There is no general `_FILE` suffix. See [Change the settings](../deployment.md#change-the-settings) and the [name table](../../packages/heart/src/config_names.blood).

- Status `n/a` means that the option has no effect in Hemlock. The row says why. All other rows start as `missing`.
- "Set at" is `build` for options that Keycloak fixes in the image with `kc.sh build`. Hemlock reads all options at start.
- Each `db-*` option also has a form with `-<datasource>` for a named data source. Those serve Java extensions only and are `n/a`.
- `HEMLOCK_DB_READ_TIMEOUT_MS` has no Keycloak equivalent. See `docs/architecture.md`.
- `conf/quarkus.properties`, which passes raw settings to Quarkus, is `n/a`.

## First administrator

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-ADMIN-01 | `bootstrap-admin-password` | Password of the temporary first administrator, used only when the master realm is created |  | start | `HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD`, also accepts `KEYCLOAK_ADMIN_PASSWORD` | `quarkus/config-api/src/main/java/org/keycloak/config/BootstrapAdminOptions.java` | default | heart | done |
| CFG-ADMIN-02 | `bootstrap-admin-username` | Name of the temporary first administrator | `temp-admin` | start | `HEMLOCK_BOOTSTRAP_ADMIN_USERNAME`, also accepts `KEYCLOAK_ADMIN` | `quarkus/config-api/src/main/java/org/keycloak/config/BootstrapAdminOptions.java` | default | heart | done |
| CFG-ADMIN-03 | `bootstrap-admin-expiration` (hidden) | Minutes until the temporary administrator expires |  | start | `HEMLOCK_BOOTSTRAP_ADMIN_EXPIRATION`. It has no effect, as in Keycloak 26.8.4 | `quarkus/config-api/src/main/java/org/keycloak/config/BootstrapAdminOptions.java` | default | heart | done |
| CFG-ADMIN-04 | `bootstrap-admin-client-id` | Client id of the temporary admin service account | `temp-admin` | start | `HEMLOCK_BOOTSTRAP_ADMIN_CLIENT_ID` | `quarkus/config-api/src/main/java/org/keycloak/config/BootstrapAdminOptions.java` | default | heart | done |
| CFG-ADMIN-05 | `bootstrap-admin-client-secret` | Secret of the temporary admin service account |  | start | `HEMLOCK_BOOTSTRAP_ADMIN_CLIENT_SECRET` | `quarkus/config-api/src/main/java/org/keycloak/config/BootstrapAdminOptions.java` | default | heart | done |

## Caches

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-CACHE-01 | `cache` | Cache type: `ispn` or `local` |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-02 | `cache-stack` | JGroups discovery stack |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-03 | `cache-config-file` | Infinispan configuration file |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-04 | `cache-config-mutate` | Allow changes to the default cache configuration | `false` | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-05 | `cache-embedded-mtls-enabled` | Encrypt traffic between cluster members | `true` | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-06 | `cache-embedded-mtls-key-store-file` | Key store for cluster traffic |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-07 | `cache-embedded-mtls-key-store-password` | Password of that key store |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-08 | `cache-embedded-mtls-trust-store-file` | Trust store for cluster traffic |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-09 | `cache-embedded-mtls-trust-store-password` | Password of that trust store |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-10 | `cache-embedded-mtls-rotation-interval-days` | Days between cluster certificate rotations | `30` | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-11 | `cache-embedded-node-name` | Name of this cluster node |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-12 | `cache-embedded-cluster-name` | Name of the cluster |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-13 | `cache-embedded-network-bind-address` | Cluster bind address |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-14 | `cache-embedded-network-bind-port` | Cluster bind port |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-15 | `cache-embedded-network-external-address` | Cluster address behind a firewall |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-16 | `cache-embedded-network-external-port` | Cluster port behind a firewall |  | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-17 | `cache-remote-host` | Host of an external Infinispan |  | start | n/a: no external Infinispan; PostgreSQL holds the shared state | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-18 | `cache-remote-port` | Port of an external Infinispan | `11222` | start | n/a: no external Infinispan; PostgreSQL holds the shared state | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-19 | `cache-remote-username` | User for an external Infinispan |  | start | n/a: no external Infinispan; PostgreSQL holds the shared state | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-20 | `cache-remote-password` | Password for an external Infinispan |  | start | n/a: no external Infinispan; PostgreSQL holds the shared state | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-21 | `cache-metrics-histograms-enabled` | Histograms for cache metrics |  | start | n/a: no embedded Infinispan caches | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-22 | `cache-remote-tls-enabled` | TLS to an external Infinispan | `true` | start | n/a: no external Infinispan; PostgreSQL holds the shared state | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-23 | `cache-remote-backup-sites` | Backup sites of an external Infinispan |  | start | n/a: no external Infinispan; PostgreSQL holds the shared state | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | n/a |
| CFG-CACHE-24 | `cache-embedded-<cache>-max-count` | Greatest number of entries in one memory cache: realms, users, authorization, keys, crl, sessions, client-sessions, offline-sessions, offline-client-sessions |  | start | `HEMLOCK_CACHE_EMBEDDED_REALMS_MAX_COUNT` limits the local realm cache. See `hilum/src/memory_tests.blood` and the decisions for other caches | `quarkus/config-api/src/main/java/org/keycloak/config/CachingOptions.java` | default | marrow | done |

## Configuration key store

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-KS-01 | `config-keystore` | Read options from a Java key store |  | start | n/a: use environment variables from Kubernetes secrets | `quarkus/config-api/src/main/java/org/keycloak/config/ConfigKeystoreOptions.java` | default | heart | n/a |
| CFG-KS-02 | `config-keystore-password` | Password of that key store |  | start | n/a: see `config-keystore` | `quarkus/config-api/src/main/java/org/keycloak/config/ConfigKeystoreOptions.java` | default | heart | n/a |
| CFG-KS-03 | `config-keystore-type` | Type of that key store | `PKCS12` | start | n/a: see `config-keystore` | `quarkus/config-api/src/main/java/org/keycloak/config/ConfigKeystoreOptions.java` | default | heart | n/a |

## Database

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-DB-01 | `db-dialect` (hidden) | Hibernate dialect |  | build | n/a: no Hibernate | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-02 | `db-driver` | JDBC driver class |  | build | n/a: no JDBC | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-03 | `db-kind-<datasource>` | Database type of a named data source |  | build | n/a: named data sources serve Java extensions only | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-04 | `db` | Database type | `dev-file` | build | `HEMLOCK_DB_URL` selects the database. `KC_DB` accepts only `postgres`. To use SQLite set a `sqlite:` URL explicitly | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-05 | `db-url` | Full JDBC URL |  | start | `HEMLOCK_DB_URL` takes a `postgres:`, `postgresql:` or `sqlite:` URL. `KC_DB_URL` also accepts `jdbc:postgresql:` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-06 | `db-url-host` | Database host |  | start | `HEMLOCK_DB_URL_HOST` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-07 | `db-url-database` | Database name |  | start | `HEMLOCK_DB_URL_DATABASE` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-08 | `db-url-port` | Database port |  | start | `HEMLOCK_DB_URL_PORT` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-09 | `db-url-properties` | Extra connection properties |  | start | `HEMLOCK_DB_URL_PROPERTIES` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-10 | `db-username` | Database user |  | start | `HEMLOCK_DB_USERNAME` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-11 | `db-password` | Database password |  | start | `HEMLOCK_DB_PASSWORD` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-12 | `db-schema` | Database schema |  | start | `HEMLOCK_DB_SCHEMA` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-13 | `db-pool-initial-size` | Connections opened at start |  | start | `HEMLOCK_DB_POOL_INITIAL_SIZE` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-14 | `db-pool-min-size` | Least number of pooled connections |  | start | `HEMLOCK_DB_POOL_MIN_SIZE` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-15 | `db-pool-max-size` | Greatest number of pooled connections | `100` | start | `HEMLOCK_DB_POOL_MAX_SIZE` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-16 | `db-pool-max-lifetime` | Longest life of a pooled connection |  | start | `HEMLOCK_DB_POOL_MAX_LIFETIME` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-17 | `db-debug-jpql` | Write JPQL as SQL comments | `false` | start | n/a: no JPQL | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-18 | `db-log-slow-queries-threshold` | Log queries slower than this many milliseconds | `10000` | start | `HEMLOCK_DB_LOG_SLOW_QUERIES_THRESHOLD` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-19 | `db-enabled-<datasource>` | Turn a named data source on | `true` | start | n/a: named data sources serve Java extensions only | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-20 | `db-connect-timeout` | Connection and login timeout | `10s` | start | `HEMLOCK_DB_CONNECT_TIMEOUT` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-21 | `db-pool-acquisition-timeout` (hidden) | Longest wait for a pooled connection |  | start | `HEMLOCK_DB_POOL_ACQUISITION_TIMEOUT` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-22 | `db-tls-mode` | `disabled` or `verify-server` | `disabled` | start | `HEMLOCK_DB_TLS_MODE`. The server needs a DNS name; an IP address in its certificate does not count | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-23 | `db-tls-trust-store-file` | Certificates that verify the database server |  | start | `HEMLOCK_DB_TLS_TRUST_STORE_FILE` (PEM) | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | done |
| CFG-DB-24 | `db-tls-trust-store-password` | Password of that trust store |  | start | n/a: no Java key stores; give PEM files | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-25 | `db-tls-trust-store-type` | Type of that trust store |  | start | n/a: no Java key stores; give PEM files | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-26 | `db-mtls-key-store-file` | Client certificate for the database |  | start | n/a: Blood's TLS client cannot send a certificate, see [conflicts.md](conflicts.md) | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-27 | `db-mtls-key-store-password` | Password of that key store |  | start | n/a: see `db-mtls-key-store-file` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-28 | `db-mtls-key-store-type` | Type of that key store |  | start | n/a: see `db-mtls-key-store-file` | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |
| CFG-DB-29 | `db-health-exclude-<datasource>` | Leave a data source out of the health check |  | build | n/a: named data sources serve Java extensions only | `quarkus/config-api/src/main/java/org/keycloak/config/DatabaseOptions.java` | default | marrow | n/a |

## Event metrics

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-EVT-01 | `event-metrics-user-enabled` | Count user events as metrics | `false` | build | `HEMLOCK_EVENT_METRICS_USER_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/EventOptions.java` | default | pulse | done |
| CFG-EVT-02 | `event-metrics-user-tags` | Metric labels: `realm`, `idp`, `clientId` | `realm` | start | `HEMLOCK_EVENT_METRICS_USER_TAGS` | `quarkus/config-api/src/main/java/org/keycloak/config/EventOptions.java` | default | pulse | done |
| CFG-EVT-03 | `event-metrics-user-events` | Events to count |  | start | `HEMLOCK_EVENT_METRICS_USER_EVENTS` | `quarkus/config-api/src/main/java/org/keycloak/config/EventOptions.java` | default | pulse | done |

## Export

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-EXP-01 | `file` | Export: write one file |  | start | flag `--file` of the export command | `quarkus/config-api/src/main/java/org/keycloak/config/ExportOptions.java` | default | serum | done |
| CFG-EXP-02 | `dir` | Export: write a directory |  | start | flag `--dir` of the export command | `quarkus/config-api/src/main/java/org/keycloak/config/ExportOptions.java` | default | serum | done |
| CFG-EXP-03 | `realm` | Export: one realm only |  | start | flag `--realm` of the export command | `quarkus/config-api/src/main/java/org/keycloak/config/ExportOptions.java` | default | serum | done |
| CFG-EXP-04 | `users-per-file` | Export: users in each file | `50` | start | flag `--users-per-file` of the export command | `quarkus/config-api/src/main/java/org/keycloak/config/ExportOptions.java` | default | serum | done |
| CFG-EXP-05 | `users` | Export: `skip`, `realm_file`, `same_file` or `different_files` | `different_files` | start | flag `--users` of the export command | `quarkus/config-api/src/main/java/org/keycloak/config/ExportOptions.java` | default | serum | done |

## Features

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-FEAT-01 | `features` | Features to turn on, or `preview` |  | build | `HEMLOCK_FEATURES` | `quarkus/config-api/src/main/java/org/keycloak/config/FeatureOptions.java` | default | heart | done |
| CFG-FEAT-02 | `features-disabled` | Features to turn off |  | build | `HEMLOCK_FEATURES_DISABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/FeatureOptions.java` | default | heart | done |
| CFG-FEAT-03 | `feature-<name>` | Turn one feature on or off, or choose its version |  | build | `HEMLOCK_FEATURE_<NAME>` | `quarkus/config-api/src/main/java/org/keycloak/config/FeatureOptions.java` | default | heart | done |

## Health

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-HEALTH-01 | `health-enabled` | Serve the health endpoints | `false` | build | `HEMLOCK_HEALTH_ENABLED` (on by default, because the probes need them) | `quarkus/config-api/src/main/java/org/keycloak/config/HealthOptions.java` | default | heart | done |

## Hostname

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-HOST-01 | `hostname` | Public host name or base URL |  | start | `HEMLOCK_HOSTNAME` | `quarkus/config-api/src/main/java/org/keycloak/config/HostnameV2Options.java` | default | heart | done |
| CFG-HOST-02 | `hostname-admin` | Base URL of the admin console |  | start | `HEMLOCK_HOSTNAME_ADMIN` | `quarkus/config-api/src/main/java/org/keycloak/config/HostnameV2Options.java` | default | heart | done |
| CFG-HOST-03 | `hostname-backchannel-dynamic` | Take backchannel URLs from the request | `false` | start | `HEMLOCK_HOSTNAME_BACKCHANNEL_DYNAMIC` | `quarkus/config-api/src/main/java/org/keycloak/config/HostnameV2Options.java` | default | heart | done |
| CFG-HOST-04 | `hostname-strict` | Refuse to take the host name from the request | `true` | start | `HEMLOCK_HOSTNAME_STRICT` | `quarkus/config-api/src/main/java/org/keycloak/config/HostnameV2Options.java` | default | heart | done |
| CFG-HOST-05 | `hostname-debug` | Serve the hostname debug page | `false` | start | `HEMLOCK_HOSTNAME_DEBUG` | `quarkus/config-api/src/main/java/org/keycloak/config/HostnameV2Options.java` | default | heart | done |

## Access log

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-ACC-01 | `http-access-log-enabled` | Write an access log | `false` | start | `HEMLOCK_HTTP_ACCESS_LOG_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | done |
| CFG-ACC-02 | `http-access-log-pattern` | `common`, `combined`, `long` or a custom pattern | `common` | start | `HEMLOCK_HTTP_ACCESS_LOG_PATTERN` (with the tokens for client, request, status, size, time and request headers; cookies and query strings have none) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | done |
| CFG-ACC-03 | `http-access-log-exclude` | Paths to leave out, as a regular expression |  | start | `HEMLOCK_HTTP_ACCESS_LOG_EXCLUDE` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | done |
| CFG-ACC-04 | `http-access-log-masked-headers` | Headers to mask |  | start | `HEMLOCK_HTTP_ACCESS_LOG_MASKED_HEADERS` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | done |
| CFG-ACC-05 | `http-access-log-masked-cookies` | Cookies to mask |  | start | n/a: the log masks the whole `Cookie` header, always | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | n/a |
| CFG-ACC-06 | `http-access-log-file-enabled` | Write the access log to a file | `false` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | n/a |
| CFG-ACC-07 | `http-access-log-file-suffix` | Suffix of that file | `.log` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | n/a |
| CFG-ACC-08 | `http-access-log-file-name` | Name of that file | `keycloak-http-access` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | n/a |
| CFG-ACC-09 | `http-access-log-file-rotate` | Rotate that file daily | `true` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/HttpAccessLogOptions.java` | default | pulse | n/a |

## HTTP listener

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-HTTP-01 | `http-enabled` | Serve plain HTTP | `false` | start | `HEMLOCK_HTTP_ENABLED` (on by default, because Istio ends TLS) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-02 | `http-host` | Bind address |  | start | `HEMLOCK_HTTP_HOST` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-03 | `http-relative-path` | Path prefix of every URL | `/` | build | `HEMLOCK_HTTP_RELATIVE_PATH` (read at start) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-04 | `http-port` | HTTP port | `8080` | start | `HEMLOCK_HTTP_PORT` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-05 | `https-port` | HTTPS port | `8443` | start | `HEMLOCK_HTTPS_PORT` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-06 | `https-client-auth` | `none`, `request` or `required` client certificates | `none` | build | n/a: Blood's TLS server cannot ask for a certificate, see [conflicts.md](conflicts.md) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-07 | `https-sni-enabled` | Choose the certificate by server name |  | start | n/a: hidden option, and one certificate is served | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-08 | `https-cipher-suites` | Cipher suites |  | start | `HEMLOCK_HTTPS_CIPHER_SUITES` (the three TLS 1.3 suites) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-09 | `https-protocols` | TLS versions | `TLSv1.3, TLSv1.2` | start | n/a: Blood offers TLS 1.3 only, see [conflicts.md](conflicts.md) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-10 | `https-certificates-reload-period` | How often to read the certificate files again | `1h` | start | n/a: Blood's TLS server reads the certificate once; restart the replica | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-11 | `https-certificate-file` | Certificate chain in PEM |  | start | `HEMLOCK_HTTPS_CERTIFICATE_FILE` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-12 | `https-certificate-key-file` | Private key in PEM |  | start | `HEMLOCK_HTTPS_CERTIFICATE_KEY_FILE` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-13 | `https-certificate-key-file-password` | Password of an encrypted key |  | start | n/a: Blood's TLS server refuses encrypted keys | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-14 | `https-key-store-file` | Java key store instead of PEM |  | start | n/a: no Java key stores; give PEM files | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-15 | `https-key-store-password` | Password of that key store | `password` | start | n/a: no Java key stores; give PEM files | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-16 | `https-key-store-type` | Type of that key store |  | start | n/a: no Java key stores; give PEM files | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-17 | `https-trust-store-file` | Trust store for client certificates |  | start | n/a: see `https-client-auth` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-18 | `https-trust-store-password` | Password of that trust store |  | start | n/a: see `https-client-auth` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-19 | `https-trust-store-type` | Type of that trust store |  | start | n/a: see `https-client-auth` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | n/a |
| CFG-HTTP-20 | `http-max-queued-requests` | Requests above this queue length get 503 |  | start | `HEMLOCK_HTTP_MAX_QUEUED_REQUESTS` (256 by default, because Blood's queue needs a limit) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-21 | `http-pool-max-threads` | Greatest number of worker threads |  | start | `HEMLOCK_HTTP_POOL_MAX_THREADS` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-22 | `http-metrics-histograms-enabled` | Histogram of request durations | `false` | start | `HEMLOCK_HTTP_METRICS_HISTOGRAMS_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-23 | `http-metrics-slos` | Extra histogram buckets in milliseconds |  | start | `HEMLOCK_HTTP_METRICS_SLOS` | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-24 | `http-accept-non-normalized-paths` | Accept paths that are not normalized | `false` | start | n/a: deprecated, and Blood's router does not normalise, so such a path would never match | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | deprecated | heart | n/a |
| CFG-HTTP-25 | `shutdown-timeout` | How long open requests may finish | `10s` | start | `HEMLOCK_SHUTDOWN_TIMEOUT_MS` (20 s by default) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |
| CFG-HTTP-26 | `shutdown-delay` | Time between failing readiness and closing the listener | `1s` | start | `HEMLOCK_SHUTDOWN_DELAY_MS` (5 s by default, for endpoint updates) | `quarkus/config-api/src/main/java/org/keycloak/config/HttpOptions.java` | default | heart | done |

## Import

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-IMP-01 | `file` | Import: read one file |  | start | flag `--file` of the import command | `quarkus/config-api/src/main/java/org/keycloak/config/ImportOptions.java` | default | serum | done |
| CFG-IMP-02 | `dir` | Import: read a directory |  | start | flag `--dir` of the import command | `quarkus/config-api/src/main/java/org/keycloak/config/ImportOptions.java` | default | serum | done |
| CFG-IMP-03 | `override` | Import: replace existing data | `true` | start | flag `--override` of the import command | `quarkus/config-api/src/main/java/org/keycloak/config/ImportOptions.java` | default | serum | done |

## Logging

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-LOG-01 | `log` | Log handlers: `console`, `file`, `syslog` | `console` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-02 | `log-level` | Root level, or a list of `category:level` | `info` | start | `HEMLOCK_LOG_LEVEL`, with package names as categories | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-03 | `log-level-<category>` | Level of one category |  | start | `HEMLOCK_LOG_LEVEL_<CATEGORY>` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-04 | `log-async` | Log from a separate thread | `false` | start | n/a: `pulse` decides this itself | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-05 | `log-service-name` | `service.name` in JSON logs | `keycloak` | start | `HEMLOCK_LOG_SERVICE_NAME`, by default `hemlock` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-06 | `log-service-environment` | `service.environment` in JSON logs |  | start | `HEMLOCK_LOG_SERVICE_ENVIRONMENT` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-07 | `log-console-output` | `default` or `json` | `default` | start | `HEMLOCK_LOG_FORMAT` (`pretty` or `ecs`) | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-08 | `log-console-level` | Most verbose level on the console | `all` | start | `HEMLOCK_LOG_LEVEL`, because there is one output | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-09 | `log-console-format` | Pattern of plain log lines | `see source` | start | n/a: the plain format is fixed | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-10 | `log-console-json-format` | `default` or `ecs` | `default` | start | `HEMLOCK_LOG_FORMAT` (`ecs` is the only JSON format) | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-11 | `log-console-include-trace` | Add trace ids | `true` | start | `HEMLOCK_LOG_INCLUDE_TRACE` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-12 | `log-console-include-mdc` | Add realm, client and session ids | `true` | start | `HEMLOCK_LOG_INCLUDE_MDC` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-13 | `log-console-color` | Color on the console |  | start | `HEMLOCK_LOG_COLOR` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-14 | `log-console-enabled` | Hidden switch of the console handler |  | start | n/a: stderr is always on | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-15 | `log-console-async` | Log to the console from a separate thread | `false` | start | n/a: `pulse` decides this itself | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-16 | `log-console-async-queue-length` | Queue length for that thread | `512` | start | n/a: `pulse` decides this itself | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-17 | `log-file-enabled` | Hidden switch of the file handler |  | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-18 | `log-file` | Log file path | `data/log/keycloak.log` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-19 | `log-file-level` | Most verbose level in the file | `all` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-20 | `log-file-format` | Pattern of the file lines | `see source` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-21 | `log-file-json-format` | JSON format of the file | `default` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-22 | `log-file-include-trace` | Trace ids in the file | `true` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-23 | `log-file-include-mdc` | Context ids in the file | `true` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-24 | `log-file-output` | `default` or `json` in the file | `default` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-25 | `log-file-async` | Log to the file from a separate thread | `false` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-26 | `log-file-async-queue-length` | Queue length for that thread | `512` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-27 | `log-file-rotation-enabled` | Rotate the file | `true` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-28 | `log-file-rotation-max-file-size` | Size that starts a rotation | `10M` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-29 | `log-file-rotation-max-backup-index` | Number of old files to keep | `5` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-30 | `log-file-rotation-file-suffix` | Date suffix of rotated files |  | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-31 | `log-file-rotation-rotate-on-boot` | Rotate at start | `true` | start | n/a: logs go to stderr only, and the platform stores them | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-32 | `log-syslog-enabled` | Hidden switch of the syslog handler |  | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-33 | `log-syslog-endpoint` | Syslog address | `localhost:514` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-34 | `log-syslog-level` | Most verbose level for syslog | `all` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-35 | `log-syslog-type` | `rfc5424` or `rfc3164` | `rfc5424` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-36 | `log-syslog-max-length` | Longest syslog message |  | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-37 | `log-syslog-app-name` | Application name in syslog | `keycloak` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-38 | `log-syslog-protocol` | `tcp`, `udp` or `ssl-tcp` | `tcp` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-39 | `log-syslog-format` | Pattern of syslog messages | `see source` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-40 | `log-syslog-json-format` | JSON format for syslog | `default` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-41 | `log-syslog-include-trace` | Trace ids in syslog | `true` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-42 | `log-syslog-include-mdc` | Context ids in syslog | `true` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-43 | `log-syslog-output` | `default` or `json` for syslog | `default` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-44 | `log-syslog-counting-framing` | Put the size before each message | `protocol-dependent` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-45 | `log-syslog-async` | Log to syslog from a separate thread | `false` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-46 | `log-syslog-async-queue-length` | Queue length for that thread | `512` | start | n/a: logs go to stderr only; the platform forwards them to syslog | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | n/a |
| CFG-LOG-47 | `log-mdc-enabled` | Add realm, client and session ids to the log context | `false` | build | `HEMLOCK_LOG_MDC_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |
| CFG-LOG-48 | `log-mdc-keys` | Which ids to add | `realmName, clientId, org, sessionId, authenticationSessionId, authenticationTabId` | start | `HEMLOCK_LOG_MDC_KEYS` | `quarkus/config-api/src/main/java/org/keycloak/config/LoggingOptions.java` | default | pulse | done |

## Management interface

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-MGMT-01 | `http-management-enabled` (hidden) | Hidden placeholder; the value is ignored |  | build | n/a: no effect in Keycloak | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-02 | `http-management-health-enabled` | Serve health on the management port | `true` | build | n/a: the management port always serves health | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-03 | `legacy-observability-interface` | Serve health and metrics on the public port | `false` | build | n/a: the public port answers 404 for them by design | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | deprecated | heart | n/a |
| CFG-MGMT-04 | `http-management-relative-path` | Path prefix on the management port | `/` | build | `HEMLOCK_HTTP_MANAGEMENT_RELATIVE_PATH` | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | done |
| CFG-MGMT-05 | `http-management-port` | Management port | `9000` | start | `HEMLOCK_HTTP_MANAGEMENT_PORT` | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | done |
| CFG-MGMT-06 | `http-management-host` | Management bind address |  | start | `HEMLOCK_HTTP_MANAGEMENT_HOST` | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | done |
| CFG-MGMT-07 | `http-management-scheme` | `inherited` or `http` | `inherited` | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-08 | `https-management-client-auth` | Client certificates on the management port | `none` | build | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-09 | `https-management-cipher-suites` | Cipher suites there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-10 | `https-management-protocols` | TLS versions there | `TLSv1.3,TLSv1.2` | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-11 | `https-management-certificates-reload-period` | Certificate reload there | `1h` | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-12 | `https-management-certificate-file` | Certificate there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-13 | `https-management-certificate-key-file` | Private key there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-14 | `https-management-certificate-key-file-password` | Key password there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-15 | `https-management-key-store-file` | Key store there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-16 | `https-management-key-store-password` | Key store password there | `password` | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-17 | `https-management-key-store-type` | Key store type there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-18 | `https-management-trust-store-file` | Trust store there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-19 | `https-management-trust-store-password` | Trust store password there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |
| CFG-MGMT-20 | `https-management-trust-store-type` | Trust store type there |  | start | n/a: the management port is plain HTTP inside the cluster | `quarkus/config-api/src/main/java/org/keycloak/config/ManagementOptions.java` | default | heart | n/a |

## Metrics

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-MET-01 | `metrics-enabled` | Serve `/metrics` | `false` | build | `HEMLOCK_METRICS_ENABLED` (on by default) | `quarkus/config-api/src/main/java/org/keycloak/config/MetricsOptions.java` | default | pulse | done |

## OpenAPI

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-OAPI-01 | `openapi-enabled` | Serve the OpenAPI document | `false` | build | `HEMLOCK_OPENAPI_ENABLED` (needs the feature `openapi`, as in Keycloak) | `quarkus/config-api/src/main/java/org/keycloak/config/OpenApiOptions.java` | experimental | heart | done |
| CFG-OAPI-02 | `openapi-ui-enabled` | Serve the page that renders it, Scalar in place of Swagger UI | `false` | build | `HEMLOCK_OPENAPI_UI_ENABLED` (needs `HEMLOCK_OPENAPI_ENABLED`) | `quarkus/config-api/src/main/java/org/keycloak/config/OpenApiOptions.java` | experimental | heart | done |

## Reverse proxy

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-PROXY-01 | `proxy-headers` | `forwarded` or `xforwarded` headers to trust |  | start | `HEMLOCK_PROXY_HEADERS` | `quarkus/config-api/src/main/java/org/keycloak/config/ProxyOptions.java` | default | heart | done |
| CFG-PROXY-02 | `proxy-protocol-enabled` | Read the HAProxy PROXY protocol | `false` | start | `HEMLOCK_PROXY_PROTOCOL_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/ProxyOptions.java` | default | heart | done |
| CFG-PROXY-03 | `proxy-trusted-addresses` | Proxies whose headers are trusted |  | start | `HEMLOCK_PROXY_TRUSTED_ADDRESSES` | `quarkus/config-api/src/main/java/org/keycloak/config/ProxyOptions.java` | default | heart | done |

## Security

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-SEC-01 | `fips-mode` | `disabled`, `non-strict` or `strict` | `disabled` | build | n/a: no certified cryptographic module, see [conflicts.md](conflicts.md) | `quarkus/config-api/src/main/java/org/keycloak/config/SecurityOptions.java` | default | clot | n/a |

## Server start

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-SRV-01 | `server-async-bootstrap` | Open the listeners before the bootstrap ends |  | start | n/a: the listeners always open first and readiness reports the bootstrap | `quarkus/config-api/src/main/java/org/keycloak/config/ServerOptions.java` | default | heart | n/a |

## Telemetry

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-TEL-01 | `telemetry-endpoint` | OpenTelemetry collector for all signals | `http://localhost:4317` | start | `HEMLOCK_TELEMETRY_ENDPOINT` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | default | pulse | done |
| CFG-TEL-02 | `telemetry-service-name` | Service name for all signals | `keycloak` | start | `HEMLOCK_TELEMETRY_SERVICE_NAME`, by default `hemlock` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | default | pulse | done |
| CFG-TEL-03 | `telemetry-protocol` | `grpc` or `http/protobuf` | `grpc` | start | `HEMLOCK_TELEMETRY_PROTOCOL` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | default | pulse | done |
| CFG-TEL-04 | `telemetry-resource-attributes` | Resource attributes as `key=value` pairs |  | start | `HEMLOCK_TELEMETRY_RESOURCE_ATTRIBUTES` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | default | pulse | done |
| CFG-TEL-05 | `telemetry-header-<header>` | Extra header for the collector |  | start | `HEMLOCK_TELEMETRY_HEADER_<HEADER>` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | default | pulse | done |
| CFG-TEL-06 | `telemetry-logs-enabled` | Export logs | `false` | build | `HEMLOCK_TELEMETRY_LOGS_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | preview | pulse | done |
| CFG-TEL-07 | `telemetry-logs-endpoint` | Collector for logs |  | start | `HEMLOCK_TELEMETRY_LOGS_ENDPOINT` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | preview | pulse | done |
| CFG-TEL-08 | `telemetry-logs-protocol` | Protocol for logs |  | start | `HEMLOCK_TELEMETRY_LOGS_PROTOCOL` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | preview | pulse | done |
| CFG-TEL-09 | `telemetry-logs-level` | Most verbose level to export | `all` | start | `HEMLOCK_TELEMETRY_LOGS_LEVEL` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | preview | pulse | done |
| CFG-TEL-10 | `telemetry-logs-header-<header>` | Extra header for logs |  | start | `HEMLOCK_TELEMETRY_LOGS_HEADER_<HEADER>` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | preview | pulse | done |
| CFG-TEL-11 | `telemetry-logs-headers` | Hidden list form of the headers for logs |  | start | `HEMLOCK_TELEMETRY_LOGS_HEADER_<HEADER>` for each header | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | preview | pulse | done |
| CFG-TEL-12 | `telemetry-metrics-enabled` | Export metrics | `false` | build | `HEMLOCK_TELEMETRY_METRICS_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | experimental | pulse | done |
| CFG-TEL-13 | `telemetry-metrics-endpoint` | Collector for metrics |  | start | `HEMLOCK_TELEMETRY_METRICS_ENDPOINT` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | experimental | pulse | done |
| CFG-TEL-14 | `telemetry-metrics-protocol` | Protocol for metrics |  | start | `HEMLOCK_TELEMETRY_METRICS_PROTOCOL` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | experimental | pulse | done |
| CFG-TEL-15 | `telemetry-metrics-interval` | Time between exports | `60s` | start | `HEMLOCK_TELEMETRY_METRICS_INTERVAL` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | experimental | pulse | done |
| CFG-TEL-16 | `telemetry-metrics-header-<header>` | Extra header for metrics |  | start | `HEMLOCK_TELEMETRY_METRICS_HEADER_<HEADER>` | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | experimental | pulse | done |
| CFG-TEL-17 | `telemetry-metrics-headers` | Hidden list form of the headers for metrics |  | start | `HEMLOCK_TELEMETRY_METRICS_HEADER_<HEADER>` for each header | `quarkus/config-api/src/main/java/org/keycloak/config/TelemetryOptions.java` | experimental | pulse | done |

## Tracing

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-TRC-01 | `tracing-enabled` | Export traces | `false` | build | `HEMLOCK_TRACING_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-02 | `tracing-endpoint` | Collector for traces | `http://localhost:4317` | start | `HEMLOCK_TRACING_ENDPOINT` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-03 | `tracing-jdbc-enabled` | Trace database calls | `true` | build | `HEMLOCK_TRACING_DB_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-04 | `tracing-service-name` | Service name for traces | `keycloak` | start | `HEMLOCK_TELEMETRY_SERVICE_NAME` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | deprecated | pulse | done |
| CFG-TRC-05 | `tracing-resource-attributes` | Resource attributes for traces |  | start | `HEMLOCK_TELEMETRY_RESOURCE_ATTRIBUTES` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | deprecated | pulse | done |
| CFG-TRC-06 | `tracing-protocol` | Protocol for traces | `grpc` | start | `HEMLOCK_TRACING_PROTOCOL` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-07 | `tracing-sampler-type` | Sampler, such as `traceidratio` or `parentbased_traceidratio` | `traceidratio` | build | `HEMLOCK_TRACING_SAMPLER_TYPE` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-08 | `tracing-sampler-ratio` | Share of traces to keep | `1.0` | start | `HEMLOCK_TRACING_SAMPLER_RATIO` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-09 | `tracing-compression` | `none` or `gzip` | `none` | start | `HEMLOCK_TRACING_COMPRESSION` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-10 | `tracing-infinispan-enabled` | Trace the embedded cache | `true` | start | n/a: no cluster cache; replicas share only the database | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | n/a |
| CFG-TRC-11 | `tracing-header-<header>` | Extra header for traces |  | start | `HEMLOCK_TRACING_HEADER_<HEADER>` | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |
| CFG-TRC-12 | `tracing-headers` | Hidden list form of the headers for traces |  | start | `HEMLOCK_TRACING_HEADER_<HEADER>` for each header | `quarkus/config-api/src/main/java/org/keycloak/config/TracingOptions.java` | default | pulse | done |

## Transactions

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-TX-01 | `transaction-xa-enabled-<datasource>` | XA for a named data source | `true` | build | n/a: named data sources serve Java extensions only | `quarkus/config-api/src/main/java/org/keycloak/config/TransactionOptions.java` | default | marrow | n/a |
| CFG-TX-02 | `transaction-xa-enabled` | XA transactions | `false` | build | n/a: one database, so no distributed transactions | `quarkus/config-api/src/main/java/org/keycloak/config/TransactionOptions.java` | default | marrow | n/a |
| CFG-TX-03 | `transaction-default-timeout` | Longest normal transaction | `5m` | start | `HEMLOCK_TRANSACTION_DEFAULT_TIMEOUT`. See `marrow/src/timed_tests.blood` and `heart/src/ventricle_tests.blood` | `quarkus/config-api/src/main/java/org/keycloak/config/TransactionOptions.java` | default | marrow | done |
| CFG-TX-04 | `transaction-setup-timeout` | Longest migration, import or export transaction | `30m` | start | `HEMLOCK_TRANSACTION_SETUP_TIMEOUT`. See `marrow/src/timed_tests.blood` | `quarkus/config-api/src/main/java/org/keycloak/config/TransactionOptions.java` | default | marrow | done |

## Outgoing TLS

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-TRUST-01 | `truststore-paths` | Extra trusted certificates: files or directories |  | start | `HEMLOCK_TRUSTSTORE_PATHS`: PEM, DER, and PKCS12 without a password, for HTTP, mail, LDAP, traces and PostgreSQL. A named file that is missing or damaged stops the start, and the log names each file whose certificates do not count. No folder counts without the setting, and Blood refuses an authority that has expired. See `heart/src/trust_tests.blood` and `cannula/src/trust_tests.blood` | `quarkus/config-api/src/main/java/org/keycloak/config/TruststoreOptions.java` | default | cannula | done |
| CFG-TRUST-02 | `truststore-kubernetes-enabled` | Trust the Kubernetes and OpenShift service CA | `true` | start | `HEMLOCK_TRUSTSTORE_KUBERNETES_ENABLED` | `quarkus/config-api/src/main/java/org/keycloak/config/TruststoreOptions.java` | default | cannula | done |
| CFG-TRUST-03 | `tls-hostname-verifier` | `DEFAULT`, `STRICT`, `WILDCARD` or `ANY` for outgoing TLS | `DEFAULT` | start | `HEMLOCK_TLS_HOSTNAME_VERIFIER`. `DEFAULT` and the deprecated `STRICT` work, and `*.example.org` stands for one label. Blood's `tls.verify_server_chain` always checks the name and gives nobody the certificate, so `ANY` stops the start, and the deprecated `WILDCARD` works like `DEFAULT` and says so in the log. The name has to be in the subject alternative names, and there is no list of public suffixes. See `heart/src/trust_tests.blood` | `quarkus/config-api/src/main/java/org/keycloak/config/TruststoreOptions.java` | default | cannula | partial |

## Vault

| ID | Option | Does | Default | Set at | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|---|
| CFG-VAULT-01 | `vault` | Vault type: `file` or `keystore` |  | build | `HEMLOCK_VAULT` (`file` or `keystore`) | `quarkus/config-api/src/main/java/org/keycloak/config/VaultOptions.java` | default | spleen | done |
| CFG-VAULT-02 | `vault-dir` | Directory with one file for each secret |  | start | `HEMLOCK_VAULT_DIR` | `quarkus/config-api/src/main/java/org/keycloak/config/VaultOptions.java` | default | spleen | done |
| CFG-VAULT-03 | `vault-pass` | Password of a vault key store |  | start | `HEMLOCK_VAULT_PASS` | `quarkus/config-api/src/main/java/org/keycloak/config/VaultOptions.java` | default | heart | done |
| CFG-VAULT-04 | `vault-file` | Path of a vault key store |  | start | `HEMLOCK_VAULT_FILE` | `quarkus/config-api/src/main/java/org/keycloak/config/VaultOptions.java` | default | heart | done |
| CFG-VAULT-05 | `vault-type` | Type of a vault key store | `PKCS12` | start | `HEMLOCK_VAULT_TYPE`: `PKCS12`, `JCEKS`, or `JKS`, which reads a PKCS12 file too. See `clot/src/keystore_tests.blood` and `heart/src/vault_tests.blood` | `quarkus/config-api/src/main/java/org/keycloak/config/VaultOptions.java` | default | heart | done |

## Server commands

`kc.sh` runs these. The binary that replaces it is part of `scalpel`, except for the server itself, which is `heart`.


| ID | Command | Does | Options | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|---|
| CLI-KC-01 | `start` | Start the server in production mode; refuses to start without a hostname or TLS setup | `--optimized`, `--import-realm`, `--dry-run`, all server options | `start`; `--optimized` has no effect | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Start.java` | default | heart | done |
| CLI-KC-02 | `start-dev` | Start in development mode: HTTP on, hostname not strict, theme caches off | `--import-realm`, `--dry-run`, all server options | `HEMLOCK_PROFILE=dev`, which needs no other setting | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/StartDev.java` | default | heart | done |
| CLI-KC-03 | `build` | Build an image with the build options fixed | all build options | n/a: Hemlock has no build step, and every option is read at start | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Build.java` | default | scalpel | n/a |
| CLI-KC-04 | `show-config` | Print the current options and their sources; secrets are masked | `all` | `show-config` | `hemlock show-config` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/ShowConfig.java` | default | scalpel | done |
| CLI-KC-05 | `export` | Export realms to a file or directory | `--dir`, `--file`, `--realm`, `--users`, `--users-per-file` | `export` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Export.java` | default | serum | done |
| CLI-KC-06 | `import` | Import realms from a file or directory | `--dir`, `--file`, `--override` | `import` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Import.java` | default | serum | done |
| CLI-KC-07 | `bootstrap-admin user` | Create a temporary admin user in the master realm | `--username`, `--username:env`, `--password:env`, `--no-prompt` | `bootstrap-admin user` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/BootstrapAdminUser.java` | default | scalpel | done |
| CLI-KC-08 | `bootstrap-admin service` | Create a temporary admin service account in the master realm | `--client-id`, `--client-id:env`, `--client-secret:env`, `--no-prompt` | `bootstrap-admin service` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/BootstrapAdminService.java` | default | scalpel | done |
| CLI-KC-09 | `tools completion` | Print a bash and zsh completion script |  | `completion`, also for fish | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Completion.java` | default | scalpel | done |
| CLI-KC-10 | `tools build-password-denylist` | Turn a password list into a Bloom filter file | `--fpp`, `-o` | `build-password-denylist`, which writes to the database | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/BuildPasswordDenylist.java` | default | scalpel | done |
| CLI-KC-11 | `tools windows-service install` | Install a Windows service | `--name`, `--display-name`, `--description`, `--startup`, `--service-user`, `--service-password`, `--stop-timeout`, `--depends-on` | n/a: Hemlock runs in Linux containers | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/WindowsServiceInstall.java` | default | scalpel | n/a |
| CLI-KC-12 | `tools windows-service uninstall` | Remove the Windows service | `--name` | n/a: Hemlock runs in Linux containers | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/WindowsServiceUninstall.java` | default | scalpel | n/a |
| CLI-KC-13 | `update-compatibility metadata` | Write the data that decides if a rolling update is possible | `--file` | `update-compatibility metadata` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/UpdateCompatibilityMetadata.java` | preview | scalpel | done |
| CLI-KC-14 | `update-compatibility check` | Exit 0 if a rolling update is possible | `--file` | `update-compatibility check` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/UpdateCompatibilityCheck.java` | preview | scalpel | done |
| CLI-KC-15 | `--config-file`, `-cf` | Read options from a file; the default is `conf/keycloak.conf` |  | n/a: options come from the environment only | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Main.java` | default | heart | n/a |
| CLI-KC-16 | `--profile`, `-pf` | Choose the profile, for example `dev` |  | `HEMLOCK_PROFILE` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Main.java` | default | heart | done |
| CLI-KC-17 | `--verbose`, `--version`, `--help`, `--help-all` | General flags |  | the same flags without `--verbose`, because an error always tells everything | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/Main.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/HelpAllMixin.java` | default | scalpel | done |

## Admin CLI (`kcadm.sh`)

Users run this program in scripts. Its commands and output are part of the contract.


| ID | Command | Does | Options | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| CLI-ADM-01 | `config credentials` | Log in and store the session in a file | `--server`, `--realm`, `--user`, `--password`, `--client`, `--secret`, `--keystore`, `--storepass`, `--keypass`, `--alias`, `--status`, `--config` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/ConfigCredentialsCmd.java` | default | scalpel | done |
| CLI-ADM-02 | `config truststore` | Store the trust store to use, a PEM file in Hemlock | `--trustpass`, `-d` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/ConfigTruststoreCmd.java` | default | scalpel | done |
| CLI-ADM-03 | `create` | POST a resource | `-f`, `-s`, `-b`, `-i`, `-o`, `-F`, `-H`, `-h`, `-q`, `-r` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/CreateCmd.java` | default | scalpel | done |
| CLI-ADM-04 | `get` | GET a resource | `-F`, `--format`, `--noquotes`, `-o`, `-l`, `-c`, `-q`, `-H`, `-h`, `-r` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/GetCmd.java` | default | scalpel | done |
| CLI-ADM-05 | `update` | PUT a resource, merged with the current state on request | `-f`, `-s`, `-d`, `-m`, `-n`, `-b`, `-q`, `-r` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/UpdateCmd.java` | default | scalpel | done |
| CLI-ADM-06 | `delete` | DELETE a resource | `-f`, `-q`, `-h`, `-r` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/DeleteCmd.java` | default | scalpel | done |
| CLI-ADM-07 | `new-object` | Build a JSON object locally | `-f`, `-s`, `-c` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/NewObjectCmd.java` | default | scalpel | done |
| CLI-ADM-08 | `get-roles` | List roles of a user, group, composite role or client | `--uusername`, `--uid`, `--gname`, `--gpath`, `--gid`, `--rname`, `--rid`, `--cclientid`, `--cid`, `--available`, `--effective`, `--all` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/GetRolesCmd.java` | default | scalpel | done |
| CLI-ADM-09 | `add-roles` | Add roles to a user, group or composite role | target flags of `get-roles`, `--rolename`, `--roleid` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/AddRolesCmd.java` | default | scalpel | done |
| CLI-ADM-10 | `remove-roles` | Remove roles from a user, group or composite role | target flags of `get-roles`, `--rolename`, `--roleid` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/RemoveRolesCmd.java` | default | scalpel | done |
| CLI-ADM-11 | `set-password` | Set a user's password | `--username`, `--userid`, `-p`, `-t` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/SetPasswordCmd.java` | default | scalpel | done |
| CLI-ADM-12 | `help` | Help for each command |  | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/commands/HelpCmd.java` | default | scalpel | done |
| CLI-ADM-13 | `--v2 config credentials` | Log in for the v2 commands. `SCALPEL_V2=1 scripts/compare-scalpel.sh` | as in v1, `--openapi-url` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/v2/KcAdmV2ConfigCredentialsCmd.java` | preview | scalpel | done |
| CLI-ADM-14 | `--v2 config openapi` | Fetch the OpenAPI document that defines the v2 commands. `SCALPEL_V2=1 scripts/compare-scalpel.sh` | URL or file | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/v2/KcAdmV2ConfigOpenApiCmd.java` | preview | scalpel | done |
| CLI-ADM-15 | `--v2 config editor` | Choose the editor for `edit`. `SCALPEL_V2=1 scripts/compare-scalpel.sh` |  | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/v2/KcAdmV2ConfigEditorCmd.java` | preview | scalpel | done |
| CLI-ADM-16 | `--v2 <resource> edit` | Edit a resource in a text editor. `SCALPEL_V2=1 scripts/compare-scalpel.sh` |  | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/v2/KcAdmV2EditCmd.java` | preview | scalpel | done |
| CLI-ADM-17 | `--v2 <resource> <verb>` | Commands generated from the OpenAPI document. `SCALPEL_V2=1 scripts/compare-scalpel.sh` | from the document | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/admin/cli/v2/KcAdmV2Cmd.java` | preview | scalpel | done |

## Client registration CLI (`kcreg.sh`)


| ID | Command | Does | Options | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| CLI-REG-01 | `config credentials` | Log in and store the session | as in `kcadm.sh` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/ConfigCredentialsCmd.java` | default | scalpel | done |
| CLI-REG-02 | `config initial-token` | Store an initial access token | `--delete` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/ConfigInitialTokenCmd.java` | default | scalpel | done |
| CLI-REG-03 | `config registration-token` | Store a registration access token | `--client`, `--delete` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/ConfigRegistrationTokenCmd.java` | default | scalpel | done |
| CLI-REG-04 | `config truststore` | Store the trust store to use, a PEM file in Hemlock | `--trustpass`, `--delete` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/ConfigTruststoreCmd.java` | default | scalpel | done |
| CLI-REG-05 | `create` | Register a client from Keycloak JSON, OIDC metadata or SAML metadata | `-t`, `-e`, `-f`, `-s`, `-o`, `-i` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/CreateCmd.java` | default | scalpel | done |
| CLI-REG-06 | `get` | Read a client, or its adapter configuration | `-t`, `-e`, `-c` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/GetCmd.java` | default | scalpel | done |
| CLI-REG-07 | `update` | Update a client | `-t`, `-e`, `-f`, `-s`, `-d`, `-m`, `-o` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/UpdateCmd.java` | default | scalpel | done |
| CLI-REG-08 | `update-token` | Get a new registration access token | `--server`, `--realm` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/UpdateTokenCmd.java` | default | scalpel | done |
| CLI-REG-09 | `delete` | Delete a client | `-t` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/DeleteCmd.java` | default | scalpel | done |
| CLI-REG-10 | `attrs` | List the attributes of a client representation | `-e` | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/AttrsCmd.java` | default | scalpel | done |
| CLI-REG-11 | `help` | Help for each command |  | `integration/client-cli/admin-cli/src/main/java/org/keycloak/client/registration/cli/commands/HelpCmd.java` | default | scalpel | done |

## Provider options

Keycloak also reads `spi-<spi>--<provider>--<option>`, or `KC_SPI_<SPI>__<PROVIDER>__<OPTION>` in the environment. Hemlock accepts this spelling and `HEMLOCK_SPI_<SPI>__<PROVIDER>__<OPTION>`. A row is one provider with its options and defaults.


| ID | SPI and provider | Options and defaults | Becomes in Hemlock | Java source | Level | Package | Status |
|---|---|---|---|---|---|---|---|
| CFG-SPI-01 | `admin` | `audience-check-enabled`=`true`: admin API tokens need the admin API audience and scope | `HEMLOCK_SPI_ADMIN__AUDIENCE_CHECK_ENABLED`. See `vein/src/session_tests.blood` | `services/src/main/java/org/keycloak/services/resources/admin/AdminRoot.java` | default | serum | done |
| CFG-SPI-02 | `password-hashing`, `argon2` | `version`=`1.3`, `type`=`id`, `hash-length`=`32`, `memory`=`7168`, `iterations`=`5`, `parallelism`=`1`, `cpu-cores` | `HEMLOCK_SPI_PASSWORD_HASHING__ARGON2__` options. See `heart/src/config_providers_tests.blood` | `crypto/default/src/main/java/org/keycloak/crypto/hash/Argon2PasswordHashProviderFactory.java` | default | clot | done |
| CFG-SPI-03 | `credential`, `keycloak-password` | `validations-counter-tags`: labels of the password validation counter | `HEMLOCK_SPI_CREDENTIAL__KEYCLOAK_PASSWORD__VALIDATIONS_COUNTER_TAGS`. See `heart/src/config_providers_tests.blood` | `services/src/main/java/org/keycloak/credential/PasswordCredentialProviderFactory.java` | default | antigen | done |
| CFG-SPI-04 | `login-protocol`, `openid-connect`: request limits | `req-params-default-max-size`=`4000`, `req-params-max-size--<param>`, `req-token-params-default-max-size`=`20000`, `req-params-max-length-cache-size`=`1000`, `add-req-params-max-number`=`5`, `add-req-params-max-size`=`2000`, `add-req-params-max-overall-size`=unlimited, `add-req-params-fail-fast`=`false`, `add-req-token-params-fail-fast`=`true` | `HEMLOCK_SPI_LOGIN_PROTOCOL__OPENID_CONNECT__` options, including `REQ_PARAMS_MAX_SIZE__<PARAM>`. See `vein/src/petition.blood` and `counter.blood` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java` | default | vein | done |
| CFG-SPI-05 | `login-protocol`, `openid-connect`: legacy switches | `allow-token-introspection-without-audience-check`, `allow-userinfo-with-lightweight-access-token`, `allow-client-initiated-account-linking`, `allow-oidc-params-in-redirect-uris`, `allow-initiating-idp-logout-param`, `allow-multiple-audiences-for-jwt-client-authentication`: all `false` | keep, but `allow-client-initiated-account-linking` does not exist: [`/broker/{alias}/link`](decisions.md#logging-in) always answers as with `false` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCLoginProtocolFactory.java`, `services/src/main/java/org/keycloak/protocol/oidc/OIDCProviderConfig.java` | deprecated | vein | done |
| CFG-SPI-06 | `login-protocol`, `saml` | `max-inflating-size`, `max-soap-message-request-size`=`120000`, `enable-saml11`=`false` | `HEMLOCK_SPI_LOGIN_PROTOCOL__SAML__MAX_INFLATING_SIZE` and `MAX_SOAP_MESSAGE_REQUEST_SIZE`. See `artery/src/bindings_tests.blood` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocolFactory.java` | default | artery | done |
| CFG-SPI-07 | `login-protocol`, `saml`: destination check | `known-protocols`=`http=80,https=443`: default ports used when a SAML `Destination` is compared | `HEMLOCK_SPI_LOGIN_PROTOCOL__SAML__KNOWN_PROTOCOLS`. See `vein/src/saml/refusal_tests.blood` | `services/src/main/java/org/keycloak/protocol/saml/SamlProtocolFactory.java` | default | artery | done |
| CFG-SPI-08 | `well-known`, `openid-configuration` | `openid-configuration-override` (a file), `include-client-scopes`=`true` | `HEMLOCK_SPI_WELL_KNOWN__OPENID_CONFIGURATION__OPENID_CONFIGURATION_OVERRIDE` and `INCLUDE_CLIENT_SCOPES`. See `vein/src/signboard_tests.blood` | `services/src/main/java/org/keycloak/protocol/oidc/OIDCWellKnownProviderFactory.java` | default | vein | done |
| CFG-SPI-09 | `well-known`, `sse-configuration` | `enabled`=`false`; comparison `shared signals`, test `legacy SSE discovery omits the SSF status endpoint and advertises only RISC delivery` | keep | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/metadata/SseTransmitterMetadataWellKnownProviderFactory.java` | experimental | vein | done |
| CFG-SPI-10 | `cors`, `default` | `allowed-headers`: extra headers for CORS requests | `HEMLOCK_SPI_CORS__DEFAULT__ALLOWED_HEADERS` | `services/src/main/java/org/keycloak/services/cors/DefaultCorsFactory.java` | default | heart | done |
| CFG-SPI-11 | `connections-http-client`, `default`: limits | `socket-timeout-millis`=`5000`, `establish-connection-timeout-millis`=`-1`, `connection-request-timeout-millis`, `max-pooled-per-route`=`64`, `connection-pool-size`, `connection-ttl-millis`=`-1`, `max-connection-idle-time-millis`=`900000`, `reuse-connections`=`true`, `disable-cookies`=`true`, `max-consumed-response-size` | keep. `-1` for the connection takes the socket timeout, and `disable-cookies` can only be `true`. `total-timeout-millis`=`30000` and `allowed-private-addresses` are new | `services/src/main/java/org/keycloak/connections/httpclient/DefaultHttpClientFactory.java` | default | cannula | done |
| CFG-SPI-12 | `connections-http-client`, `default`: retries and routes | `max-retries`=`0`, `initial-backoff-millis`=`1000`, `backoff-multiplier`=`2.0`, `use-jitter`=`true`, `jitter-factor`=`0.5`, `allow-redirects`=`false`, `proxy-mappings` | keep. A retry never repeats a `POST` or `PATCH` | `services/src/main/java/org/keycloak/connections/httpclient/DefaultHttpClientFactory.java` | default | cannula | done |
| CFG-SPI-13 | `connections-http-client`, `default`: TLS | `client-keystore`, `client-keystore-password`, `client-key-password`, `disable-trust-manager`=`false` | n/a: Blood's TLS client cannot send a certificate, and it always checks the one of the server | `services/src/main/java/org/keycloak/connections/httpclient/DefaultHttpClientFactory.java` | default | cannula | n/a |
| CFG-SPI-14 | `connections-http-client`, `vertx` and `opentelemetry-vertx` | the same timeout, pool, retry and proxy names as `default` | n/a: Hemlock has one HTTP client | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/httpclient/VertxHttpClientFactory.java`, `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/tracing/OTelVertxHttpClientFactory.java` | experimental | heart | n/a |
| CFG-SPI-15 | `connections-jpa`, `quarkus` | `initialize-empty`=`true`, `migration-strategy`=`update` (or `manual`, `validate`), `migration-export`, `async-commit`=`true`, `auto-create-missing-indexes`=`true` | `HEMLOCK_SPI_CONNECTIONS_JPA__QUARKUS__INITIALIZE_EMPTY` and `MIGRATION_STRATEGY` (`update`, `validate`). See `marrow/src/configuration_tests.blood` | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/storage/database/jpa/QuarkusJpaConnectionProviderFactory.java` | default | marrow | done |
| CFG-SPI-16 | `group`, `jpa` | `escape-slashes-in-group-path`=`false`, `searchable-attributes` | `HEMLOCK_SPI_GROUP__JPA__SEARCHABLE_ATTRIBUTES` and `ESCAPE_SLASHES_IN_GROUP_PATH`. See `serum/src/user_tests.blood`, `serum/src/bank_tests.blood` and `heart/src/scim_tests.blood` | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaGroupProviderFactory.java` | default | plasma | done |
| CFG-SPI-17 | `client`, `jpa` | `searchable-attributes`: attributes allowed in `q` searches | `HEMLOCK_SPI_CLIENT__JPA__SEARCHABLE_ATTRIBUTES`. See `serum/src/client_tests.blood` | `model/jpa/src/main/java/org/keycloak/models/jpa/JpaClientProviderFactory.java` | default | plasma | done |
| CFG-SPI-18 | `authentication-sessions`, `jpa` and `infinispan` | `auth-sessions-limit`=`300` | `HEMLOCK_SPI_AUTHENTICATION_SESSIONS__JPA__AUTH_SESSIONS_LIMIT`. See `marrow/src/runtime_tests.blood` | `model/jpa/src/main/java/org/keycloak/authentication/jpa/JpaAuthenticationSessionProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanAuthenticationSessionProviderFactory.java` | default | marrow | done |
| CFG-SPI-19 | `user-session-persister`, `jpa` | `expiration-batch`=`512` | `HEMLOCK_SPI_USER_SESSION_PERSISTER__JPA__EXPIRATION_BATCH`. See `marrow/src/runtime_tests.blood` | `model/jpa/src/main/java/org/keycloak/models/jpa/session/JpaUserSessionPersisterProviderFactory.java` | default | marrow | done |
| CFG-SPI-20 | `revoked-token` and `single-use-object`, `jpa` | `cache-max-size`=`1000` for revoked tokens only, `metrics-enabled` for each expiration task | `marrow.once` stores both kinds as digests in one table, so there is no local revocation cache to size and no separate expiration tasks to measure. | `model/jpa/src/main/java/org/keycloak/revoketokens/jpa/JpaRevokedTokenProviderFactory.java`, `model/jpa/src/main/java/org/keycloak/singleobject/jpa/JpaSingleUseObjectProviderFactory.java` | disabled | marrow | n/a |
| CFG-SPI-21 | `user-login-failure`, `jpa` | `metrics-enabled` | `HEMLOCK_SPI_USER_LOGIN_FAILURE__JPA__METRICS_ENABLED`. See `heart/src/config_providers_tests.blood` | `model/jpa/src/main/java/org/keycloak/loginfailures/jpa/JpaUserLoginFailureProviderFactory.java` | default | marrow | done |
| CFG-SPI-22 | `dblock`, `jpa` | `lock-wait-timeout`: longest wait for the migration lock | `HEMLOCK_SPI_DBLOCK__JPA__LOCK_WAIT_TIMEOUT`. See `marrow/src/timed.blood` | `model/jpa/src/main/java/org/keycloak/connections/jpa/updater/liquibase/lock/LiquibaseDBLockProviderFactory.java` | default | marrow | done |
| CFG-SPI-23 | `public-key-storage`, `infinispan` | `min-time-between-requests`=`10`, `max-cache-time`=`86400` | keep | `model/infinispan/src/main/java/org/keycloak/keys/infinispan/InfinispanPublicKeyStorageProviderFactory.java` | default | vein | done |
| CFG-SPI-24 | `crl-storage`, `infinispan` | `cache-time`=`-1`, `min-time-between-requests`=`10` | keep | `model/infinispan/src/main/java/org/keycloak/crl/infinispan/InfinispanCrlStorageProviderFactory.java` | default | antigen | done |
| CFG-SPI-25 | `user-sessions`, `infinispan` | session cache lifespans, `use-caches`, `expiration-period` | n/a: sessions are read from the database | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanUserSessionProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/remote/RemoteUserSessionProviderFactory.java` | default | marrow | n/a |
| CFG-SPI-26 | `sticky-session-encoder`, `infinispan` and `remote` | `should-attach-route`=`true` | n/a: no sticky sessions | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanStickySessionEncoderProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/remote/RemoteStickySessionEncoderProviderFactory.java` | default | marrow | n/a |
| CFG-SPI-27 | `single-use-object`, `infinispan` and `remote` | `persist-revoked-tokens`=`true` | n/a: they are always in the database | `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/InfinispanSingleUseObjectProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/remote/RemoteInfinispanSingleUseObjectProviderFactory.java` | default | marrow | n/a |
| CFG-SPI-28 | cluster and cache providers | `poll-interval`, `num-owners`, `write-session-updates-in-main-transaction`, `config-file` | n/a: no cluster cache | `model/infinispan/src/main/java/org/keycloak/cluster/infinispan/DatabaseAwareClusterProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/connections/infinispan/remote/RemoteLoadBalancerCheckProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/spi/infinispan/impl/embedded/DefaultCacheEmbeddedConfigProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/transaction/DefaultInfinispanTransactionProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/remote/RemoteInfinispanAuthenticationSessionProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/models/sessions/infinispan/remote/RemoteUserLoginFailureProviderFactory.java`, `model/infinispan/src/main/java/org/keycloak/spi/infinispan/impl/remote/DefaultCacheRemoteConfigProviderFactory.java` | default | marrow | n/a |
| CFG-SPI-29 | `workflow`, `default` | `executor-task-timeout`=`5000`, `step-runner-task-interval`, `step-runner-task-start-time`, `executor-blocking` | `HEMLOCK_SPI_WORKFLOW__DEFAULT__STEP_RUNNER_TASK_INTERVAL` and `STEP_RUNNER_TASK_START_TIME`. Without them, a step that waits runs as soon as it is due, and not only every 12 hours. See `heart/src/config_schedule.blood` | `model/jpa/src/main/java/org/keycloak/models/workflow/DefaultWorkflowProviderFactory.java` | default | plasma | done |
| CFG-SPI-30 | `datastore`, `legacy` | `allow-migrate-existing-database-to-snapshot`=`false` | n/a: Hemlock has its own migrations | `model/storage-private/src/main/java/org/keycloak/storage/datastore/DefaultDatastoreProviderFactory.java` | default | marrow | n/a |
| CFG-SPI-31 | `events-listener`, `jboss-logging` | `success-level`=`debug`, `error-level`=`warn`, `sanitize`=`true`, `quotes`=`"`, `include-representation`=`false` | keep | `services/src/main/java/org/keycloak/events/log/JBossLoggingEventListenerProviderFactory.java` | default | pulse | done |
| CFG-SPI-32 | `events-listener`, `email` | `include-events`=all supported, `exclude-events` | `HEMLOCK_SPI_EVENTS_LISTENER__EMAIL__INCLUDE_EVENTS` and `EXCLUDE_EVENTS`. See `hilum/src/trail_tests.blood` | `services/src/main/java/org/keycloak/events/email/EmailEventListenerProviderFactory.java` | default | skin | done |
| CFG-SPI-33 | `events-listener`, `micrometer-user-event-metrics` | greatest number of `error`, `client_id` and `idp` label values=`10000` | keep | `quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/services/metrics/events/MicrometerUserEventMetricsEventListenerProviderFactory.java` | default | pulse | done |
| CFG-SPI-34 | `password-policy`, `password-blacklist` | `blacklists-path`, `false-positive-probability`=`0.0001`, `check-interval-seconds`=`60` | the list is in the database, see [conflicts.md](conflicts.md) | `server-spi-private/src/main/java/org/keycloak/policy/DenylistPasswordPolicyProviderFactory.java` | default | antigen | done |
| CFG-SPI-35 | `brute-force-protector` | `allow-concurrent-requests`=`false`; only for `login-failures:v1` | n/a: Hemlock implements `login-failures:v2` | `services/src/main/java/org/keycloak/services/managers/DefaultBruteForceProtectorFactory.java` | deprecated | antigen | n/a |
| CFG-SPI-36 | `required-action`, `UPDATE_EMAIL` and others | `max_auth_age`, `verifyEmail`=`false`: defaults for the per-realm configuration | `HEMLOCK_SPI_REQUIRED_ACTION__<ACTION>__MAX_AUTH_AGE` and `HEMLOCK_SPI_REQUIRED_ACTION__UPDATE_EMAIL__VERIFY_EMAIL`. See `antigen/src/login_tests.blood` | `server-spi-private/src/main/java/org/keycloak/authentication/RequiredActionFactory.java`, `services/src/main/java/org/keycloak/authentication/requiredactions/UpdateEmail.java` | default | antigen | done |
| CFG-SPI-37 | `authenticator`, `auth-x509-client-username-form` | `legacy-critical-behavior`=`false` | keep | `services/src/main/java/org/keycloak/authentication/authenticators/x509/AbstractX509ClientCertificateAuthenticatorFactory.java` | deprecated | antigen | done |
| CFG-SPI-38 | `user-profile`, `declarative-user-profile` | `read-only-attributes`, `admin-read-only-attributes`, `max-email-local-part-length` | `HEMLOCK_SPI_USER_PROFILE__DECLARATIVE_USER_PROFILE__` options. See `antigen/src/login_tests.blood` | `services/src/main/java/org/keycloak/userprofile/DeclarativeUserProfileProviderFactory.java` | default | plasma | done |
| CFG-SPI-39 | `device-representation` | `cache-size`=`2048` parsed user agents | n/a: `antigen.device.remember` stores the description in the session, not in a cache | `services/src/main/java/org/keycloak/device/DeviceRepresentationProviderFactoryImpl.java` | default | skin | n/a |
| CFG-SPI-40 | `email-sender`, `default` | `allow-legacy-idn-conversion`=`false` | keep | `services/src/main/java/org/keycloak/email/DefaultEmailSenderProviderFactory.java` | deprecated | syringe | done |
| CFG-SPI-41 | `resource-encoding`, `gzip` | `excluded-content-types`=`image/png image/jpeg` | keep | `services/src/main/java/org/keycloak/encoding/GzipResourceEncodingProviderFactory.java` | default | skin | done |
| CFG-SPI-42 | `theme` | `static-max-age`=`2592000`, `cache-themes`=`true`, `cache-templates`=`true`, `default`, `welcome-theme`, `folder--dir` | keep; there is no theme folder, see [conflicts.md](conflicts.md) | `services/src/main/java/org/keycloak/theme/DefaultThemeManagerFactory.java`, `services/src/main/java/org/keycloak/theme/FolderThemeProviderFactory.java` | default | skin | done |
| CFG-SPI-43 | `keys`, `java-keystore` | `keystores-path` | n/a: no Java key stores | `services/src/main/java/org/keycloak/keys/JavaKeystoreKeyProviderFactory.java` | default | clot | n/a |
| CFG-SPI-44 | `ciba-auth-channel`, `ciba-http-auth-channel` | `http-authentication-channel-uri` | keep | `services/src/main/java/org/keycloak/protocol/oidc/grants/ciba/channel/HttpAuthenticationChannelProviderFactory.java` | default | vein | done |
| CFG-SPI-45 | `client-policy-executor`, `client-id-metadata-document` | `cimd-provider-name`, `min-cache-time`=`300`, `max-cache-time`=`259200`, `upper-limit-metadata-bytes`=`5000` | keep | `services/src/main/java/org/keycloak/protocol/oauth2/cimd/clientpolicy/executor/AbstractClientIdMetadataDocumentExecutorFactory.java` | experimental | vein | done |
| CFG-SPI-46 | `security-profile`, `default` | `name`: file with global client policies and profiles, `none` by default | `HEMLOCK_SPI_SECURITY_PROFILE__DEFAULT__NAME`. See `heart/src/config_providers_tests.blood` | `services/src/main/java/org/keycloak/services/securityprofile/DefaultSecurityProfileProviderFactory.java` | default | vein | done |
| CFG-SPI-47 | `truststore`, `file` | `file`, `password`, `type`, `hostname-verification-policy` | n/a: replaced by `truststore-paths` | `services/src/main/java/org/keycloak/truststore/FileTruststoreProviderFactory.java` | deprecated | heart | n/a |
| CFG-SPI-48 | `mapped-diagnostic-context` | `mdc-keys` | n/a: see `log-mdc-keys` | `services/src/main/java/org/keycloak/services/logging/DefaultMappedDiagnosticContextProviderFactory.java` | default | pulse | n/a |
| CFG-SPI-49 | `export` and `import`, `dir` and `singleFile` | `realm-name`, `dir`, `file`, `strategy`, `users-export-strategy`, `users-per-file` | flags of the export and import commands | `model/storage-services/src/main/java/org/keycloak/exportimport/dir/DirExportProviderFactory.java`, `model/storage-services/src/main/java/org/keycloak/exportimport/dir/DirImportProviderFactory.java`, `model/storage-services/src/main/java/org/keycloak/exportimport/singlefile/SingleFileExportProviderFactory.java`, `model/storage-services/src/main/java/org/keycloak/exportimport/singlefile/SingleFileImportProviderFactory.java` | default | scalpel | done |
| CFG-SPI-50 | `storage`, `ldap` and `kerberos` | `secure-referral`=`true`, `disable-kerberos-authentication-round-trip`=`false` | n/a: a referral only leads to a server in `connectionUrl`, with the same TLS ([FED-LDAP-01](federation.md)), and [CONF-11](decisions.md) always wants the ticket for our own service | `federation/ldap/src/main/java/org/keycloak/storage/ldap/LDAPStorageProviderFactory.java`, `federation/kerberos/src/main/java/org/keycloak/federation/kerberos/KerberosFederationProviderFactory.java` | deprecated | graft | n/a |
| CFG-SPI-51 | `scripting`, `default` | `enable-script-engine-cache` | n/a: no script engine, see [conflicts.md](conflicts.md) | `services/src/main/java/org/keycloak/scripting/DefaultScriptingProviderFactory.java` | preview | lymph | n/a |
| CFG-SPI-52 | `x509cert-lookup`, `haproxy`, `apache`, `nginx`, `traefik`, `envoy` and others | `ssl-client-cert`, `ssl-cert-chain-prefix`, `certificate-chain-length`: header names | keep | `services/src/main/java/org/keycloak/services/x509/AbstractClientCertificateFromHttpHeadersLookupFactory.java` | default | antigen | done |
| CFG-SPI-53 | `ssf-transmitter`, `default` | push timeouts=`1000` ms, `min-verification-interval-seconds`=`60`, `transmitter-initiated-verification-delay-millis`=`1500`, `supported-events`, `signature-algorithm`=`RS256`, `user-subject-format`=`iss_sub`, `default-subjects`, outbox interval=`30s`, batch=`50`, attempts=`8`, pending=`2d`, delivered=`24h`, dead letters=`30d`, `subject-management-enabled`=`true`, `sse-caep-enabled`=`true`, `metrics-enabled`=`true`, `subject-removal-grace-seconds`=`0`, `allow-insecure-push-targets`=`false`. See [Shared Signals settings](../deployment.md#publish-shared-signals-framework-metadata) | keep | `ssf/transmitter/src/main/java/org/keycloak/ssf/transmitter/DefaultSsfTransmitterProviderFactory.java` | experimental | heart | done |

## Count

```sh
grep -rhE 'static final Option<' quarkus/config-api/src/main/java/org/keycloak/config | wc -l
```

It prints 232. The option tables have 233 rows, `grep -c '^| CFG-' configuration.md` minus `grep -c '^| CFG-SPI-' configuration.md`. The extra row is `cache-embedded-<cache>-max-count`, which the method `CachingOptions.maxCountOption` creates for nine caches.

```sh
ls quarkus/runtime/src/main/java/org/keycloak/quarkus/runtime/cli/command/*.java | wc -l
find integration/client-cli -path '*main*' -name '*Cmd.java' | wc -l
```

The first command prints 27. Fourteen of those classes are commands with a row of their own (CLI-KC-01 to CLI-KC-14). `Main` and `HelpAllMixin` hold the general flags. The other 11 are abstract classes, mixins, and the four parent commands `bootstrap-admin`, `tools`, `windows-service` and `update-compatibility`.

The second command prints 40. 28 of those classes have a row. The other 12 are eight abstract classes, two parent `config` commands, and `KcRegCmd` and `KcAdmCmd`, which only dispatch.

Provider options have no single list in the source. The rows come from every `getConfigMetadata()` implementation and from options read in `init(Config.Scope)`:

```sh
grep -rl 'getConfigMetadata()' --include=*Factory*.java . | grep -vE '/test|testsuite|^./tests|test-framework|examples' | wc -l
```

It prints 60. 58 of those classes are in the provider option table. `ProviderFactory` is the interface, and `DefaultAuthorizationProviderFactory` returns no options.
