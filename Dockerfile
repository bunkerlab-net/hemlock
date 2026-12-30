# The Blood compiler needs glibc, so it can't run on Alpine. What it builds is static.
FROM docker.io/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS build
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates clang curl git lld musl-dev
WORKDIR /opt/blood
RUN set -eu; case "$TARGETARCH" in \
      amd64) arch=x86_64; sha=6722f48ec0407017595c0539682077132385607710f1657e3766884a6483365b ;; \
      arm64) arch=arm64; sha=657610f36a2c0b04148a651f2f1308f58ef304e11f2991a4b7e0ad2207db1bce ;; \
      *) exit 1 ;; \
    esac; \
    curl -fsSL "https://github.com/anomalyco/blood/releases/download/v0.0.28/blood-0.0.28-linux-${arch}.tar.gz" -o blood.tar.gz; \
    echo "$sha  blood.tar.gz" | sha256sum -c -; \
    tar xzf blood.tar.gz; rm blood.tar.gz
# Blood keeps a store for each checkout and starts a new one when the folder is not the same one as before, as in
# every build here. `BLOOD_DB` names a store that stays. With its usual number of workers the compiler ran out of
# memory on the machines of GitHub, which have 16 GB.
ENV PATH=/opt/blood:$PATH BLOOD_CPU=generic BLOOD_DB=/root/.cache/blood/store BLOOD_JOBS=2
WORKDIR /src
COPY workspace.blood package.lock ./
COPY packages/ packages/
ARG ENTRY=hemlock.main
RUN --mount=type=cache,target=/root/.cache/blood,id=blood-${TARGETARCH},sharing=locked \
    set -eu; \
    blood pkg fetch; \
    blood build "$ENTRY" --release --target "$(uname -m)-unknown-linux-musl" -o /hemlock; \
    strip /hemlock

FROM docker.io/alpine:3@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
RUN addgroup -g 65532 hemlock && adduser -D -u 65532 -G hemlock hemlock && chmod 700 /home/hemlock
COPY --from=build /hemlock /usr/local/bin/hemlock
COPY LICENSE /usr/share/licenses/hemlock/
COPY packages/skin/NOTICE /usr/share/licenses/hemlock/NOTICE-skin
COPY packages/antigen/NOTICE /usr/share/licenses/hemlock/NOTICE-antigen
COPY packages/suture/NOTICE /usr/share/licenses/hemlock/NOTICE-suture
# This is the user hemlock. Kubernetes can only verify that a user is not root by its number.
USER 65532:65532
WORKDIR /home/hemlock
EXPOSE 8080 9000
ENTRYPOINT ["hemlock"]
CMD ["start"]
