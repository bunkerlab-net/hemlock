# Hemlock

Hemlock is Keycloak 26.8.4 reimplemented in Blood. Read `docs/architecture.md` before you change code: its rules are requirements.

- In a new checkout or worktree, run `mise install` and `blood pkg fetch` first.
- This is a Blood workspace (`workspace.blood`, with packages in `packages/*`). Run `blood guide` for syntax, `blood guide std` for the standard library, and `blood guide list` for all topics.
- After edits, run `blood check` and `scripts/test-changed.sh FILE...`, which runs the tests of the packages that those files belong to. The commit hook does the same. CI runs all tests, and so does `blood test`.
- Tests must be fast, because everybody waits for them. A test takes less than a second on an idle machine, and `blood test PACKAGE --slowest 10` shows which ones don't. Blood runs a package's tests at the same time, so one slow test holds up all. A test build is not optimized, so one new RSA key costs 2 seconds, a signature with it 10 ms, and a password hash with real iterations half a second. Use a stored key, ES256, few iterations, `vial.sqlite` and `vial.SteadyPrimes`, and measure large data in a script outside of the tests. If a check really needs more, give its test `@tag("slow")`: the commit hook skips it, and CI runs it.
- Keycloak's source is the specification. Clone tag `26.8.4` into `.tmp/ref/keycloak` and read the Java class before you write its Blood equivalent.
- One test run or build over several packages takes up to 10 GB of memory. Start each one with `scripts/heavy.sh`, which waits until nothing else on this machine runs one, and ends a run that needs more than 12 GB. The commit hook and `scripts/test-marrow.sh` do that by themselves. They also split the tests into several runs, as `scripts/test-parts.sh` says, because Blood frees no memory before a run ends. CI gives each part a runner of its own.
- Put scratch work and git worktrees in `.tmp/`, which Git ignores. Blood keeps up to 5 GB for each worktree in `~/.cache/blood/v1/ws`, and `git worktree remove` leaves it there. This frees it, with the full path of the removed worktree: `grep -lF '"physical_path":"/PATH"' ~/.cache/blood/v1/ws/*/origin | xargs -r dirname | xargs -r rm -r`
- Keep history linear. Bring a branch in by cherry-pick or squash, never with a merge commit.
- Name Docker images in full, such as `docker.io/postgres:19-alpine`, and prefer Alpine images. In workflows and the Dockerfile, pin images to a digest and GitHub Actions to a commit SHA.
- Text files are UTF-8 with `\n` line endings, no trailing whitespace, and a final newline. `hk check --all` verifies this.
