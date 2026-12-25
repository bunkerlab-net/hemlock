#!/usr/bin/env bash
# Compiles, and runs the tests that reach the given files and those that Git is about to delete. CI
# runs all tests.
#
# Usage: scripts/test-changed.sh FILE...
set -euo pipefail
cd "$(dirname "$0")/.."

# hk does not mention deleted files, and leaves out a step that has no others.
mapfile -t deleted < <(git diff --cached --name-only --no-renames --diff-filter=D)

targets=()
compile=false
all=false
for file in "$@" "${deleted[@]}"; do
    case "$file" in
        package.lock | workspace.blood | packages/*) compile=true ;;
    esac
    case "$file" in
        # These can change what any test does.
        package.lock | workspace.blood | */package.blood) all=true ;;
        # The compiler has already checked that nothing needs a deleted source file.
        packages/*/src/*.blood) if [ -e "$file" ]; then targets+=("$file"); fi ;;
        *.md | */NOTICE) ;;
        # Tests read this file while they run, which the compiler cannot see, even if it is deleted.
        packages/*)
            package=$(cut -d/ -f1,2 <<< "$file")
            if [ -d "$package" ]; then targets+=("$package"); fi
            ;;
    esac
done
if $compile; then blood check; fi
# As in CI, where machines are slow. Here, others may use the processor at the same time.
limit=(--timeout 120)
if $all; then exec blood test "${limit[@]}"; fi
if [ "${#targets[@]}" -eq 0 ]; then exit 0; fi

# `blood test` exits with 2 when no test reaches the files, which is fine, but also when code does not
# compile. Only its message tells the two apart.
code=0
output=$(blood test --all-reaching "${targets[@]}" "${limit[@]}" 2>&1) || code=$?
printf '%s\n' "$output"
if [ "$code" -eq 2 ] && [[ $output == *"refused : no matching tests"* ]]; then exit 0; fi
exit "$code"
