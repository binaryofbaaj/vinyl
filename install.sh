#!/bin/sh
# vinyl installer. Usage:
#   curl -fsSL https://raw.githubusercontent.com/binaryofbaaj/vinyl/main/install.sh | sh
# Options (environment): PREFIX=~/.local (install location), VINYL_FROM_SOURCE=1 (build instead of download).
set -eu

REPO="${VINYL_REPO:-binaryofbaaj/vinyl}"
PREFIX="${PREFIX:-$HOME/.local}"

say() { printf '\033[38;5;218mvinyl\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31mvinyl\033[0m %s\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "This installer is for macOS. On Windows, see install.ps1 in the README."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 13 ] || fail "vinyl needs macOS 13 Ventura or later (this Mac runs $(sw_vers -productVersion))."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ "${VINYL_FROM_SOURCE:-0}" != "1" ] &&
   curl -fsSL "https://github.com/$REPO/releases/latest/download/vinyl-macos.tar.gz" -o "$tmp/vinyl.tar.gz" 2>/dev/null; then
    tar -xzf "$tmp/vinyl.tar.gz" -C "$tmp"
    say "Downloaded the latest release."
else
    if ! xcrun --find swiftc >/dev/null 2>&1; then
        xcode-select --install 2>/dev/null || true
        fail "Building needs Apple's Command Line Tools. Finish their install, then run this again."
    fi
    say "Building from source..."
    curl -fsSL "https://github.com/$REPO/archive/refs/heads/main.tar.gz" | tar -xz -C "$tmp"
    src=$(find "$tmp" -maxdepth 1 -type d -name 'vinyl*' | head -n 1)
    (cd "$src" && make -s .build/vinyl) || fail "Build failed."
    mkdir -p "$tmp/vinyl/bin" && cp "$src/.build/vinyl" "$tmp/vinyl/bin/"
fi

[ -x "$tmp/vinyl/bin/vinyl" ] || fail "The download didn't contain vinyl."
mkdir -p "$PREFIX/bin"
cp "$tmp/vinyl/bin/vinyl" "$PREFIX/bin/vinyl"
xattr -d com.apple.quarantine "$PREFIX/bin/vinyl" 2>/dev/null || true
"$PREFIX/bin/vinyl" --help >/dev/null || fail "Installed, but vinyl didn't start. Try VINYL_FROM_SOURCE=1."

case ":$PATH:" in
    *":$PREFIX/bin:"*) ;;
    *)
        rc="$HOME/.zshrc"
        [ "${SHELL##*/}" = "bash" ] && rc="$HOME/.bash_profile"
        line="export PATH=\"$PREFIX/bin:\$PATH\""
        if ! grep -qsF "$line" "$rc"; then
            printf '\n# Added by the vinyl installer\n%s\n' "$line" >> "$rc"
            say "Added $PREFIX/bin to your PATH in $rc. Open a new terminal tab to use it."
        fi
        ;;
esac

say "Installed. Run:  vinyl"
say "Play something in Music or Spotify first. To try it without:  vinyl --demo"
say "Uninstall:  rm \"$PREFIX/bin/vinyl\" && rm -rf ~/Library/Caches/vinyl"
