#!/bin/bash
# Install T3 Code (the `t3` CLI/server) from the official release tarball.
# https://github.com/pingdotgg/t3code
#
# Releases ship t3-<version>-linux-{x64,arm64}.tar.gz containing the `t3`
# binary plus client/, lib/, node_modules/ and resource-monitor/. The tarball
# is unpacked into ~/.local/opt/t3-<version>-linux-<arch> and ~/.local/bin/t3
# points at it. No sudo required.

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

OPT_DIR="${T3_OPT_DIR:-$HOME/.local/opt}"
BIN_DIR="$HOME/.local/bin"
APPLICATIONS_DIR="$HOME/.local/share/applications"
ICONS_DIR="$HOME/.local/share/icons"
LINK_PATH="$BIN_DIR/t3"
DESKTOP_PATH="$APPLICATIONS_DIR/t3code.desktop"
ICON_PATH="$ICONS_DIR/t3code.png"
REPO="pingdotgg/t3code"

log()  { echo -e "${YELLOW}[install-t3-code]${NC} $*"; }
ok()   { echo -e "${GREEN}[install-t3-code]${NC} $*"; }
fail() { echo -e "${RED}[install-t3-code]${NC} $*" >&2; exit 1; }

case "$(uname -m)" in
    x86_64|amd64)  ARCH="x64" ;;
    aarch64|arm64) ARCH="arm64" ;;
    *) fail "No official Linux release for $(uname -m)" ;;
esac

log "Finding latest stable release..."
TAG=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | grep '"tag_name"' | head -1 | cut -d '"' -f 4)
[ -n "$TAG" ] || fail "Could not determine the latest release"
VERSION="${TAG#v}"

NAME="t3-${VERSION}-linux-${ARCH}"
TARBALL="$NAME.tar.gz"
TARGET_DIR="$OPT_DIR/$NAME"

if [ -x "$TARGET_DIR/t3" ] && [ "$(readlink "$LINK_PATH" 2>/dev/null)" = "$TARGET_DIR/t3" ]; then
    ok "T3 Code $VERSION is already installed"
    exit 0
fi

mkdir -p "$OPT_DIR" "$BIN_DIR"
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

if [ ! -x "$TARGET_DIR/t3" ]; then
    BASE_URL="https://github.com/$REPO/releases/download/$TAG"
    log "Downloading $TARBALL..."
    curl -fL "$BASE_URL/$TARBALL" -o "$TEMP_DIR/$TARBALL"

    if curl -fsSL "$BASE_URL/SHA256SUMS" -o "$TEMP_DIR/SHA256SUMS"; then
        EXPECTED=$(grep -F "  $TARBALL" "$TEMP_DIR/SHA256SUMS" | awk '{print $1}')
        ACTUAL=$(sha256sum "$TEMP_DIR/$TARBALL" | awk '{print $1}')
        if [ -n "$EXPECTED" ] && [ "$EXPECTED" != "$ACTUAL" ]; then
            fail "Checksum mismatch for $TARBALL"
        fi
        [ -n "$EXPECTED" ] && log "Checksum verified"
    else
        log "No SHA256SUMS published; skipping checksum check"
    fi

    # Extract beside the final location, then rename, so a half-extracted
    # directory is never mistaken for an install.
    mkdir -p "$TEMP_DIR/extract"
    tar -xzf "$TEMP_DIR/$TARBALL" -C "$TEMP_DIR/extract"
    [ -x "$TEMP_DIR/extract/$NAME/t3" ] || fail "Tarball did not contain $NAME/t3"
    mv "$TEMP_DIR/extract/$NAME" "$TARGET_DIR"
fi

ln -sfn "$TARGET_DIR/t3" "$LINK_PATH"
ok "Linked $LINK_PATH -> $TARGET_DIR/t3"

# Desktop entry only when the release ships an icon; the tarball is a CLI/server
# with a browser client, so the entry launches `t3 serve` in a terminal.
ICON_SRC="$TARGET_DIR/client/icon-512x512.png"
if [ -f "$ICON_SRC" ]; then
    mkdir -p "$APPLICATIONS_DIR" "$ICONS_DIR"
    install -m 0644 "$ICON_SRC" "$ICON_PATH"
    cat > "$DESKTOP_PATH" <<DESKTOP
[Desktop Entry]
Name=T3 Code
Comment=T3 Code server
Exec=$LINK_PATH serve
Terminal=true
Type=Application
Icon=$ICON_PATH
Categories=Development;
DESKTOP
    if command -v update-desktop-database &> /dev/null; then
        update-desktop-database "$APPLICATIONS_DIR"
    fi
    log "Desktop entry written to $DESKTOP_PATH"
else
    log "No icon in release; skipping desktop entry"
fi

ok "T3 Code $VERSION installed successfully!"
