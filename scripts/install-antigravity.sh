#!/bin/bash
# Install Google's Antigravity CLI (agy) to ~/.local/bin.
# https://antigravity.google/docs/getting-started
# The binary self-updates during normal runs, so this only installs when missing.

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"

if command -v agy >/dev/null 2>&1; then
    echo -e "${GREEN}[install-antigravity]${NC} agy is already installed: $(agy --version 2>/dev/null | head -1)"
    exit 0
fi

# The upstream installer ends with `agy install`, which appends a hardcoded PATH
# line to shell startup files. ~/.bashrc and ~/.profile are stowed from this repo
# and ~/.local/bin is already on PATH (bash/.profile), so keep them as tracked.
backups=$(mktemp -d)
installer=$(mktemp)
trap 'rm -rf "$installer" "$backups"' EXIT
for f in .bashrc .profile .bash_profile .zshrc; do
    [ -f "$HOME/$f" ] && cp "$HOME/$f" "$backups/$f"
done

echo -e "${YELLOW}[install-antigravity]${NC} Installing agy (checksum-verified upstream installer)..."
curl -fsSL https://antigravity.google/cli/install.sh -o "$installer"
bash "$installer"

for f in .bashrc .profile .bash_profile .zshrc; do
    if [ -f "$backups/$f" ] && ! cmp -s "$backups/$f" "$HOME/$f"; then
        cat "$backups/$f" > "$HOME/$f"   # write through the stow symlink
        echo -e "${YELLOW}[install-antigravity]${NC} Kept ~/$f as tracked (PATH already covers ~/.local/bin)"
    fi
done

echo -e "${GREEN}[install-antigravity]${NC} Ready: $(agy --version 2>/dev/null | head -1 || echo installed). Sign in with 'agy' (or from T3 Code: Settings → Providers → Antigravity)."
