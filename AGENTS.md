# AGENTS.md — rules for AI agents working on `styx-packages`

Builds static Go binaries (`moondial`, `wifitui`) from pinned GitHub source
tarballs into a minimal `FROM scratch` OCI image (`ghcr.io/gtk32/styx-packages`)
consumed by `styx`.

## Repository layout

- `Containerfile` — multi-stage build (`registry.access.redhat.com/ubi10/go-toolset:latest` → `FROM scratch` with `/usr/bin/*`)
- `.github/workflows/` — CI build & push to GHCR

## Environment & build commands

- Build locally (inside an Incus container, use `sudo podman`):
  ```bash
  sudo podman build -t styx-packages:latest .
  ```
- Verify binaries and `scratch` image layout (only expected `/usr/bin/*` binaries):
  ```bash
  sudo podman run --rm styx-packages:latest /usr/bin/moondial --version && \
  sudo podman run --rm styx-packages:latest /usr/bin/wifitui --version && \
  bash -euo pipefail -c '
    mnt=$(sudo podman image mount styx-packages:latest)
    trap "sudo podman image unmount styx-packages:latest >/dev/null" EXIT
    actual=$(sudo find "$mnt" -mindepth 1 -printf "%M %U:%G %P\n" | sort)
    expected=$(printf "%s\n" \
      "-rwxr-xr-x 0:0 usr/bin/moondial" \
      "-rwxr-xr-x 0:0 usr/bin/wifitui" \
      "drwxr-xr-x 0:0 usr" \
      "drwxr-xr-x 0:0 usr/bin" | sort)
    test "$actual" = "$expected"
  '
  ```
- Lint workflows (if present): `yamllint .github/workflows`

## Bumping package versions (fast, minimal-prompt workflow)

Every Go package in `Containerfile` is pinned by three ARGs:
`*_VERSION`, `*_COMMIT`, and `*_TAR_SHA256`.

Upstreams:

- `moondial`: `gtk32/moondial` (main: `./cmd/moondial`, ldflag: `-X main.version=${MOONDIAL_VERSION}`)
- `wifitui`: `shazow/wifitui` (main: `.`, ldflag: `-X main.Version=${WIFITUI_VERSION}`)

To minimize shell command approvals, execute a routine bump in **at most 2 batched commands** (do not run separate exploratory `git status`/`git log`/`git config` calls):

1. **Command 1 — sync `main`, check latest releases, and compute hashes for outdated packages:**
   ```bash
   set -euo pipefail
   git fetch origin main && git checkout main && git pull --ff-only origin main
   for spec in "moondial:gtk32/moondial" "wifitui:shazow/wifitui"; do
     name="${spec%%:*}"; repo="${spec#*:}"; upper="${name^^}"
     ver=$(curl -fsSL "https://api.github.com/repos/${repo}/releases/latest" | sed -n 's/.*"tag_name": *"v\?\([^"]*\)".*/\1/p')
     cur=$(sed -n "s/^ARG ${upper}_VERSION=//p" Containerfile)
     echo "${name}: current=${cur} latest=${ver}"
     if [ "$ver" != "$cur" ]; then
       tmp=$(mktemp -d)
       curl -fsSL "https://github.com/${repo}/archive/refs/tags/v${ver}.tar.gz" -o "$tmp/src.tar.gz"
       gzip -dc "$tmp/src.tar.gz" > "$tmp/src.tar"
       echo "${upper}_VERSION=${ver}"
       echo "${upper}_COMMIT=$(git get-tar-commit-id < "$tmp/src.tar")"
       echo "${upper}_TAR_SHA256=$(sha256sum "$tmp/src.tar" | awk '{print $1}')"
       rm -rf "$tmp"
     fi
   done
   ```
   (When bumping a single named package, limit the `for` loop to that package.)

2. **Edit `Containerfile`** to update the matching `*_VERSION`, `*_COMMIT`, and `*_TAR_SHA256` ARGs. Never hash `.tar.gz` — always hash the uncompressed `.tar`.

3. **Command 2 — build, verify, commit, and push directly to `main`:**
   ```bash
   set -euo pipefail
   sudo podman build -t styx-packages:latest .
   sudo podman run --rm styx-packages:latest /usr/bin/moondial --version
   sudo podman run --rm styx-packages:latest /usr/bin/wifitui --version
   mnt=$(sudo podman image mount styx-packages:latest)
   trap 'sudo podman image unmount styx-packages:latest >/dev/null' EXIT
   actual=$(sudo find "$mnt" -mindepth 1 -printf "%M %U:%G %P\n" | sort)
   expected=$(printf "%s\n" \
     "-rwxr-xr-x 0:0 usr/bin/moondial" \
     "-rwxr-xr-x 0:0 usr/bin/wifitui" \
     "drwxr-xr-x 0:0 usr" \
     "drwxr-xr-x 0:0 usr/bin" | sort)
   test "$actual" = "$expected"
   git add Containerfile
   git -c user.name="gtk32" -c user.email="gtk32@users.noreply.github.com" \
     commit -m "chore(<pkg>): bump to v<VERSION>" \
     -m "Co-Authored-By: Gemini <noreply@gemini.google.com>"
   git push origin main
   ```

If nothing is outdated after Command 1, stop and report that all packages are up to date.

## Engineering rules

- Always build from GitHub source tarballs (`archive/refs/tags/v*.tar.gz`); never download prebuilt binaries.
- Pin every upstream with `VERSION`, `COMMIT`, and uncompressed `.tar` SHA256. Never invent versions, tags, or hashes.
- Keep binaries fully static (`CGO_ENABLED=0 GOOS=linux GOARCH=amd64`).
- `ubi10/go-toolset` runs as `USER 1001` with `HOME=/opt/app-root/src`: always unpack source in `/tmp/src` and write outputs to `/opt/app-root/out`.
- Final stage is `FROM scratch` containing only `/usr/bin/*`. No secrets, ever.

## Git rules

1. **Routine package bumps** (only updating pinned `*_VERSION`, `*_COMMIT`, `*_TAR_SHA256` ARGs in `Containerfile`): commit and push directly to `main`, **only after** local build, `--version`, and `scratch` layout verification all pass.
2. **All other changes** (`Containerfile` build logic, `.github/workflows/`, `AGENTS.md`, adding/removing packages): NEVER push to or merge into `main`. Use branch (`feat/...`, `fix/...`, `docs/...`, `chore/...`) → commit → push → open PR only when asked.
3. Conventional commits, one logical change per commit (e.g., `chore(moondial): bump to v0.2.0`).
4. Author commits as `gtk32 <gtk32@users.noreply.github.com>`, SSH-signed if configured, ending with:
   `Co-Authored-By: Gemini <noreply@gemini.google.com>`
