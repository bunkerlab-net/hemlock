# Hemlock

Hemlock is Keycloak 26.8.4 reimplemented in Blood. Read `docs/architecture.md` before you change code: its rules are requirements.

- This is a Blood workspace (`workspace.blood`, with packages in `packages/*`). Run `blood guide` for syntax, `blood guide std` for the standard library, and `blood guide list` for all topics.
- After edits, run `blood check` and `scripts/test-changed.sh FILE...`, which runs only the tests that reach those files. The commit hook does the same. CI runs all tests, and so does `blood test`.
- Keycloak's source is the specification. Clone tag `26.8.4` into `.tmp/ref/keycloak` and read the Java class before you write its Blood equivalent.
- Put scratch work and git worktrees in `.tmp/`, which Git ignores.
- Keep history linear. Bring a branch in by cherry-pick or squash, never with a merge commit.
- Name Docker images in full, such as `docker.io/postgres:19-alpine`, and prefer Alpine images. In workflows and the Dockerfile, pin images to a digest and GitHub Actions to a commit SHA.
- Text files are UTF-8 with `\n` line endings, no trailing whitespace, and a final newline. `hk check --all` verifies this.
