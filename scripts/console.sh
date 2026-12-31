#!/usr/bin/env bash
# Build with the compiler and linker in console/sdk/mise.lock. Only regeneration needs LLVM.
set -euo pipefail
cd "$(dirname "$0")/.."

assets=packages/hemlock/src/consoles
source_hash=$(
    git ls-files --cached --others --exclude-standard -- console scripts/console.sh mise.lock mise.toml |
        LC_ALL=C sort | while IFS= read -r file; do
            [[ -f $file ]] || continue
            printf '%s ' "$file"
            git hash-object "$file"
        done | git hash-object --stdin
)
case "${1:-}" in
    --test)
        # These tests link the desktop libraries of the machine, which the Clang from mise doesn't see.
        if [ -x /usr/bin/clang ]; then export BLOOD_CC=/usr/bin/clang; fi
        cd console
        blood pkg fetch
        # In a commit hook of a linked worktree, Git takes the current folder for the root.
        git -C .. diff --exit-code -- console/package.lock
        blood check
        blood test account
        blood test office
        exit 0 ;;
    --sources)
        grep -qx "// Sources: $source_hash" "$assets/index.blood" && exit 0
        echo 'Run scripts/console.sh after changing the console.' >&2
        exit 1 ;;
    --check|'') ;;
    *) echo 'usage: scripts/console.sh [--sources|--check|--test]' >&2; exit 2 ;;
esac

mkdir -p .tmp
work=$(mktemp -d "$PWD/.tmp/console.XXXXXXXX")
trap 'rm -r "$work"' EXIT
mkdir "$work/files" "$work/packed"
(
    cd console
    # The SDK's linker must never shadow the native linker in another shell.
    sdk_home="$PWD/../.tmp/sdk"
    (cd sdk && MISE_DATA_DIR="$sdk_home" mise install --locked github:WebAssembly/wasi-sdk)
    blood pkg fetch
    git diff --exit-code package.lock
    sdk=$(cd sdk && MISE_DATA_DIR="$sdk_home" mise where github:WebAssembly/wasi-sdk)
    bin=("$sdk"/*/bin)
    cc="${bin[0]}/clang"
    ld="${bin[0]}/wasm-ld"
    ui=$(blood pkg info ui | awk '/^ *cached:/ {print $2}')
    web=$(blood pkg info ui.web | awk '/^ *cached:/ {print $2}')
    cp "$ui/linux/shaders.wgsl.inc" "$work/files/ui.wgsl"
    cp "$web"/js/{abi,editor,host,render,trap,window}.js bridge.js surface.css "$work/files/"
    for module in account admin; do
        name=$module
        if [[ $module == account ]]; then name=surface; fi
        CC="$cc" BLOOD_WASM_LD="$ld" PATH="${bin[0]}:$PATH" ../scripts/heavy.sh blood build "$module" --emit cdylib --target wasm32-unknown-unknown --release --opt z -o "$work/files/$name.wasm"
    done
    blood build press.main -o "$work/press"
)
(
    cd "$work/files"
    export LC_ALL=C
    files=(./*)
    "$work/press" . "$work/packed" "$source_hash" "${files[@]#./}"
)
if [ "${1:-}" = --check ]; then
    diff -rq "$assets" "$work/packed"
else
    mkdir -p "$assets"
    rm -f "$assets"/part_*.blood
    cp "$work"/packed/*.blood "$assets/"
fi
