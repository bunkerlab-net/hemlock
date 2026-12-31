#!/usr/bin/env bash
# Runs a command when no other one holds this machine's lock for heavy work. A test run or a build over several
# packages takes up to 10 GB of memory, and two at once can bring a machine down.
#
# Usage: scripts/heavy.sh COMMAND [ARGUMENT...], for example: scripts/heavy.sh blood test packages/vein
set -euo pipefail

# Without this, a commit inside of the lock would wait for its own hook.
if [ -n "${HEAVY_LOCK_HELD:-}" ] || ! command -v flock > /dev/null; then exec "$@"; fi
export HEAVY_LOCK_HELD=1

# Test databases can be large, and /tmp is often a part of the memory with a limit for each user.
export TMPDIR="${TMPDIR:-/var/tmp}"

# With a memory limit of its own, a run that needs too much ends alone and leaves the terminal alive.
limit=()
scope=(systemd-run --user --scope --quiet --collect --property MemoryMax=12G)
if [ -z "${GITHUB_ACTIONS:-}" ] && "${scope[@]}" true 2> /dev/null; then limit=("${scope[@]}"); fi

# Projects with the same script share this file, whichever repository they are in.
exec flock "${XDG_RUNTIME_DIR:-/tmp}/heavy.lock" "${limit[@]}" "$@"
