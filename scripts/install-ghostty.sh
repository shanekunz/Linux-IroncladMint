#!/bin/bash
# Install Ghostty terminal emulator
#
# Ghostty has no PPA. Install routes, in order:
#   1. The distro archive, where it exists (Ubuntu 26.04+ bases).
#   2. The Snap Store package, which Ghostty's install docs list and which is
#      built with Ghostty's own scripts. Classic confinement, auto-updates.
#   3. The community .deb from mkasberg/ghostty-ubuntu, which Ghostty's docs
#      point to for older Ubuntu releases. Ubuntu 24.04 is capped at 1.3.1.
# See https://ghostty.org/docs/install/binary

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log() { echo -e "${YELLOW}[install-ghostty]${NC} $*"; }

log "Checking for Ghostty..."

if command -v ghostty &> /dev/null || [ -x /snap/bin/ghostty ]; then
    echo -e "${GREEN}[install-ghostty]${NC} Ghostty is already installed"
    exit 0
fi

# 1. Distro archive (Ubuntu 26.04+ and derivatives)
candidate=$(apt-cache policy ghostty 2>/dev/null | awk '/Candidate:/ {print $2}')
if [ -n "$candidate" ] && [ "$candidate" != "(none)" ]; then
    log "Installing Ghostty $candidate from the distro archive..."
    sudo apt-get install -y ghostty
    echo -e "${GREEN}[install-ghostty]${NC} Ghostty installed successfully!"
    exit 0
fi

# 2. Snap Store
if command -v snap &> /dev/null; then
    log "Installing Ghostty from the Snap Store..."
    sudo snap install ghostty --classic
    echo -e "${GREEN}[install-ghostty]${NC} Ghostty installed successfully (snap)!"
    exit 0
fi

# 3. Community .deb for the Ubuntu base this system inherits
# shellcheck source=/dev/null
. /etc/os-release
case "${UBUNTU_CODENAME:-$VERSION_CODENAME}" in
    noble) suffix_version="24.04" ;;
    resolute) suffix_version="26.04" ;;
    *)
        echo -e "${RED}[install-ghostty]${NC} No Ghostty package for ${UBUNTU_CODENAME:-${VERSION_CODENAME:-unknown}} and snap is unavailable."
        echo -e "${YELLOW}See:${NC} https://ghostty.org/docs/install/binary"
        exit 1
        ;;
esac
arch=$(dpkg --print-architecture)
asset_suffix="_${arch}_${suffix_version}.deb"

log "snap is unavailable; installing the community .deb (mkasberg/ghostty-ubuntu)..."
# Newest release that still ships a package for this base.
deb_url=$(curl -fsSL 'https://api.github.com/repos/mkasberg/ghostty-ubuntu/releases?per_page=30' \
    | jq -r --arg suffix "$asset_suffix" \
        '[.[] | select(.draft | not) | select(.prerelease | not) | .assets[]
          | select(.name | startswith("ghostty_") and endswith($suffix))
          | .browser_download_url][0] // empty')

if [ -z "$deb_url" ]; then
    echo -e "${RED}[install-ghostty]${NC} Could not find a ghostty-ubuntu package ending in ${asset_suffix}"
    echo -e "${YELLOW}See:${NC} https://ghostty.org/docs/install/binary"
    exit 1
fi

temp_dir=$(mktemp -d)
trap 'rm -rf "$temp_dir"' EXIT
curl -fsSL -o "$temp_dir/ghostty.deb" "$deb_url"
sudo apt-get install -y "$temp_dir/ghostty.deb"

echo -e "${GREEN}[install-ghostty]${NC} Ghostty installed successfully ($(basename "$deb_url"))!"
