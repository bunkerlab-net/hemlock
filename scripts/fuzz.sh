#!/usr/bin/env bash
# Gives damaged input to everything that reads data from outside, for as long as you like. A test with the tag `fuzz` is
# such a target, and `packages/vial/src/venom.blood` has the generators.
#
# Only for your own machine: the logs of CI are public, and an input that ends the server must not be in one before its
# fix is on `master`. CI runs each target with a few fixed seeds, like any other test.
#
# Usage: scripts/fuzz.sh [TARGET] [TIME], for example: scripts/fuzz.sh clot 10m
#   TARGET  a package, or a part of the name of a test. Everything if it is missing or `all`.
#   TIME    for each package, such as 90s, 10m or 2h. One minute if it is missing.
# FUZZ_SEED sets the first seed, which is random otherwise. Findings go to .tmp/fuzz/, and the script ends with status 1.
set -euo pipefail
cd "$(dirname "$0")/.."

target=${1:-all}
time=${2:-60s}
case "$time" in
    *h) seconds=$((${time%h} * 3600)) ;;
    *m) seconds=$((${time%m} * 60)) ;;
    *) seconds=${time%s} ;;
esac

packages=() only=()
if [ "$target" != all ] && [ -d "packages/${target#packages/}" ]; then
    packages=("packages/${target#packages/}")
else
    if [ "$target" != all ]; then only=(-k "$target"); fi
    for package in packages/*; do
        # The name of a target is on the line after its tag.
        named=$(grep -rhA1 --include='*_tests.blood' '^@tag("fuzz")' "$package/src" | grep -F 'test "' | grep -F "${only[1]:-}" || true)
        if [ -n "$named" ]; then packages+=("$package"); fi
    done
fi
if [ "${#packages[@]}" -eq 0 ]; then echo "No target has '$target' in its name." >&2 && exit 2; fi

# A third of the processors and a memory limit, because this takes long and others want to work. The slot keeps the next
# `blood test` in this folder from ending it.
jobs=$((($(nproc) + 2) / 3))
run=(nice -n 19)
scope=(systemd-run --user --scope --quiet --collect --property "MemoryMax=${FUZZ_MEMORY:-3G}" --property "CPUQuota=$((jobs * 100))%")
if "${scope[@]}" true 2> /dev/null; then run=("${scope[@]}" "${run[@]}"); fi
export HEMLOCK_FUZZ=1 BLOOD_TEST_TIMEOUT_MS=3600000 BLOOD_NO_VERDICT_CACHE=1 BLOOD_JOBS="$jobs"

# On many systems `/tmp` is in memory, and the databases of a long run would fill it.
export TMPDIR="$PWD/.tmp/fuzz/tmp"
mkdir -p "$TMPDIR"
found=0

# Runs the targets of a package once, and says how to see each finding again.
round() {
    local log code=0
    log=".tmp/fuzz/$(basename "$1")-$(date +%Y%m%d-%H%M%S).log"
    "${run[@]}" blood --slot fuzz test "$1" --tag fuzz "${only[@]}" "${@:2}" > "$log" 2>&1 || code=$?
    if grep -q '^  fail ' "$log"; then
        found=1
        echo "Found something. All of it is in $log:"
        grep -E '^  fail |rerun:' "$log" | cut -c1-600
    elif [ "$code" -ne 0 ] && ! grep -q 'host effects require native execution' "$log"; then
        found=1
        echo "Could not run, see $log:"
        tail -n 5 "$log" | cut -c1-600
    else
        grep -E '^  pass cases=' "$log" | sort | uniq -c || true
        rm "$log"
    fi
}

for package in "${packages[@]}"; do
    start=${FUZZ_SEED:-$((RANDOM * 32768 * 1000 + RANDOM))}
    echo "$package: $seconds seconds, first seed $start"
    # The fixed seeds, and the tests that measure how long a long input takes.
    round "$package" --release
    # Seeds run fast and blind. The last quarter of the time goes to the interpreter, which looks for new branches and makes
    # its findings short. It cannot run targets that need files or a database.
    count=1000
    began=$SECONDS
    while [ $((SECONDS - began)) -lt $((seconds * 3 / 4)) ]; do
        before=$SECONDS
        round "$package" --release --engine native --seeds "$start:$count"
        start=$((start + count))
        took=$((SECONDS - before + 1))
        # A round takes a few minutes at most, because Blood keeps its memory until one ends.
        if [ "$took" -lt 100 ]; then count=$((count * 3)); elif [ "$took" -gt 300 ]; then count=$((count / 2)); fi
    done
    round "$package" --fuzz "$((seconds / 4 + 1))s"
    echo "$package: seeds up to $start"
done
exit "$found"
