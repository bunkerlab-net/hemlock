#!/usr/bin/env bash
# Runs a command when no other worktree of this repository runs one. A test run or a build over several
# packages takes up to 10 GB of memory, and two at once can bring a machine down.
#
# Usage: scripts/heavy.sh COMMAND [ARGUMENT...], for example: scripts/heavy.sh blood test packages/vein
set -euo pipefail

# Without this, a commit inside of the lock would wait for its own hook.
if [ -n "${HEAVY_LOCK_HELD:-}" ] || ! command -v flock > /dev/null; then exec "$@"; fi
export HEAVY_LOCK_HELD=1
exec flock "$(git rev-parse --path-format=absolute --git-common-dir)/heavy.lock" "$@"
