#!/usr/bin/env bash
# Compiles everything, and runs the tests of the packages that the given files and those that Git is
# about to delete belong to. Finding the tests of other packages that a change reaches takes Blood most
# of a minute, so that is left to CI. CI also runs the tests with the tag `slow`.
#
# Usage: scripts/test-changed.sh FILE...
set -euo pipefail
cd "$(dirname "$0")/.."

# hk does not mention deleted files, and leaves out a step that has no others.
mapfile -t deleted < <(git diff --cached --name-only --no-renames --diff-filter=D)

declare -A packages=()
compile=false
for file in "$@" "${deleted[@]}"; do
    case "$file" in
        *.md | */NOTICE) ;;
        package.lock | workspace.blood) compile=true ;;
        packages/*)
            compile=true
            package=$(cut -d/ -f1,2 <<< "$file")
            if [ -d "$package" ]; then packages[$package]=1; fi
            ;;
    esac
done
if $compile; then blood check; fi
if [ "${#packages[@]}" -eq 0 ]; then exit 0; fi

# `blood test` exits with 2 when a package has no tests, which is fine, but also when code does not
# compile. Only its message tells the two apart. The time limit for one test is that of CI, because
# others may use the processor at the same time.
left_out=slow,outside
if [ -z "${HEMLOCK_TEST_PG_URL:-}" ]; then left_out+=,postgres; fi
if [ ! -d "${HEMLOCK_KEYCLOAK_SRC:-.tmp/ref/keycloak}" ]; then left_out+=,keycloak; fi
echo "Leaving out tests with a tag of: $left_out"
mapfile -t parts < <(scripts/test-parts.sh "${!packages[@]}")
for part in "${parts[@]}"; do
    read -ra targets <<< "$part"
    code=0
    output=$(scripts/heavy.sh blood test "${targets[@]}" --skip-tag "$left_out" --timeout 120 2>&1) || code=$?
    printf '%s\n' "$output"
    if [ "$code" -eq 2 ] && [[ $output == *"refused : no matching tests"* ]]; then continue; fi
    if [ "$code" -ne 0 ]; then exit "$code"; fi
done
