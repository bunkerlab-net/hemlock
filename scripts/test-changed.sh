#!/usr/bin/env bash
# Runs the tests that reach the given files. CI runs all of them.
#
# Usage: scripts/test-changed.sh FILE...
set -euo pipefail
cd "$(dirname "$0")/.."

targets=()
for file in "$@"; do
    # The compiler has already checked that nothing needs a deleted file.
    if [ ! -e "$file" ]; then continue; fi
    case "$file" in
        # These can change what any test does.
        package.lock | workspace.blood | */package.blood) exec blood test ;;
        packages/*/src/*.blood) targets+=("$file") ;;
        *.md | */NOTICE) ;;
        # Tests read this file while they run, which the compiler cannot see.
        packages/*) targets+=("$(cut -d/ -f1,2 <<< "$file")") ;;
    esac
done
if [ "${#targets[@]}" -eq 0 ]; then exit 0; fi

# `blood test` exits with 2 when no test reaches the files, which is fine, but also when code does not
# compile. Only its message tells the two apart.
code=0
output=$(blood test --all-reaching "${targets[@]}" 2>&1) || code=$?
printf '%s\n' "$output"
if [ "$code" -eq 2 ] && [[ $output == *"refused : no matching tests"* ]]; then exit 0; fi
exit "$code"
