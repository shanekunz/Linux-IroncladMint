#!/bin/bash
# Build and install Obsbot Tiny 2 controller from source
#
# Source: https://github.com/cgevans/tiny2 (the maintained upstream; the old
# feschber/obsbot-tiny2 fork was deleted). It builds the same obsbot-gui binary
# into the same path, so the obsbot stow package's desktop file still applies.

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}[install-obsbot]${NC} Checking for Obsbot Tiny 2 controller..."

# Check if already built
if [ -f "$HOME/.local/src/obsbot-tiny2/target/release/obsbot-gui" ]; then
    echo -e "${GREEN}[install-obsbot]${NC} Obsbot Tiny 2 controller is already built"
    exit 0
fi

echo -e "${YELLOW}[install-obsbot]${NC} Building Obsbot Tiny 2 controller from source..."

# Ensure Rust is installed
if ! command -v cargo &> /dev/null; then
    echo -e "${YELLOW}[install-obsbot]${NC} Rust is not installed. Please run install-rustup.sh first."
    exit 1
fi

# Create directory
mkdir -p ~/.local/src

REPO_URL="https://github.com/cgevans/tiny2.git"
SRC_DIR="$HOME/.local/src/obsbot-tiny2"

# Clone the repository, or repoint a clone of the deleted fork
if [ ! -d "$SRC_DIR/.git" ]; then
    git clone "$REPO_URL" "$SRC_DIR"
elif [ "$(git -C "$SRC_DIR" remote get-url origin)" != "$REPO_URL" ]; then
    echo -e "${YELLOW}[install-obsbot]${NC} Switching the existing clone to $REPO_URL..."
    git -C "$SRC_DIR" remote set-url origin "$REPO_URL"
    git -C "$SRC_DIR" fetch --prune origin
    git -C "$SRC_DIR" remote set-head origin --auto
    git -C "$SRC_DIR" checkout -B main origin/HEAD
fi

# Build the project
cd "$SRC_DIR"
cargo build --release

echo -e "${GREEN}[install-obsbot]${NC} Obsbot Tiny 2 controller built successfully!"
echo -e "${YELLOW}Note:${NC} Use stow to deploy the desktop file and make it accessible from your app menu"
