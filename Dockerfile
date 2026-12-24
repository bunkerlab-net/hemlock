FROM --platform=$BUILDPLATFORM docker.io/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS build
ARG BUILDARCH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates clang curl git libc6-dev
WORKDIR /opt/blood
RUN set -eu; case "$BUILDARCH" in \
      amd64) arch=x86_64; sha=f2189452575967f00d754e8a9c67dc6a915f9d8e8110b65514dcf52547e20b7b ;; \
      arm64) arch=arm64; sha=2a40114ff137097ea3910351f8859762712af567d5d4387ccf92ed15071da468 ;; \
      *) exit 1 ;; \
    esac; \
    curl -fsSL "https://github.com/anomalyco/blood/releases/download/v0.0.22/blood-0.0.22-linux-${arch}.tar.gz" -o blood.tar.gz; \
    echo "$sha  blood.tar.gz" | sha256sum -c -; \
    tar xzf blood.tar.gz; rm blood.tar.gz
ENV PATH=/opt/blood:$PATH BLOOD_CPU=generic
ARG TARGETARCH
# Run the compiler natively even on a single-platform BuildKit worker.
RUN set -eu; if [ "$BUILDARCH" != "$TARGETARCH" ]; then \
      case "$TARGETARCH" in \
        amd64) gcc=gcc-x86-64-linux-gnu ;; \
        arm64) gcc=gcc-aarch64-linux-gnu ;; \
        *) exit 1 ;; \
      esac; \
      apt-get update && apt-get install -y --no-install-recommends "$gcc" "libc6-dev-${TARGETARCH}-cross"; \
    fi
WORKDIR /src
COPY workspace.blood package.lock ./
COPY crates/ crates/
ARG ENTRY=hemlock.main
RUN --mount=type=cache,target=/root/.cache/blood,sharing=locked \
    --mount=type=cache,target=/src/.blood,id=hemlock-${TARGETARCH},sharing=locked \
    set -eu; case "$TARGETARCH" in \
      amd64) triple=x86_64-linux-gnu ;; \
      arm64) triple=aarch64-linux-gnu ;; \
    esac; \
    blood pkg fetch; \
    blood build "$ENTRY" --release --target "$triple" -o /hemlock; \
    "$triple-strip" /hemlock; \
    if [ "$BUILDARCH" = "$TARGETARCH" ]; then libs=/usr/lib/$triple; else libs=/usr/$triple/lib; fi; \
    loader=$(readelf -l /hemlock | awk '/interpreter:/ {print substr($NF, 1, length($NF)-1)}'); \
    install -D "$libs/${loader##*/}" "/runtime$loader"; \
    mkdir -p /runtime/lib; \
    cp -L "$libs/libc.so.6" "$libs/libm.so.6" /runtime/lib/; \
    # The server does not run as root, so SQLite files need a folder of their own.
    install -d -o 65532 -g 65532 -m 700 /runtime/data

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=build /hemlock /hemlock
USER 65532:65532
WORKDIR /data
EXPOSE 8080 9000
ENTRYPOINT ["/hemlock"]
CMD ["start"]
