# AGENTS.md — rules for AI agents working on `styx-packages`

  Builds static Go binaries (`moondial`, `wifitui`) from pinned GitHub source
  tarballs into a minimal `FROM scratch` OCI image (`ghcr.io/gtk32/styx-packages`)
  consumed by `styx`.

  ## Repository layout
  - `Containerfile` — multi-stage build (`registry.access.redhat.com/ubi10/go-toolset:latest` → `FROM scratch` with `/usr/bin/*`)
  - `.github/workflows/` — CI build & push to GHCR

  ## Environment & build commands
  - Build locally (inside an Incus container, use `sudo podman`):
    `sudo podman build -t styx-packages:latest .`
  - Verify binaries in the `scratch` image:
    ```bash
    sudo podman run --rm styx-packages:latest /usr/bin/wifitui --version
    sudo podman run --rm styx-packages:latest /usr/bin/moondial --version

• Verify image contains only expected /usr/bin/* binaries:
  mnt=$(sudo podman image mount styx-packages:latest)
  sudo find "$mnt" -ls
  sudo podman image unmount styx-packages:latest

• Lint workflows (if present): yamllint .github/workflows

## Bumping a package version

Every Go package in Containerfile is pinned by three ARGs:
*_VERSION, *_COMMIT, and *_TAR_SHA256.

Upstreams:

• moondial: gtk32/moondial (main: ./cmd/moondial, ldflag: -X main.version=${MOONDIAL_VERSION})
• wifitui: shazow/wifitui (main: ., ldflag: -X main.Version=${WIFITUI_VERSION})

To bump <owner>/<repo> to its latest release:

1. Get latest tag (strip leading v):
curl -fsSL https://api.github.com/repos/<owner>/<repo>/releases/latest | grep '"tag_name"'
2. Download the GitHub source tarball and compute the uncompressed .tar sha256 and git commit ID (never hash .tar.gz):
  tmp=$(mktemp -d)
  curl -fsSL "https://github.com/<owner>/<repo>/archive/refs/tags/v<VERSION>.tar.gz" -o "$tmp/src.tar.gz"
  gzip -dc "$tmp/src.tar.gz" > "$tmp/src.tar"
  sha256sum "$tmp/src.tar"
  git get-tar-commit-id < "$tmp/src.tar"
  rm -rf "$tmp"

3. Update the matching *_VERSION, *_COMMIT, and *_TAR_SHA256 ARGs in Containerfile.
4. Run the local build + --version checks above to confirm it compiles and reports the new version.

## Engineering rules

• Always build from GitHub source tarballs (archive/refs/tags/v*.tar.gz); never download prebuilt binaries.
• Pin every upstream with VERSION, COMMIT, and uncompressed .tar SHA256. Never invent versions, tags, or hashes.
• Keep binaries fully static (CGO_ENABLED=0 GOOS=linux GOARCH=amd64).
• ubi10/go-toolset runs as USER 1001 with HOME=/opt/app-root/src: always unpack source in /tmp/src and write outputs to /opt/app-root/out.
• Final stage is FROM scratch containing only /usr/bin/*. No secrets, ever.

## Git rules

1. NEVER push to or merge into main. The human merges.
2. Workflow: branch (chore/bump-..., feat/..., fix/...) → commit → push → open PR only when asked.
3. Conventional commits, one logical change per commit (e.g., chore(moondial): bump to v0.2.0).
4. Author commits as gtk32 <gtk32@users.noreply.github.com>, SSH-signed if configured, ending with:
Co-Authored-By: Gemini <noreply@gemini.google.com>
