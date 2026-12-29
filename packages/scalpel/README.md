# scalpel

`scalpel` has the commands that administrators run from a shell. `hemlock admin` does what `kcadm.sh` does, and `hemlock registration` does what `kcreg.sh` does. `bootstrap-admin`, `show-config`, `completion` and `update-compatibility` need no running server.

It is a library. `packages/hemlock` hands the arguments over and returns the exit code.

## Use your scripts

A script for `kcadm.sh` or `kcreg.sh` works if you change the name of the program:

```sh
hemlock admin config credentials --server https://id.example.org --realm master --user admin
hemlock admin create users -r shop -s username=ann -s enabled=true -i
hemlock admin get users -r shop --fields username,email --format csv --noquotes
hemlock registration create -s clientId=shop -t "$TOKEN"
```

- The options, the output, the messages and the exit codes are the same: 0 for success, 1 for a failure and 2 for wrong arguments. The help texts are ours.
- The session is in the same file, `~/.keycloak/kcadm.config` or `~/.keycloak/kcreg.config`, so a session of one program goes on in the other. Only the owner can read the file. It has tokens and the secret of a client, but no password of a user.
- `KC_CLI_PASSWORD`, `KC_CLI_CLIENT_SECRET` and the prompts keep secrets out of the process list. A prompt needs a terminal.
- Requests go through `cannula`. The proxy variables, `HEMLOCK_TRUSTSTORE_PATHS` and the `HEMLOCK_SPI_CONNECTIONS_HTTP_CLIENT__DEFAULT__*` settings count here too. Without them a command waits up to 10 minutes for the next part of an answer, and an answer can have 1 GB.
- `hemlock admin` also takes a full URL in place of a path. It has to be on the server of the session or on the one of `--admin-root`, unless you send your own `Authorization` header.

`scripts/compare-scalpel.sh` runs the same commands with both programs, each against its own server, and compares everything. `scripts/compare-exports.sh` does the same for `hemlock export` and `hemlock import`, with the same files for both.

## Differences

- **Certificates and keys are PEM files.** `--truststore` and `--keystore` can't read Java key stores. Convert them with `keytool` or `openssl`. The options for their passwords have no effect, and there is no prompt for them.
- **`--insecure` is refused** for `https`, because the TLS code always checks the certificate of a server. Name the certificate in `--truststore` instead.
- **`$HOME` decides where the file is.** Java asks the system for the home of the user.
- **`-x` shows the whole answer of the server** in place of a Java stack trace.
- `get-roles` with the options for a login logs in once, and `-s 'protocolMappers=[{...}]'` works for `hemlock registration` too.
- **Redirects aren't followed.** Name the final address in `--server`, or allow redirects for reads with `HEMLOCK_SPI_CONNECTIONS_HTTP_CLIENT__DEFAULT__ALLOW_REDIRECTS=true`.
- `--v2` ends with an error. It needs the client API v2, which the server doesn't have yet.

## Files

| File | Has |
|---|---|
| `tray.blood` | The parser, with the rules and messages of the original, and the layout of the help |
| `instruments.blood` | The table of all commands and options. The parser, the help and the shell completion read it |
| `chart.blood`, `grip.blood`, `wire.blood` | The file with the session, the login, and the requests |
| `incise.blood`, `roles.blood` | The commands of `hemlock admin` |
| `registry.blood`, `mold.blood` | The commands of `hemlock registration`, and the types of the members of a client |
| `stitch.blood`, `leaf.blood` | `--set` and `--delete`, and JSON, filters and comma-separated values |
| `theatre.blood`, `forecast.blood` | The commands without a server |

To add an option, add a line to `instruments.blood` and read it with `tray.text`, `tray.is_on` or `tray.all`.
