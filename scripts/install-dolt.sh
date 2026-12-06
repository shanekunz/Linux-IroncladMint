#!/bin/bash
# Install Dolt (the SQL database Beads uses for storage) from GitHub releases.
# Installs to ~/.local/bin so no sudo is needed. Beads (bd) starts a Dolt
# server on demand and fails with "dolt is not installed" without it.

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Ensure user-local bins are available in non-login shells.
export PATH="$HOME/.local/bin:$PATH"

echo -e "${YELLOW}[install-dolt]${NC} Checking for the latest Dolt release..."

case "$(uname -m)" in
    x86_64) DOLT_ARCH="amd64" ;;
    aarch64 | arm64) DOLT_ARCH="arm64" ;;
    *)
        echo -e "${RED}[install-dolt]${NC} Unsupported architecture: $(uname -m)"
        exit 1
        ;;
esac

DOLT_VERSION=$(curl -fsSL "https://api.github.com/repos/dolthub/dolt/releases/latest" | grep -Po '"tag_name": "v\K[^"]*')
if [ -z "$DOLT_VERSION" ]; then
    echo -e "${RED}[install-dolt]${NC} Could not determine the latest Dolt release"
    exit 1
fi

INSTALLED_VERSION=""
if command -v dolt &> /dev/null; then
    INSTALLED_VERSION=$(dolt version 2>/dev/null | grep -Po 'dolt version \K[0-9][^ ]*' || true)
fi

if [ "$INSTALLED_VERSION" = "$DOLT_VERSION" ]; then
    echo -e "${GREEN}[install-dolt]${NC} Dolt is already current: $INSTALLED_VERSION ($(command -v dolt))"
    exit 0
fi

if [ -n "$INSTALLED_VERSION" ]; then
    echo -e "${YELLOW}[install-dolt]${NC} Updating Dolt from ${INSTALLED_VERSION} ($(command -v dolt))"
fi

echo -e "${YELLOW}[install-dolt]${NC} Installing Dolt ${DOLT_VERSION} to ~/.local/bin..."
mkdir -p "$HOME/.local/bin"
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

curl -fsSL -o "$TEMP_DIR/dolt.tar.gz" \
    "https://github.com/dolthub/dolt/releases/download/v${DOLT_VERSION}/dolt-linux-${DOLT_ARCH}.tar.gz"
tar -xzf "$TEMP_DIR/dolt.tar.gz" -C "$TEMP_DIR"
install -m 0755 "$TEMP_DIR/dolt-linux-${DOLT_ARCH}/bin/dolt" "$HOME/.local/bin/dolt"

RESOLVED_DOLT=$(command -v dolt || true)
if [ "$RESOLVED_DOLT" != "$HOME/.local/bin/dolt" ]; then
    echo -e "${YELLOW}[install-dolt]${NC} Note: 'dolt' on PATH resolves to ${RESOLVED_DOLT:-nothing}, not ~/.local/bin/dolt"
fi

if NEW_VERSION=$("$HOME/.local/bin/dolt" version 2>/dev/null | head -n 1); then
    echo -e "${GREEN}[install-dolt]${NC} Dolt installed successfully: $NEW_VERSION"
else
    echo -e "${RED}[install-dolt]${NC} Installation failed: ~/.local/bin/dolt does not run"
    exit 1
fi
