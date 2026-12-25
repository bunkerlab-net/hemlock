#!/usr/bin/env bash
# Builds the release binary for this machine's system, tries it, and packs it for people to download.
#
# Usage: scripts/build-binary.sh VERSION
#
# Writes target/dist/hemlock-VERSION-TRIPLE.zip. On Linux the binary is static, so it runs on every
# distribution. That needs the package musl-tools or musl-dev.
set -euo pipefail

version=${1:?Usage: scripts/build-binary.sh VERSION}
cd "$(dirname "$0")/.."

case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) triple=x86_64-unknown-linux-musl ;;
    Linux-aarch64) triple=aarch64-unknown-linux-musl ;;
    Darwin-arm64) triple=aarch64-apple-darwin ;;
    *) echo "No release binary for $(uname -s) on $(uname -m)" >&2; exit 1 ;;
esac

work=$(mktemp -d)
server=
trap 'if [ -n "$server" ]; then kill -KILL "$server" 2>/dev/null || true; fi; rm -rf "$work"' EXIT

# Without this the compiler uses every instruction of the machine that builds.
BLOOD_CPU=generic blood build hemlock.main --release --target "$triple" -o "$work/hemlock"
strip "$work/hemlock"
if [[ $triple == *-darwin ]]; then
    # Stripping breaks the signature that macOS requires.
    codesign --force --sign - "$work/hemlock"
else
    readelf -l "$work/hemlock" > "$work/headers"
    if grep -q INTERP "$work/headers"; then
        echo "The binary is not static" >&2
        exit 1
    fi
fi

own=$("$work/hemlock" --version)
echo "$own"
if [[ $version != "${own#hemlock }"* ]]; then
    echo "The binary calls itself \"$own\", so it cannot be released as $version" >&2
    exit 1
fi
HEMLOCK_DB_URL="sqlite:$work/smoke.db" HEMLOCK_HOSTNAME=localhost HEMLOCK_HTTP_PORT=0 HEMLOCK_HTTP_MANAGEMENT_PORT=19000 HEMLOCK_SHUTDOWN_DELAY_MS=0 \
    HEMLOCK_FEATURES=openapi HEMLOCK_OPENAPI_ENABLED=true "$work/hemlock" start 2>"$work/server.log" &
server=$!
for _ in $(seq 100); do
    if curl -fs -m 1 -o /dev/null http://127.0.0.1:19000/health/ready; then break; fi
    sleep 0.1
done
if ! curl -fsS -m 2 -o /dev/null http://127.0.0.1:19000/health/ready; then
    cat "$work/server.log" >&2
    exit 1
fi
for format in yaml json; do
    "$work/hemlock" openapi --format "$format" > "$work/openapi.$format"
    if ! curl -fsS -m 2 "http://127.0.0.1:19000/openapi?format=$format" | cmp - "$work/openapi.$format"; then
        echo "The server and the command describe the API differently in $format" >&2
        exit 1
    fi
done
kill -TERM "$server"
wait "$server"
server=
echo "The binary starts, serves and stops"

mkdir -p target/dist
name=hemlock-$version-$triple.zip
rm -f "target/dist/$name"
# The archive has no folders, so each notice gets the name of its package.
for package in skin antigen suture; do cp "packages/$package/NOTICE" "$work/NOTICE-$package"; done
zip -q -j "target/dist/$name" "$work/hemlock" LICENSE "$work"/NOTICE-*
echo "target/dist/$name"
