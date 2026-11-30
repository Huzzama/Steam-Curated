#!/bin/sh
# Steam Curator — installer for any Linux distro (x86_64), no root needed.
#
#   curl -fsSL https://raw.githubusercontent.com/Huzzama/Steam-Curated/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/Huzzama/Steam-Curated/main/install.sh | sh -s -- --uninstall
#
# Installs the latest release AppImage for the current user:
#   ~/.local/share/steam-curator/appimage/steam-curator.AppImage
#   ~/.local/bin/steam-curator                         (launcher)
#   ~/.local/share/applications/steam-curator.desktop
#   ~/.local/share/icons/hicolor/256x256/apps/steam-curator.png
# Run the installer again to update.
set -eu

REPO="Huzzama/Steam-Curated"
BRANCH="${CURATOR_BRANCH:-main}"
APP="steam-curator"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN="$HOME/.local/bin"
DIR="$DATA/$APP/appimage"          # the app keeps its own data in $DATA/SteamCurator
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"

say()  { printf '\033[1;33m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;31m!!\033[0m %s\n' "$*" >&2; }
die()  { warn "$*"; exit 1; }

fetch() { # url dest
    if command -v curl >/dev/null 2>&1; then curl -fL --progress-bar -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then wget -q --show-progress -O "$2" "$1"
    else die "curl or wget is required"; fi
}
fetch_text() { # url
    if command -v curl >/dev/null 2>&1; then curl -fsSL "$1"; else wget -qO- "$1"; fi
}

uninstall() {
    say "Removing Steam Curator"
    pkill -f "$DIR/$APP.AppImage" 2>/dev/null || true
    rm -rf "$DIR"
    rmdir "$DATA/$APP" 2>/dev/null || true
    rm -f "$BIN/$APP" "$DATA/applications/$APP.desktop" "$DATA/icons/hicolor/256x256/apps/$APP.png"
    say "Done. Your wishlist, price history and settings stay in $DATA/SteamCurator (delete it to reset)."
    exit 0
}

[ "${1:-}" = "--uninstall" ] && uninstall

[ "$(uname -s)" = Linux ] || die "this installer is for Linux (the Windows installer is on the release page)"
[ "$(uname -m)" = x86_64 ] || die "only x86_64 builds are published (you have $(uname -m))"

say "Looking up the latest release of $REPO"
JSON=$(fetch_text "https://api.github.com/repos/$REPO/releases/latest") || die "could not reach GitHub"
URL=$(printf '%s' "$JSON" | grep -o '"browser_download_url": *"[^"]*\.AppImage"' | head -n1 | sed 's/.*"\(https[^"]*\)"/\1/')
TAG=$(printf '%s' "$JSON" | grep -o '"tag_name": *"[^"]*"' | head -n1 | sed 's/.*"\([^"]*\)"$/\1/')
[ -n "$URL" ] || die "the latest release has no AppImage"

say "Downloading Steam Curator $TAG"
mkdir -p "$DIR" "$BIN" "$DATA/applications" "$DATA/icons/hicolor/256x256/apps"
fetch "$URL" "$DIR/$APP.AppImage.part"
mv "$DIR/$APP.AppImage.part" "$DIR/$APP.AppImage"
chmod +x "$DIR/$APP.AppImage"
printf '%s\n' "$TAG" > "$DIR/version"

# AppImages mount themselves with FUSE. Without libfuse they can still run by
# extracting to a temp dir first, so the launcher falls back to that.
cat > "$BIN/$APP" <<EOF
#!/bin/sh
APPIMAGE_FILE="$DIR/$APP.AppImage"
if ! ldconfig -p 2>/dev/null | grep -Eq 'libfuse\.so\.(2|3)' && [ ! -e /usr/lib/libfuse.so.2 ] && [ ! -e /usr/lib64/libfuse.so.2 ]; then
    export APPIMAGE_EXTRACT_AND_RUN=1
fi
exec "\$APPIMAGE_FILE" "\$@"
EOF
chmod +x "$BIN/$APP"

fetch "$RAW/assets/icon.png" "$DATA/icons/hicolor/256x256/apps/$APP.png" 2>/dev/null || warn "icon not downloaded"
cat > "$DATA/applications/$APP.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Steam Curator
GenericName=Steam Wishlist Manager
Comment=Your Steam wishlist with priorities, price history, all-time lows and Discord alerts
Exec=$BIN/$APP
Icon=$APP
Terminal=false
Categories=Game;Utility;
Keywords=steam;wishlist;sales;deals;prices;
StartupWMClass=SteamCurator
EOF
if command -v update-desktop-database >/dev/null 2>&1; then update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true; fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then gtk-update-icon-cache -q "$DATA/icons/hicolor" >/dev/null 2>&1 || true; fi

case ":$PATH:" in *":$BIN:"*) ;; *) warn "$BIN is not in your PATH — start it from the app menu, or add $BIN to PATH";; esac
if ! ldconfig -p 2>/dev/null | grep -Eq 'libfuse\.so\.(2|3)'; then
    warn "libfuse not found: the app still runs (extract mode, slower start). Install fuse2 / libfuse2 for faster starts."
fi
say "Installed $TAG. Run: $APP   (or find \"Steam Curator\" in your app menu)"
say "Update: run this installer again.  Remove: … | sh -s -- --uninstall"
