# shellcheck shell=bash
# Source this before a script starts a server: . scripts/clean-settings.sh
# Inherited server settings must not affect a test or comparison.
for prefix in HEMLOCK_ KC_ KCKEY_ KCRAW_ KEYCLOAK_; do
    for inherited in $(compgen -A export "$prefix"); do unset "$inherited"; done
done
unset inherited prefix
