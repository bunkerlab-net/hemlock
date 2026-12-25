# The Blood compiler needs glibc, so it can't run on Alpine. What it builds is static.
FROM docker.io/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS build
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates clang curl git lld musl-dev
WORKDIR /opt/blood
RUN set -eu; case "$TARGETARCH" in \
      amd64) arch=x86_64; sha=f2189452575967f00d754e8a9c67dc6a915f9d8e8110b65514dcf52547e20b7b ;; \
      arm64) arch=arm64; sha=2a40114ff137097ea3910351f8859762712af567d5d4387ccf92ed15071da468 ;; \
      *) exit 1 ;; \
    esac; \
    curl -fsSL "https://github.com/anomalyco/blood/releases/download/v0.0.22/blood-0.0.22-linux-${arch}.tar.gz" -o blood.tar.gz; \
    echo "$sha  blood.tar.gz" | sha256sum -c -; \
    tar xzf blood.tar.gz; rm blood.tar.gz
ENV PATH=/opt/blood:$PATH BLOOD_CPU=generic
WORKDIR /src
COPY workspace.blood package.lock ./
COPY packages/ packages/
ARG ENTRY=hemlock.main
RUN --mount=type=cache,target=/root/.cache/blood,sharing=locked \
    --mount=type=cache,target=/src/.blood,id=hemlock-${TARGETARCH},sharing=locked \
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
