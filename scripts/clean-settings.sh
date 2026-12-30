# shellcheck shell=bash
# Source this before a script starts a server: . scripts/clean-settings.sh
# It drops every HEMLOCK_* setting of the shell. The server would take them too, and then a run would say
# something about the shell and not about the code.
for inherited in $(compgen -A export HEMLOCK_); do unset "$inherited"; done
unset inherited
