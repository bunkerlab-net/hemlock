#!/bin/sh
# Writes src/healthy_*.blood from the baselines of keycloak-config-cli.
#
# Blood cannot embed files, so each baseline becomes a string constant. Members that normalization
# never compares are left out, which halves the size and keeps generated keys out of the repository.
#
# Usage: healthy-tissue.sh KEYCLOAK_CONFIG_CLI_CHECKOUT
set -eu

baselines=$1/src/main/resources/baseline
src=$(cd "$(dirname "$0")/../src" && pwd)
ignored='.id, .components, .users, .defaultRole, .clientProfiles, .clientPolicies, .privateKey, .publicKey, .certificate, .codeSecret, .clients[].id, .clientScopes[].id, .clientScopes[].protocolMappers[]?.id, .clients[].protocolMappers[]?.id, .authenticationFlows, .authenticatorConfig, (.roles.realm[], .roles.client[][] | .id, .containerId)'

# One JSON object as a constant, with a line for each member.
constant() {
    printf '\npub const %s: str = "{\n' "$1"
    jq -r "$2"' | to_entries | map("\(.key | tojson):\(.value | tojson)") | join(",\n")' "$3" |
        sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\$/$$/g'
    printf '}"\n'
}

for directory in "$baselines"/*; do
    version=$(basename "$directory")
    # These are the baseline of 26.4.0 in another order.
    case $version in 26.5.5 | 26.5.7) continue ;; esac
    name=$(printf '%s' "$version" | tr . _)
    {
        printf '/// What a new realm and a new client look like in Keycloak %s.\n' "$version"
        printf '///\n/// Made by scripts/healthy-tissue.sh from the baselines of keycloak-config-cli, Apache-2.0.\nnamespace suture\n'
        constant "REALM_$name" "del($ignored)" "$directory/realm/realm.json"
        constant "CLIENT_$name" . "$directory/client/client.json"
    } >"$src/healthy_$name.blood"
done
