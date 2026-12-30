# Hemlock

Hemlock is Keycloak 26.8.4 reimplemented in Blood. Read `docs/architecture.md` before you change code: its rules are requirements.

- In a new checkout or worktree, run `mise install` and `blood pkg fetch` first.
- This is a Blood workspace (`workspace.blood`, with packages in `packages/*`). Run `blood guide` for syntax, `blood guide std` for the standard library, and `blood guide list` for all topics.
- After edits, run `blood check`, `scripts/lint.sh` and `scripts/test-changed.sh FILE...`, which runs the tests of the packages that those files belong to. The commit hook does the same, and CI runs all tests.
- `scripts/lint.sh` accepts no finding of `blood lint`, not even advice. Fix the cause. Don't allow a rule in `blood-lint.json`.
- Tests that need PostgreSQL have `@tag("postgres")` and call `vial.postgres()?`, and those that need another server have `@tag("outside")` and call `vial.outside(...)?`. They fail when it is missing, so a plain `blood test` needs `--skip-tag postgres,outside`. `scripts/test-marrow.sh` brings PostgreSQL.
- Tests must be fast, because everybody waits for them. A test takes less than a second on an idle machine, and `blood test PACKAGE --slowest 10` shows which ones don't. Blood runs a package's tests at the same time, so one slow test holds up all. A test build is not optimized, so one new RSA key costs 2 seconds, a signature with it 10 ms, and a password hash with real iterations half a second. Use a stored key, ES256, few iterations, `vial.sqlite` and `vial.SteadyPrimes`, and measure large data in a script outside of the tests. If a check really needs more, give its test `@tag("slow")`: the commit hook skips it, and CI runs it.
- Whatever reads data from outside comes with a target: a test with `@tag("fuzz")` that damages valid input with the generators of `vial.venom` and compares more than "it does not trap". CI runs only its fixed seeds, because the logs are public; run `scripts/fuzz.sh TARGET 5m` on your own machine, and publish an input that ends the server only after its fix is on `master`.
- Keycloak's source is the specification. Clone tag `26.8.4` into `.tmp/ref/keycloak` and read the Java class before you write its Blood equivalent.
- One test run or build over several packages takes up to 10 GB of memory. Start each one with `scripts/heavy.sh`, which waits until nothing else on this machine runs one, and ends a run that needs more than 12 GB. The commit hook and `scripts/test-marrow.sh` do that by themselves. They also split the tests into several runs, as `scripts/test-parts.sh` says, because Blood frees no memory before a run ends. CI gives each part a runner of its own.
- Put scratch work and git worktrees in `.tmp/`, which Git ignores. After `git worktree remove`, Blood automatically clears the worktree's cache once it has been idle for an hour. `blood cache prune --dry-run` shows what it can free.
- Keep history linear. Bring a branch in by cherry-pick or squash, never with a merge commit.
- Name Docker images in full, such as `docker.io/postgres:19-alpine`, and prefer Alpine images. In workflows and the Dockerfile, pin images to a digest and GitHub Actions to a commit SHA.
- Text files are UTF-8 with `\n` line endings, no trailing whitespace, and a final newline. `hk check --all` verifies this.
