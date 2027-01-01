#!/usr/bin/env bash
# Prints what to give to `blood test`, one line for each run. Blood keeps its memory until a run ends, and all tests in
# one run need more than the 16 GB of a GitHub runner. Each line here needs less than 13 GB, with four processors and an empty store.
#
# Test files of `heart` and packages that nothing here names go into the last line of each, so no test is left out. When one of the lines gets too large, split it, and change the matrix in .github/workflows/check.yaml.
#
# Usage: scripts/test-parts.sh [PACKAGE...], for example: scripts/test-parts.sh packages/vein packages/heart
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$#" -eq 0 ]; then set -- packages/*; fi
providers=() saml=() links=() entry=() errands=() walks=() people=() grants=() server=() protocols=() admin=() others=()

has_tests() { grep -qsE '^[[:space:]]*test "' "$@"; }

for package in "$@"; do
    case "$package" in
        packages/heart)
            for file in packages/heart/src/*_tests.blood; do
                if ! has_tests "$file"; then continue; fi
                case "$(basename "$file" _tests.blood)" in
                    graft) providers+=("$file") ;;
                    graft_farewell | graft_saml | graft_saml_* | graft_seal | graft_vault) saml+=("$file") ;;
                    graft_*) links+=("$file") ;;
                    chamber | circulation | door | entrance | greeter | key | proof) entry+=("$file") ;;
                    courier | link | link_race | realm) errands+=("$file") ;;
                    siege | ticket | trial | walk) walks+=("$file") ;;
                    account | account_guard | certificate | organization | organization_entry) people+=("$file") ;;
                    authzen | directory | registry | scim | uma | uma_grant) grants+=("$file") ;;
                    *) server+=("$file") ;;
                esac
            done
            ;;
        packages/antigen | packages/vein) protocols+=("$package") ;;
        packages/serum) admin+=("$package") ;;
        *) if has_tests "$package"/src/*_tests.blood; then others+=("$package"); fi ;;
    esac
done

for line in "${providers[*]}" "${saml[*]}" "${links[*]}" "${entry[*]}" "${errands[*]}" "${walks[*]}" "${people[*]}" "${grants[*]}" "${server[*]}" "${protocols[*]}" "${admin[*]}" "${others[*]}"; do
    if [ -n "$line" ]; then echo "$line"; fi
done
