#!/usr/bin/env bash
# shellcheck disable=SC1091
. scripts/clean-settings.sh
# Source after installing a trap that calls stop_directory. Supplies ldap and ldap_port.
start_directory() {
    local count=$1 image=docker.io/vegardit/openldap:2.6.10@sha256:d078a8fce6a7eb9f5c99a09d0fe03688cee08acd1e9197943dcccc9982028820
    [[ $count =~ ^[1-9][0-9]*$ ]] || return 1
    ldap=$(docker run -d --rm --init --memory 1g -p 127.0.0.1::389 --entrypoint sleep "$image" 1800)
    docker cp --quiet scripts/openldap-people.sh "$ldap:/people.sh"
    docker exec -d "$ldap" sh -c "sh /people.sh $count > /people.log 2>&1"
    for _ in $(seq 240); do
        if docker exec "$ldap" bash -c ': < /dev/tcp/127.0.0.1/389' 2>/dev/null; then
            # shellcheck disable=SC2034 # Both callers read it.
            ldap_port=$(docker port "$ldap" 389/tcp | sed -n '1s/.*://p')
            return
        fi
        sleep 0.5
    done
    echo 'OpenLDAP did not start' >&2
    return 1
}
stop_directory() {
    if [[ -n ${ldap:-} ]]; then
        docker unpause "$ldap" >/dev/null 2>&1 || true
        docker stop --time 2 "$ldap" >/dev/null 2>&1 || true
    fi
}
