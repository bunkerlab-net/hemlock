# Conflicts

Keycloak features that do not fit the rules of this project: Blood code only, official Blood packages only, SQLite and PostgreSQL only, all state in the database. Each entry gives the affected rows, the evidence and the options. The customer decides, so no entry recommends an option.

Facts about Blood come from its 0.0.26 packages. Paths that start with `pkg/` or `docs/` are in the Blood source tree. `ui.web` is an official package outside that tree; version `3d91bc78` was read. Statements marked "inferred" were not tested.

The build depends on Blood in one place that will change: the `Dockerfile` and the workflows keep the compile cache with `BLOOD_DB`, which Blood plans to remove around 2027-01-23 ([anomalyco/blood#3969](https://github.com/anomalyco/blood/issues/3969)).

## Overview

| Id | Conflict | Rule | Without a decision |
|---|---|---|---|
| CONF-01 | WebAuthn and passkeys | Blood only | No security keys or passkeys |
| CONF-02 | Session status iframe | Blood only | `keycloak-js` cannot see a logout in another tab |
| CONF-03 | Admin console | Blood only | No administration in a browser |
| CONF-04 | Account console | Blood only | Users cannot manage their account in a browser |
| CONF-05 | Pages that send a form by themselves | Blood only | One more click in SAML POST and `form_post` logins |
| CONF-06 | Small page scripts | Blood only | Less comfort on login pages |
| CONF-07 | reCAPTCHA | Blood only | No bot protection in registration |
| CONF-08 | JavaScript policies, mappers and authenticators | Blood only | Exports that use scripts do not work the same way |
| CONF-09 | Java extensions | Blood only | Custom providers do not work |
| CONF-10 | Custom themes | Blood only, no volumes | Customer themes do not work |
| CONF-11 | Kerberos | Official packages only | No desktop single sign-on |
| CONF-12 | SSSD | Official packages only, no local state | No SSSD federation |
| CONF-13 | Client certificates | Official packages only | Works only behind a proxy |
| CONF-14 | Outbound client certificates | Official packages only | Some providers and databases are out of reach |
| CONF-15 | TLS 1.2 | Official packages only | Old clients, mail and LDAP servers are out of reach |
| CONF-16 | IPv6 | Official packages only | The server listens on IPv4 only |
| CONF-17 | Missing algorithms | Official packages only | We write them ourselves, without an audit |
| CONF-18 | FIPS mode | Official packages only | No FIPS certificate |
| CONF-19 | Other databases | Two databases only | Users of MySQL and others must move |
| CONF-20 | Existing Keycloak databases | Own schema | Users move with a realm export |
| CONF-21 | Infinispan and multi-site | Database state only | No second active site with external caches |
| CONF-22 | Files on the server | No files or volumes | File options need another place |
| CONF-23 | OpenTelemetry over gRPC | Official packages only | Collectors must accept OTLP over HTTP |
| CONF-24 | Java formats and small libraries | Official packages only | We write them ourselves |
| CONF-25 | Regular expressions | Official packages only | A few patterns behave differently |
| CONF-26 | Names of configuration options | Decided | Accept Keycloak environment names and warn |
| CONF-27 | Swagger UI | Blood only | No interactive API page |
| CONF-28 | Large request heads on the HTTPS port | Official packages only | Large Kerberos tickets and tokens need a gateway |

## Browser code

These facts apply to CONF-01 to CONF-07:

- A browser starts WebAssembly only from JavaScript, so a page that runs Blood always loads some JavaScript (`docs/guide/ffi.md`, `docs/targets.md`).
- `ui.web` is Blood's official browser package. It contains its own JavaScript host: `js/host.js`, `window.js`, `render.js`, `editor.js`, `abi.js` and `trap.js`.
- That host refuses every module with imports: `js/window.js` calls `WebAssembly.instantiate(bytes, {})` and fails with `Unexpected imports`. Blood code in it cannot call `navigator.credentials`, `fetch` or `postMessage`.
- `ui.web` draws on a canvas with a separate layer for accessibility. Inferred: password managers and autofill will not work well on such a login page.

### CONF-01 WebAuthn and passkeys

Affects FEAT-21, FEAT-57, FEAT-58, AUTH-EXE-36, AUTH-EXE-37, AUTH-EXE-43, AUTH-REQ-06, AUTH-REQ-07, AUTH-CRED-03, AUTH-CRED-04, PAGE-LOGIN-28 to PAGE-LOGIN-32, PAGE-JS-07, PAGE-JS-10, PAGE-JS-11. All are on by default in Keycloak.

Evidence: a browser gives access to security keys only through the JavaScript function `navigator.credentials`. Keycloak calls it in `webauthnRegister.js` and `webauthnAuthenticate.js`. HTML has no form control for it. The server side (CBOR, COSE, signatures) is possible in Blood.

Options:

1. Allow one small JavaScript file as an exception.
2. Serve Keycloak's own three files without changes, as third-party files with the Apache 2.0 license.
3. Ask the Blood project to add credentials to the `ui.web` host, and build these pages with it.
4. Build the server side only, and add the pages later.
5. Leave WebAuthn out and turn the feature off.

### CONF-02 Session status iframe

Affects HTTP-OIDC-20 to HTTP-OIDC-23, OIDC-LOGOUT-07, OIDC-DISC-10, PAGE-OTHER-02 to PAGE-OTHER-04.

Evidence: `login-status-iframe.html` answers `postMessage` calls from the application. Only a script can do that. `keycloak-js`, which is in another repository, uses the iframe by default through its setting `checkLoginIframe` (from its documentation). Current browsers block most third-party cookies, and the step 1 and 2 pages exist to detect that.

Options:

1. Allow Keycloak's script as an exception.
2. Leave out `check_session_iframe` from discovery, and answer the third-party cookie check with "not supported". This still needs `postMessage`; without an answer `keycloak-js` waits for its time limit. Applications can set `checkLoginIframe: false`.
3. Return 404 for these paths and document it.

### CONF-03 Admin console

Affects PAGE-ADMIN-01 to PAGE-ADMIN-18, HTTP-CONS, HTTP-UI.

Evidence: the console is a React application in `js/apps/admin-ui`. It only needs the admin REST API and OpenID Connect.

Options:

1. Server-rendered HTML from `skin`, without scripts. The flow editor and other interactive parts become plain forms.
2. A `ui.web` application. The JavaScript comes from an official package. Data must reach it without `fetch`, which the current host does not support.
3. Serve the unchanged Keycloak console as a third-party file. This gives the most equal result and breaks "Blood only".
4. No console; use the REST API, `kcadm` and exports.

### CONF-04 Account console

Affects PAGE-ACCT-01 to PAGE-ACCT-10, HTTP-ACCT.

Evidence: as CONF-03, in `js/apps/account-ui`. Its pages are simple forms and lists.

Options: the same four as CONF-03. Adding a security key also depends on CONF-01.

### CONF-05 Pages that send a form by themselves

Affects PAGE-LOGIN-41 (SAML POST), PAGE-OTHER-05 (`form_post`), PAGE-LOGIN-36 (front-channel logout), and logins at SAML identity providers.

Evidence: `OIDCRedirectUriBuilder.java` and `BaseSAML2BindingBuilder.java` write `<BODY Onload="document.forms[0].submit()">`. `saml-post-form.ftl` uses a script, with a button for browsers without scripts. The front-channel logout page uses a script to continue when the iframes are ready. Some clients read these pages without a browser and look only for the form.

Options:

1. Allow this one attribute as an exception.
2. Show a "Continue" button. The user clicks once more for each SAML POST login. Front-channel logout can use `<meta http-equiv="refresh">`.
3. Prefer bindings without a form, where the client allows it, and use the button in other cases.

### CONF-06 Small page scripts

Affects PAGE-JS-01 to PAGE-JS-06, PAGE-JS-08, PAGE-JS-09, PAGE-JS-12, PAGE-JS-13, and the waiting pages for OID4VP and credential offers.

Evidence: the scripts in PAGE-JS show the password, format numbers, add rows, check the password policy during typing, and notice a login in another tab. All of them only add comfort: the server checks everything again.

Options:

1. Use HTML and CSS only. Lists use buttons that reload the page. Waiting pages use `<meta http-equiv="refresh">`. The rest is lost.
2. Allow a small script file as an exception.

### CONF-07 reCAPTCHA

Affects AUTH-FORM-04, AUTH-FORM-05, AUTH-FLOW-09.

Evidence: `register.ftl` loads Google's script, and the token that the server checks comes from that script.

Options:

1. Allow the external script. The code is not ours, but the page contains a call to it.
2. Leave reCAPTCHA out. Realms that have it switched on must fail at import or show a clear error.
3. Offer another protection without scripts. This is new behaviour and not parity.

## Extensions

### CONF-08 JavaScript policies, mappers and authenticators

Affects FEAT-15, ADM-POL-09, PRV-SCRIPT-01 to PRV-SCRIPT-04.

Evidence: the `scripts` feature is a preview and off by default. It runs JavaScript in Nashorn from JAR files on the server. Blood has no JavaScript engine, and official packages do not include one.

Options:

1. Leave it out. An import that uses a script fails with a clear message.
2. Keep the definitions at import and refuse access when a script would run.
3. Write a JavaScript interpreter in Blood. This is a very large task.

### CONF-09 Java extensions

Affects PRV-SPI-01 to PRV-SPI-11, PRV-SRV-26, FEAT-55, PAGE-ADMIN-17, SAML-MSG-11, FED-UST for custom storage.

Evidence: 161 extension points accept Java classes from `providers/*.jar`. Hemlock has no Java runtime.

Options:

1. Leave it out. Customers must replace each extension.
2. Offer remote hooks over HTTP for chosen extension points, such as user storage and events.
3. Accept extensions as Blood source that is compiled into a custom image.
4. Run WebAssembly extensions. This needs a WebAssembly runtime in Blood, which does not exist in the official packages.

### CONF-10 Custom themes

Affects PAGE-THEME-02, PAGE-THEME-03, PRV-SRV-19, PRV-SRV-21, `loginTheme` and the other theme fields.

Evidence: customer themes are FreeMarker templates in a JAR or folder. Blood has no FreeMarker engine. Hemlock has no volumes, so a folder is also a problem.

Options:

1. Write a FreeMarker subset in Blood, and keep themes in the database or in a custom image.
2. Support only the parts that need no templates: CSS, images, messages and `theme.properties`.
3. Define our own templates. Customers must rewrite their themes.
4. Use only our theme, with colours and a logo from the quick theme feature.

## Networks and certificates

### CONF-11 Kerberos

Affects FEAT-32, FED-UST-02, FED-KRB-01 to FED-KRB-05, FED-LDAP-14, FED-LMAP-10, AUTH-EXE-06.

Evidence: Keycloak calls the GSSAPI of Java (`SPNEGOAuthenticator.java`). Blood has no Kerberos package. Server-side SPNEGO needs ASN.1, AES-CTS with HMAC, and the keytab format, and no network call. Password checks need the KDC protocol. Credential delegation needs more.

Options:

1. Write the accept side of SPNEGO in Blood: keytab from a secret, AES types only. No RC4 or DES.
2. As 1, with the KDC protocol for password checks.
3. Call the system library through FFI. The code is then not only Blood, and the package needs an FFI grant.
4. Leave Kerberos out, and keep LDAP.

### CONF-12 SSSD

Affects FED-UST-03.

Evidence: the provider calls the SSSD service over D-Bus and PAM on the same machine (`InfoPipe.java`, `PAM.java`). A container in Kubernetes has neither.

Options:

1. Leave it out; use LDAP for the same directory.
2. Write a D-Bus client and call PAM through FFI.

### CONF-13 Client certificates

Affects OIDC-CAUTH-04, OIDC-REQ-14, OIDC-DISC-44, OIDC-DISC-57, AUTH-EXE-33, AUTH-EXE-34, PRV-X509-01 to PRV-X509-08, ADM-EXEC-12, ADM-PROF-04, CFG-HTTP-06.

Evidence: `pkg/tls/README.md` says "No resumption, 0-RTT, client certificate authentication". Istio can ask for the certificate and send it in `X-Forwarded-Client-Cert`, which is the format of the `envoy` provider.

Options:

1. Support only the header providers. The gateway must ask for certificates and must delete the header from outside requests.
2. Add client certificates to a private copy of `pkg/tls`. We then maintain security code of others.
3. Ask the Blood project to add it, and use option 1 until then.

### CONF-14 Outbound client certificates

Affects CFG-SPI-13 (client key store of the HTTP client), CFG-DB-26 to CFG-DB-28, identity providers that use `tls_client_auth`, and OPER-SPEC-16.

Evidence: the same sentence in `pkg/tls/README.md` covers the client side.

Options:

1. Let the Istio egress gateway or sidecar add the certificate.
2. Extend `pkg/tls`, as in CONF-13.
3. Leave it out.

### CONF-15 TLS 1.2

Affects CFG-HTTP-08, CFG-HTTP-09, FED-LDAP, CFG-DB, mail in ADM-REALM-15, and all calls to identity providers, webhooks and CRLs.

Evidence: `pkg/tls/README.md` says "TLS 1.3 only". The default of `https-protocols` is `TLSv1.3,TLSv1.2`. Encrypted private keys are refused. Many LDAP and mail servers still offer only TLS 1.2 (inferred).

Options:

1. Accept TLS 1.3 only, and say so in the documentation.
2. Let Istio end inbound TLS and start outbound TLS. This does not help for STARTTLS in mail and LDAP.
3. Write TLS 1.2 in Blood. This is a large task with a high security risk.

### CONF-16 IPv6

Affects inbound connections.

Evidence: `pkg/http/README.md` says that the server listens on IPv4 addresses. Since Blood 0.0.29, `http` and `pg` also dial IPv6. Keycloak supports IPv6 and dual-stack clusters.

Options:

1. Support IPv4 clusters only.
2. Write our own dialer and listener on `std.sys.Net`, which has IPv6 sockets.
3. Ask the Blood project for IPv6.

### CONF-17 Missing algorithms

Affects OIDC-SIG, OIDC-JWE, SAML-SIG, DEF-KEY, AUTH-HASH.

Evidence: `std.crypto` has AES, AES-GCM, ChaCha20-Poly1305, Ed25519, X25519, SHA-1, SHA-2, SHA-3, MD5, HMAC, HKDF, PBKDF2, scrypt and Argon2. It has no RSA, no general ECDSA for tokens, no P-521, no Ed448, no AES-CBC and no DSA. `tls` has its own RSA-PSS and P-256 and P-384 code, but only for certificates. Blood's authors say that the crypto is pre-alpha and unaudited.

Options for the common algorithms (RSA, P-256, P-384, AES-CBC): `clot` has to contain them, because no login works without them. An independent audit is needed.

Options for the rare ones (P-521, Ed448, X448, `RSA1_5`, `RSA_SHA1`, `DSA_SHA1`, 3DES in old SAML):

1. Write all of them.
2. Write the ones that customers use, and refuse the others with a clear error.
3. Allow the weak ones only for checking old signatures, with a switch.

### CONF-18 FIPS mode

Affects FEAT-35, CFG-SEC-01, PRV-SRV-13.

Evidence: FIPS 140 needs a certified module. No Blood crypto is certified, and FFI to a certified library is not Blood code.

Options:

1. Leave it out, and refuse to start if `fips-mode` is on.
2. Call a certified library through FFI.

### CONF-28 Large request heads on the HTTPS port

Affects HTTP-RULE-11 and FED-KRB-01, on port 8443 only. Port 8080 takes the 65,535 bytes of Keycloak.

Evidence: Blood's server gives each connection 8,192 bytes and 32 lines for the head of a request, and has no setting for them. It also ends TLS itself, so Hemlock cannot read the head first, as it does on port 8080. Blood already has the limits for one connection (`Conn.with_limits`), but the server never calls it.

The change in Blood is in `pkg/http/h1/conn.blood`:

```blood
// Two more fields of `Config`, with the limits of today:
pub max_head: u64 = http.MAX_HEAD,
pub max_headers: u64 = http.MAX_HEADERS,

// `fresh_state`, which makes the state of every connection, uses them instead of 8192 and 32:
max_head: sat_u32(cfg.max_head), max_body: 0, max_headers: std.num.min(cfg.max_headers, 0xffff).to_u16(),
```

Hemlock then sets 98,318 bytes and 256 lines, as in `packages/heart/src/shunt.blood`. Inferred: nothing else has to change, because the server reads 4 KiB at a time and keeps what it has.

Options:

1. Propose the change to the Blood project, and keep a gateway in front until then.
2. End TLS in Hemlock with `pkg/tls`, as `lumen` does for outbound calls. This adds code that needs an audit.
3. Keep the limit, and say so in the documentation.

## Data and files

### CONF-19 Other databases

Affects CFG-DB, FEAT-67, OPER-SPEC-10.

Evidence: Keycloak supports PostgreSQL, MySQL, MariaDB, Oracle, SQL Server, TiDB and H2. The customer allows SQLite and PostgreSQL 19 only. Keycloak supports older PostgreSQL versions too. Blood has no clients for the others.

Options:

1. Refuse other values of `db` with a clear message, and document the move by realm export.
2. Also accept older PostgreSQL versions, if tests pass there.

### CONF-20 Existing Keycloak databases

Affects PRV-STORE, ADM-IMP-09, CFG-SPI-15 (`migration-export`).

Evidence: a normal Keycloak upgrade keeps the database. Keycloak has 75 entities with names from its history, and all its replicas use Infinispan for some state. A realm export contains users and their password hashes, but no sessions, events or lockouts.

Options:

1. Own schema, and move with an export and import. Users must log in again. `hemlock import` does it.
2. Own schema, with a tool that reads a Keycloak PostgreSQL database and copies everything. `hemlock migrate` does it, with sessions, events and lockouts.
3. Use Keycloak's table names and columns, so that Hemlock can start on an existing database. This limits our design.

### CONF-21 Infinispan and multi-site

Affects CFG-CACHE, FEAT-41, FEAT-43, PRV-CACHE, OPER-SPEC-12.

Evidence: all state goes in the database, so there is no Infinispan and no JGroups. Two active sites in Keycloak need an external Infinispan and a database that writes to both sites at once.

Options:

1. Accept the cache options and ignore them with a warning.
2. Refuse them.
3. Support two sites through the PostgreSQL cluster only.

### CONF-22 Files on the server

Affects options `log-file`, `log-syslog-*`, `vault=file`, `tls-config` files, `import-realm` folder, `openid-configuration-override`, AUTH-PWD-13 (password lists), JAR and theme folders.

Evidence: the rule is no volumes and no local files that another replica needs. Kubernetes secrets and config maps are read-only mounts, and a Keycloak user expects paths.

Options for each option:

1. Read it from the environment or from a read-only secret mount.
2. Keep it in the database and add a command to load it.
3. Leave it out, as [configuration.md](configuration.md) does for logs to files and to syslog.

### CONF-23 OpenTelemetry over gRPC

Affects CFG-TRC, CFG-TEL, OPER-SPEC-22.

Evidence: Keycloak's default is `tracing-protocol=grpc` with port 4317. The exporter in `pkg/otel` sends OTLP over HTTP only. `pkg/grpc` has a gRPC client over HTTP/2.

Options:

1. Support `http/protobuf` only and change the default to port 4318.
2. Send the spans with `pkg/grpc`.

### CONF-24 Java formats and small libraries

Affects DEF-KEY-10, CFG-KS, PRV-SRV-07, HTTP-CLI-34, HTTP-CLI-35, SAML-INST-05, SAML-INST-11, ADM-WF-01, FED-MAP-18.

Evidence: Blood has packages for ZIP (`pkg/zip`), YAML (`pkg/yaml`) and HTML templates (`pkg/html`), and none for ASN.1, X.509 creation, PKCS#12, JKS, XPath, SMTP or LDAP. Each has a place on the wire: key store download, installation ZIP files, workflows in YAML, the XPath mapper, email and LDAP.

Options:

1. Write each one in the package that needs it, and only the needed part.
2. Write PKCS#12 but not JKS, because Java itself moved to PKCS#12.
3. Leave out the rare ones: JKS, XPath, the Docker Compose ZIP.

### CONF-25 Regular expressions

Affects ADM-VAL-05, ADM-POL-07, AUTH-EXE-13, AUTH-PWD-10, CFG-ACC-03, FED-MAP-06, FED-MAP-07, OIDC-CAUTH-04.

Evidence: Keycloak uses `java.util.regex`. `pkg/regex` has one engine without backtracking and one PCRE engine with backreferences and lookaround. Java-only syntax, such as class intersection `[a-z&&[^b]]`, may differ (not checked).

Options:

1. Use the PCRE engine with its work limit, and refuse unknown syntax when the setting is saved.
2. Translate Java syntax before compiling.

### CONF-26 Names of configuration options

Affects all CFG rows, OPER-SPEC-03 and OPER-SPEC-04.

Decision, 2027-01-02: accept Keycloak environment names and values. Warn once per variable, naming the replacement but never the value. `HEMLOCK_*` takes precedence. Unsupported options get a warning. A bad value or a different database stops the start. Kubernetes service links are not settings.

The operator passes `additionalOptions` in Keycloak's format. `hemlock start --help` lists the native names. See [Change the settings](../deployment.md#change-the-settings).

### CONF-27 Swagger UI

Affects PAGE-OTHER-06, option `openapi-ui-enabled`.

Evidence: Swagger UI is a JavaScript application. The API description itself is JSON or YAML and has no conflict.

Options:

1. Serve only the description.
2. Serve a plain HTML list of the operations.
