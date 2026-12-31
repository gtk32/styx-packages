FROM registry.access.redhat.com/ubi10/go-toolset:latest AS go-base
ENV CGO_ENABLED=0 GOOS=linux GOARCH=amd64

# --- Stage 1: moondial ---
FROM go-base AS build-moondial
ARG MOONDIAL_VERSION=0.1.1
ARG MOONDIAL_COMMIT=75027d7a577f29fbaa15bb728fbb05ce12715767ad861f807d1216d32a5ac853
ARG MOONDIAL_TAR_SHA256=62e673bb9e801fb5b1f400a72bda391813452ad59fccc43919ab162ee3d18bac

RUN --mount=type=cache,target=/opt/app-root/src/go/pkg/mod,uid=1001 \
    --mount=type=cache,target=/opt/app-root/src/.cache/go-build,uid=1001 \
    bash -euo pipefail -c ' \
      mkdir -p /tmp/src /opt/app-root/out && \
      curl -fsSL "https://github.com/gtk32/moondial/archive/refs/tags/v${MOONDIAL_VERSION}.tar.gz" -o /tmp/src.tar.gz && \
      gzip -dc /tmp/src.tar.gz > /tmp/src.tar && \
      echo "${MOONDIAL_TAR_SHA256}  /tmp/src.tar" | sha256sum -c - && \
      test "$(git get-tar-commit-id < /tmp/src.tar)" = "${MOONDIAL_COMMIT}" && \
      tar -xf /tmp/src.tar -C /tmp/src --strip-components=1 && \
      cd /tmp/src && \
      go build -trimpath \
        -ldflags="-s -w -X main.version=${MOONDIAL_VERSION}" \
        -o /opt/app-root/out/moondial ./cmd/moondial && \
      test "$(/opt/app-root/out/moondial --version)" = "moondial ${MOONDIAL_VERSION}" && \
      rm -rf /tmp/src /tmp/src.tar /tmp/src.tar.gz \
    '

# --- Stage 2: wifitui ---
FROM go-base AS build-wifitui
ARG WIFITUI_VERSION=0.13.0
ARG WIFITUI_COMMIT=111f53dee103724c0bbafd155cdcb51f8ab2a731
ARG WIFITUI_TAR_SHA256=69cc7543346ba0902964fd6daedf8120950e99ec6aa6da4763207c9f94cb854d

RUN --mount=type=cache,target=/opt/app-root/src/go/pkg/mod,uid=1001 \
    --mount=type=cache,target=/opt/app-root/src/.cache/go-build,uid=1001 \
    bash -euo pipefail -c ' \
      mkdir -p /tmp/src /opt/app-root/out && \
      curl -fsSL "https://github.com/shazow/wifitui/archive/refs/tags/v${WIFITUI_VERSION}.tar.gz" -o /tmp/src.tar.gz && \
      gzip -dc /tmp/src.tar.gz > /tmp/src.tar && \
      echo "${WIFITUI_TAR_SHA256}  /tmp/src.tar" | sha256sum -c - && \
      test "$(git get-tar-commit-id < /tmp/src.tar)" = "${WIFITUI_COMMIT}" && \
      tar -xf /tmp/src.tar -C /tmp/src --strip-components=1 && \
      cd /tmp/src && \
      go build -trimpath \
        -ldflags="-s -w -X main.Version=${WIFITUI_VERSION}" \
        -o /opt/app-root/out/wifitui . && \
      test "$(/opt/app-root/out/wifitui --version)" = "${WIFITUI_VERSION}" && \
      rm -rf /tmp/src /tmp/src.tar /tmp/src.tar.gz \
    '

# --- Final stage: alleen de statische binaries ---
FROM scratch
LABEL org.opencontainers.image.source="https://github.com/gtk32/styx-packages" \
      org.opencontainers.image.description="Static Go binaries (moondial, wifitui) built from pinned source tarballs for styx" \
      org.opencontainers.image.licenses="MIT"
COPY --from=build-moondial --chown=0:0 --chmod=0755 /opt/app-root/out/moondial /usr/bin/moondial
COPY --from=build-wifitui  --chown=0:0 --chmod=0755 /opt/app-root/out/wifitui  /usr/bin/wifitui
