#!/usr/bin/env bash
# Fails when `blood lint` finds anything in the server or the consoles. Its own exit code is 0 while only advice is left.
set -euo pipefail
cd "$(dirname "$0")/.."

failed=0
for workspace in . console; do
    # A store belongs to one workspace, so the consoles need their own where `BLOOD_DB` names one, as in CI.
    if [ "$workspace" = console ] && [ -n "${BLOOD_DB:-}" ]; then export BLOOD_DB="$BLOOD_DB-console"; fi
    # The report of a run that could not finish has no `count`, which is not 0 either.
    if (cd "$workspace" && blood lint --json || true) | jq -e '.count == 0' > /dev/null; then continue; fi
    (cd "$workspace" && blood lint) || true
    failed=1
done
if [ "$failed" -ne 0 ]; then echo "blood lint found something or could not run, see above. Fix the cause, and don't allow the rule." >&2; fi
exit "$failed"
