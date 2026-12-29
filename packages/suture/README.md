# suture

`suture` is configuration as code for Keycloak and Hemlock. It reads realms from JSON and YAML files and changes a running server to match them through the admin REST API. It is a reimplementation in Blood of [keycloak-config-cli](https://github.com/adorsys/keycloak-config-cli) 6.6.0: its options, import files and stored state are the same, so you can replace one tool with the other.

It is a library. `hemlock apply` hands its arguments to `suture.run`, which returns the exit code.

## Use

```sh
export KEYCLOAK_URL=https://id.example.org
export KEYCLOAK_PASSWORD=...
hemlock apply --import.files.locations='realms/*.yaml'
```

Give each option as `--keycloak.login-realm=master`, or as `KEYCLOAK_LOGINREALM` or `KEYCLOAK_LOGIN_REALM` in the environment. The command line wins. `hemlock apply --help` lists every option.

Pass secrets as variables, or as files with `--spring.config.import=configtree:/run/secrets/`. Other users of the machine can see the command line.

The exit code is `0` when everything was applied and `1` when it was not. An import stops at the first error. The changes it made before that stay.

To reduce a realm export to what differs from a new realm:

```sh
hemlock apply --run.operation=NORMALIZE \
    --normalization.files.input-locations=export/*.json --normalization.files.output-directory=realms
```

## Options

| Option | What it does | Default |
|---|---|---|
| `keycloak.url` | server URL with its context path; required to import |  |
| `keycloak.user` | user to log in as | `admin` |
| `keycloak.password` | password of the user (secret) |  |
| `keycloak.login-realm` | realm to log in to | `master` |
| `keycloak.client-id` | client to log in with | `admin-cli` |
| `keycloak.client-secret` | secret of a confidential client (secret) |  |
| `keycloak.client-assertion-file` | file with a signed JWT that authenticates the client; read for every login |  |
| `keycloak.grant-type` | password or client_credentials | `password` |
| `keycloak.authorization` | bearer token to use instead of a login; it must outlive the run (secret) |  |
| `keycloak.skip-server-info` | do not ask for the server version, for accounts outside the master realm | `false` |
| `keycloak.version` | Keycloak version to assume when the server does not tell | `26.8.1` |
| `keycloak.connect-timeout` | limit for connecting, such as 10s | `10s` |
| `keycloak.read-timeout` | limit for each wait on a reply | `10s` |
| `keycloak.availability-check.enabled` | wait until the server is available | `false` |
| `keycloak.availability-check.timeout` | how long to wait for the server | `120s` |
| `keycloak.availability-check.retry-delay` | pause between two attempts | `2s` |
| `keycloak.ssl-verify` | check server certificates; only true is supported | `true` |
| `keycloak.http-proxy` | not supported: refused when set (secret) |  |
| `keycloak.tls.truststore-path` | PEM file with the certificates to trust instead of the system's |  |
| `keycloak.tls.truststore-password` | ignored, because PEM files have no password (secret) |  |
| `keycloak.tls.truststore-type` | ignored, because only PEM files are read | `PEM` |
| `keycloak.tls.keystore-path` | not supported: refused when set |  |
| `keycloak.tls.keystore-password` | not supported, like the key store (secret) |  |
| `keycloak.tls.keystore-type` | not supported, like the key store |  |
| `import.files.locations` | files to import: paths, Ant patterns, http(s): URLs and zip: archives, separated by commas; required |  |
| `import.files.excludes` | Ant patterns of files to leave out |  |
| `import.files.include-hidden-files` | also read files and directories that start with a dot | `false` |
| `import.files.code-point-limit` | largest file, in characters | `104857600` |
| `import.validate` | refuse settings that Keycloak would ignore | `true` |
| `import.parallel` | accepted, but everything is imported in order | `false` |
| `import.cache.enabled` | skip a file that did not change since its last import | `true` |
| `import.cache.key` | name under which state and checksums are stored in the realm | `default` |
| `import.remote-state.enabled` | remember what was imported, and delete nothing else | `true` |
| `import.remote-state.encryption-key` | encrypt the stored state with this key (secret) |  |
| `import.remote-state.encryption-salt` | salt for the encryption key, in hexadecimal | `2B521C795FBE2F2425DB150CD3700BA9` |
| `import.var-substitution.enabled` | replace variables such as $(env:NAME) in the files | `false` |
| `import.var-substitution.nested` | also replace variables inside variables | `true` |
| `import.var-substitution.undefined-is-error` | refuse a variable that has no value | `true` |
| `import.var-substitution.prefix` | text before a variable | `$(` |
| `import.var-substitution.suffix` | text after a variable | `)` |
| `import.var-substitution.script-evaluation-enabled` | accepted, but JavaScript in files is always refused | `false` |
| `import.behaviors.checksum-with-cache-key` | store one checksum per cache key rather than per file | `true` |
| `import.behaviors.checksum-changed` | continue or fail when a file changed since its last import | `continue` |
| `import.behaviors.sync-user-federation` | copy the users of federations after the import | `false` |
| `import.behaviors.remove-default-role-from-user` | let the import remove the realm's default role from users | `false` |
| `import.behaviors.skip-attributes-for-federated-user` | leave the attributes of federated users alone | `false` |
| `import.behaviors.user-update-ignored-properties` | user members that an update leaves alone | `attributes` |
| `import.users.merge-roles` | add realm roles to users without removing any | `false` |
| `import.users.merge-groups` | add groups to users without removing any | `false` |
| `import.protected-roles.mode` | add to the built-in protected roles, or replace them | `add` |
| `import.protected-roles.realm-roles` | realm roles that the import must not change |  |
| `import.protected-roles.client-roles` | client roles that the import must not change, as client-roles.CLIENT=role,role or * |  |
| `import.managed.required-action` | full deletes what the files no longer list, and no-delete keeps it | `full` |
| `import.managed.group` | the same for groups | `full` |
| `import.managed.sub-group` | the same for subgroups | `full` |
| `import.managed.client-scope` | the same for client scopes | `no-delete` |
| `import.managed.scope-mapping` | the same for scope mappings | `no-delete` |
| `import.managed.client-scope-mapping` | the same for scope mappings of client roles | `full` |
| `import.managed.component` | the same for components | `full` |
| `import.managed.sub-component` | the same for components of components | `full` |
| `import.managed.authentication-flow` | the same for authentication flows | `full` |
| `import.managed.identity-provider` | the same for identity providers | `full` |
| `import.managed.identity-provider-mapper` | the same for identity provider mappers | `full` |
| `import.managed.role` | the same for roles | `full` |
| `import.managed.client` | the same for clients | `full` |
| `import.managed.client-authorization-resources` | the same for authorization resources | `full` |
| `import.managed.client-authorization-policies` | the same for authorization policies | `full` |
| `import.managed.client-authorization-scopes` | the same for authorization scopes | `full` |
| `import.managed.message-bundles` | the same for message bundles | `full` |
| `import.managed.organization` | the same for organizations | `full` |
| `import.managed.workflow` | the same for workflows | `full` |
| `run.operation` | IMPORT, or NORMALIZE to reduce realm exports to what differs from a new realm | `IMPORT` |
| `normalization.files.input-locations` | exports to normalize; required to normalize |  |
| `normalization.files.output-directory` | where to write the result; required to normalize |  |
| `normalization.files.excludes` | Ant patterns of exports to leave out |  |
| `normalization.files.include-hidden-files` | also read files that start with a dot | `false` |
| `normalization.files.code-point-limit` | largest export, in characters | `104857600` |
| `normalization.output-format` | yaml or json | `yaml` |
| `normalization.fallback-version` | Keycloak version to compare with when the export's own is not known |  |
| `normalize.version` | Keycloak version that this tool was made for | `26.8.1` |
| `logging.level.root` | trace, debug, info, warn, error or off | `info` |
| `logging.level.keycloak-config-cli` | level for what the import does; kcc is a short name for it |  |
| `logging.level.http` | level for requests to the server; other loggers can be named as well |  |
| `logging.level.realm-config` | level for reading files; trace shows their content, with secrets |  |
| `debug` | the same as logging.level.root=debug | `false` |
| `spring.profiles.active` | json-log for JSON lines, debug or http-debug for more detail |  |
| `spring.config.import` | more options from configtree:DIRECTORY/, as mounted by Kubernetes, and file:NAME.properties or .yaml |  |
| `spring.config.additional-location` | more places to look for application.properties and application.yaml |  |
| `spring.config.location` | the same, instead of the working directory and its directory config |  |
| `spring.application.json` | options as one JSON object (secret) |  |

The option list is `FORMULARY` in `src/formulary.blood`. The parser, its defaults, the hiding of secrets and the help all read it.

Options come from the same places as in Spring Boot. The first place that has an option wins:

1. The command line.
2. `SPRING_APPLICATION_JSON`, as in `{"keycloak":{"url":"https://id.example.org"}}`.
3. `-Dname=value` in `JAVA_OPTS`, `JDK_JAVA_OPTIONS` or `JAVA_TOOL_OPTIONS`.
4. Environment variables.
5. `spring.config.import`: `configtree:` directories, and `.properties` or YAML files. The last one wins.
6. `spring.config.additional-location`.
7. `application.properties`, `application.yml` or `application.yaml` in `./config/` and then in the working directory, or in `spring.config.location`.

Put `optional:` before a place that may be missing. A value can use others, as in `https://${ID_HOST:id.example.org}`.

Keycloak 26.8.2 and later only accept tokens for the admin API that carry the scope `kc-admin-api`. If you log in with a client of your own, such as one with `keycloak.grant-type=client_credentials`, add that scope to its `defaultClientScopes`. Without it the import stops with `HTTP 401 Unauthorized`.

## Import files

Locations can be paths, Ant patterns such as `realms/**/*.yaml`, `http:` and `https:` URLs with a user and password for basic authentication, and entries of archives such as `zip:file:realms.zip!/**/*`. Files are imported in the order of the locations, and in the order of their names within one location. A YAML file can hold several realms.

With `import.var-substitution.enabled=true`, `$(NAME)` is replaced by an option or an environment variable. These lookups work: `env`, `file`, `base64Encoder`, `base64Decoder`, `urlEncoder`, `urlDecoder`, `xmlEncoder`, `xmlDecoder`, `date`, `properties`, `sys`, `localhost`, `loopbackAddress` and `xml`. `dns` and `url` are off, as in the original.

List workflow definitions under `workflows`. Use the same names for events, conditions and steps as in the [admin API](../serum/README.md#workflow-administration). In YAML, `on` is a field name and doesn't need quotes.

## Differences from the original

Refused, because ignoring them would do something other than what was asked:

- **`keycloak.ssl-verify=false`, `keycloak.http-proxy` and `keycloak.tls.keystore-path`.** Blood's HTTP client can neither skip certificate checks nor use a proxy or a client certificate. Put the certificate of the server or its CA in `keycloak.tls.truststore-path`.
- **Trust stores in PKCS12 or JKS.** Only PEM files are read. The options for the type and password of the trust store are accepted and ignored.
- **JavaScript in files, and the `script`, `const`, `java` and `resourceBundle` lookups.** They run code or read classes of a Java virtual machine.
- **`classpath:` locations.** There is no class path.
- **A flow that contains itself.** The original recurses until its stack is full.
- **A flow that names a missing subflow**, before anything is created. The original stops with the same message, but leaves an unfinished flow behind.
- **A realm name with `/` in an export that is normalized.** The name becomes a file name, so it could write outside the output directory.
- **Java's own proxy and key store settings** in `JAVA_OPTS` and similar variables, such as `-Dhttps.proxyHost`.

Different after an error: an import that sets realm attributes and then fails loses the stored checksum of its own file, so the next run always imports that file again. The original keeps the old checksum. It then skips the previous version of the file, although the realm is half changed.

Different:

- **TLS 1.3 only**, because Blood's TLS has no older version. Servers that only offer TLS 1.2 cannot be reached.
- **Certificates are checked more strictly.** A server certificate that is marked as a CA is refused even when it is in the trust store. `openssl req -x509` makes such certificates unless you add `-addext basicConstraints=critical,CA:FALSE`. The certificate also needs an alternative name for the host.
- **`import.parallel` changes nothing.** Everything is imported in order, which gives the same result.
- **Spring profiles** are limited to `json-log`, `debug` and `http-debug`. There are no files for one profile, such as `application-dev.yaml`, and files cannot import other files.
- **Mistakes in the command line** stop the run: an argument that is no option, an option that does not exist, and an unknown profile. The original ignores them, so that `--import.files.locations realm.yaml` imports nothing and reports success. Unknown names are still allowed with `import.var-substitution.enabled=true`, because they can be variables, unless they start with `spring.` or `logging.`. A variable `IMPORT_...` that is no option only causes a warning.
- **The log** uses UTC and has no stack traces, banner or lines from Spring. Lines from the import itself keep their text, level and class name.
- **Parser errors** have our own words after `Unable to parse file '...': `. The error never repeats a wrong value, because it may be a secret.
- **`sys:` lookups** read `-Dname=value` from `JAVA_OPTS`, `JDK_JAVA_OPTIONS` and `JAVA_TOOL_OPTIONS`, plus `user.dir`, `user.home`, `user.name`, `java.io.tmpdir` and the separators. Other Java properties have no value here.
- **`xml:` lookups** understand absolute paths only, not all of XPath.
- **JSON escapes that YAML does not know**, such as `\/`, are accepted in JSON files.
- **Credentials in a URL** are hidden in every message, and also used for archives.
- **Stored state** loses chunks that are no longer needed. The original leaves them behind and later has to skip them. The original also forgets the roles of a client such as `account-console` when it stores those of `account`. Both tools read what the other one writes.
- **Normalizing an export from another patch release**, such as 26.8.4, compares it with the known release of the same minor version when no fallback is given. The original stops, and has no reference for the version that Hemlock follows.
- **Normalizing an export without a version** works. The original looks for a client of version `null` and stops.
- **Normalizing keeps client roles that changed** when no realm role did. The original loses them.
- **Normalized output** leaves out `consentRequired: false` on mappers, empty `subGroups` and empty `attributes`, and lists items in the order of the export.
- **The `admin-permissions` client** is not written again when nothing is bound to it. Keycloak 26.8.4 answers 403 to that request, and the original stops there.

## Tests

`blood test packages/suture` runs the unit tests.

`scripts/test-suture.sh` starts Keycloak 26.8.4 in Docker and imports files of the original's own test suite, read from a checkout in `KCC_CHECKOUT`. Each file in `acceptance/cases` lists the runs that the matching Java test classes make. After each run the realm is read through the admin API and must show every value of the import file, plus exactly the other changes that the case lists. Those lists were recorded with this tool, and then checked by running the original with `ASSAY_ONCE=1 ASSAY_TOOL='java -jar keycloak-config-cli.jar'`. It passes, except for the differences above: a file with a missing subflow, a failed import, `admin-permissions` and stale state.

The realms in `own-realms.yaml` are written for this repository and cover what the original's files leave out. What they show was recorded with the original.

Then the same file is imported twice more, with and without the checksum, and must change nothing. A few steps have a `once` entry instead of the import without the checksum, with the reason. `state-exchange.yaml` alternates between this tool and the original image on one realm.

The baselines in `src/healthy_*.blood` come from the original (Apache-2.0), as `NOTICE` says. `packages/suture/scripts/healthy-tissue.sh` writes them.
