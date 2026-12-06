#!/bin/bash
# Install a headless "agent box" toolchain on stock Linux Mint (no i3, no sudo).
#
# Everything lands in ~/.local: mise (release binary) manages node, bun, pnpm,
# uv, tmux, jq, ripgrep, fd and bat; gh comes from its release tarball; T3 Code
# comes from install-t3-code.sh. Optionally installs a systemd user service that
# runs `t3 serve` on 127.0.0.1:3773 over ~/code.
#
# Usage: ./scripts/install-agent-box.sh [--no-t3] [--no-service]

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
BIN_DIR="$HOME/.local/bin"
OPT_DIR="$HOME/.local/opt"
UNIT_SRC="$REPO_DIR/systemd-user/.config/systemd/user/t3-serve.service"
UNIT_DIR="$HOME/.config/systemd/user"
CODE_DIR="$HOME/code"

INSTALL_T3=1
INSTALL_SERVICE=1
for arg in "$@"; do
    case "$arg" in
        --no-t3) INSTALL_T3=0; INSTALL_SERVICE=0 ;;
        --no-service) INSTALL_SERVICE=0 ;;
        -h|--help) sed -n '2,10p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

log()  { echo -e "${YELLOW}[install-agent-box]${NC} $*"; }
ok()   { echo -e "${GREEN}[install-agent-box]${NC} $*"; }
fail() { echo -e "${RED}[install-agent-box]${NC} $*" >&2; exit 1; }

DID=()
SKIPPED=()

case "$(uname -m)" in
    x86_64|amd64)  MISE_ARCH="x64";   GH_ARCH="amd64" ;;
    aarch64|arm64) MISE_ARCH="arm64"; GH_ARCH="arm64" ;;
    *) fail "Unsupported architecture $(uname -m)" ;;
esac

for cmd in curl tar sha256sum; do
    command -v "$cmd" > /dev/null || fail "$cmd is required (install it with apt first)"
done

mkdir -p "$BIN_DIR" "$OPT_DIR"
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT
export PATH="$BIN_DIR:$PATH"

latest_tag() {
    curl -fsSL "https://api.github.com/repos/$1/releases/latest" \
        | grep '"tag_name"' | head -1 | cut -d '"' -f 4
}

# --- mise (release binary, checksum verified) ---------------------------------
if [ -x "$BIN_DIR/mise" ]; then
    SKIPPED+=("mise ($("$BIN_DIR/mise" --version | awk '{print $1}'))")
else
    log "Installing mise from its GitHub release..."
    TAG=$(latest_tag jdx/mise)
    [ -n "$TAG" ] || fail "Could not determine the latest mise release"
    ASSET="mise-$TAG-linux-$MISE_ARCH"
    BASE="https://github.com/jdx/mise/releases/download/$TAG"
    curl -fL "$BASE/$ASSET" -o "$TEMP_DIR/$ASSET"
    curl -fsSL "$BASE/SHASUMS256.txt" -o "$TEMP_DIR/SHASUMS256.txt"
    EXPECTED=$(grep -E "[ *]\.?/?$ASSET\$" "$TEMP_DIR/SHASUMS256.txt" | awk '{print $1}' | head -1)
    ACTUAL=$(sha256sum "$TEMP_DIR/$ASSET" | awk '{print $1}')
    [ -n "$EXPECTED" ] && [ "$EXPECTED" = "$ACTUAL" ] || fail "Checksum mismatch for $ASSET"
    install -m 0755 "$TEMP_DIR/$ASSET" "$BIN_DIR/mise"
    DID+=("mise $TAG -> $BIN_DIR/mise")
fi

# --- mise-managed tools -------------------------------------------------------
# Shims (not `mise activate`) so non-interactive shells and services see them.
TOOLS=(node@lts bun pnpm uv tmux jq ripgrep fd bat)
MISE_LIST=$("$BIN_DIR/mise" ls --global --installed 2>/dev/null || true)
for spec in "${TOOLS[@]}"; do
    tool="${spec%%@*}"
    if echo "$MISE_LIST" | awk '{print $1}' | grep -qx "$tool"; then
        SKIPPED+=("$tool")
        continue
    fi
    log "Installing $spec via mise..."
    if "$BIN_DIR/mise" use --global "$spec"; then
        DID+=("$tool (mise)")
    else
        echo -e "${RED}[install-agent-box]${NC} Failed to install $tool; continuing" >&2
    fi
done

SHIMS_LINE='export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"'
if ! grep -qF '.local/share/mise/shims' "$HOME/.bashrc" 2>/dev/null; then
    {
        echo ""
        echo "# agent box: mise shims and ~/.local/bin"
        echo "$SHIMS_LINE"
    } >> "$HOME/.bashrc"
    DID+=("PATH line added to ~/.bashrc")
fi

# --- gh (release tarball) -----------------------------------------------------
if command -v gh > /dev/null; then
    SKIPPED+=("gh ($(gh --version | head -1 | awk '{print $3}'))")
else
    log "Installing gh from its GitHub release..."
    TAG=$(latest_tag cli/cli)
    [ -n "$TAG" ] || fail "Could not determine the latest gh release"
    VER="${TAG#v}"
    ASSET="gh_${VER}_linux_${GH_ARCH}.tar.gz"
    BASE="https://github.com/cli/cli/releases/download/$TAG"
    curl -fL "$BASE/$ASSET" -o "$TEMP_DIR/$ASSET"
    curl -fsSL "$BASE/gh_${VER}_checksums.txt" -o "$TEMP_DIR/gh_checksums.txt"
    EXPECTED=$(grep -F "  $ASSET" "$TEMP_DIR/gh_checksums.txt" | awk '{print $1}')
    ACTUAL=$(sha256sum "$TEMP_DIR/$ASSET" | awk '{print $1}')
    [ -n "$EXPECTED" ] && [ "$EXPECTED" = "$ACTUAL" ] || fail "Checksum mismatch for $ASSET"
    mkdir -p "$TEMP_DIR/gh"
    tar -xzf "$TEMP_DIR/$ASSET" -C "$TEMP_DIR/gh"
    GH_DIR="$OPT_DIR/gh_${VER}_linux_${GH_ARCH}"
    rm -rf "$GH_DIR"
    mv "$TEMP_DIR/gh/gh_${VER}_linux_${GH_ARCH}" "$GH_DIR"
    ln -sfn "$GH_DIR/bin/gh" "$BIN_DIR/gh"
    DID+=("gh $TAG -> $BIN_DIR/gh")
fi

# --- T3 Code + user service ---------------------------------------------------
if [ "$INSTALL_T3" -eq 1 ]; then
    log "Running install-t3-code.sh..."
    "$SCRIPT_DIR/install-t3-code.sh"
    DID+=("t3 (see install-t3-code output above)")
fi

if [ "$INSTALL_SERVICE" -eq 1 ]; then
    mkdir -p "$UNIT_DIR" "$CODE_DIR"
    if [ -f "$UNIT_DIR/t3-serve.service" ] && cmp -s "$UNIT_SRC" "$UNIT_DIR/t3-serve.service"; then
        SKIPPED+=("t3-serve.service unit")
    else
        # Copied, not symlinked, so this works without stow on a bare box.
        install -m 0644 "$UNIT_SRC" "$UNIT_DIR/t3-serve.service"
        DID+=("t3-serve.service unit -> $UNIT_DIR")
    fi
    if systemctl --user daemon-reload 2>/dev/null; then
        if systemctl --user is-enabled t3-serve.service > /dev/null 2>&1; then
            SKIPPED+=("t3-serve.service already enabled")
        elif systemctl --user enable --now t3-serve.service 2>/dev/null; then
            DID+=("t3-serve.service enabled and started (127.0.0.1:3773)")
        else
            log "Could not enable the service; run: systemctl --user enable --now t3-serve.service"
        fi
        if command -v loginctl > /dev/null && [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]; then
            log "To keep it running after logout (needs sudo, run by hand): sudo loginctl enable-linger $USER"
        fi
    else
        log "No systemd user session available; start the server with: t3 serve --host 127.0.0.1 --port 3773 --no-browser ~/code"
    fi
fi

echo
ok "Agent box summary"
if [ ${#DID[@]} -gt 0 ]; then
    echo "  Installed / changed:"
    for item in "${DID[@]}"; do echo "    + $item"; done
fi
if [ ${#SKIPPED[@]} -gt 0 ]; then
    echo "  Already present:"
    for item in "${SKIPPED[@]}"; do echo "    = $item"; done
fi
[ ${#DID[@]} -gt 0 ] && echo "  Open a new shell (or: source ~/.bashrc) to pick up PATH changes."
exit 0
