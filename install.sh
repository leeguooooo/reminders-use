#!/bin/sh
# reminders-use installer: GitHub Release, no token, no administrator password.
#   curl -fsSL https://raw.githubusercontent.com/leeguooooo/reminders-use/main/install.sh | sh
set -eu

REPO="leeguooooo/reminders-use"
BIN_DIR="${REMINDERS_USE_INSTALL_DIR:-$HOME/.local/bin}"
# The app keeps this place: the command is a link into it.
APP_DIR="$HOME/Library/Application Support/reminders-use"
APP="$APP_DIR/reminders-use.app"

[ "$(uname -s)" = Darwin ] || { echo "reminders-use needs macOS (Apple Reminders)" >&2; exit 1; }
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "reminders-use needs macOS 14 or later" >&2; exit 1; }

asset="reminders-use-darwin-universal.tar.gz"
url="${REMINDERS_USE_URL:-https://github.com/$REPO/releases/latest/download}/$asset"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "downloading $url"
curl -fsSL "$url" -o "$tmp/$asset"
curl -fsSL "$url.sha256" -o "$tmp/$asset.sha256"
expected=$(awk '{print $1}' "$tmp/$asset.sha256")
actual=$(shasum -a 256 "$tmp/$asset" | awk '{print $1}')
if [ -z "$expected" ] || [ "$expected" != "$actual" ]; then
  echo "sha256 mismatch: expected $expected got $actual" >&2
  exit 1
fi
tar -xzf "$tmp/$asset" -C "$tmp"
new="$tmp/reminders-use.app"
# The Reminders grant belongs to this identity. Another one would have to ask again.
codesign --verify --strict -R '=identifier "com.leeguooooo.reminders-use" and anchor apple generic and certificate leaf[subject.OU] = "6ZPXG4KVVS"' "$new" \
  || { echo "the download is not signed by the publisher of reminders-use" >&2; exit 1; }
"$new/Contents/MacOS/reminders-use" version >/dev/null

mkdir -p "$APP_DIR" "$BIN_DIR"
chmod 700 "$APP_DIR"
staged="$APP_DIR/.new.$$.app"; old="$APP_DIR/.old.$$.app"
cp -R "$new" "$staged"
if [ -d "$APP" ]; then
  "$APP/Contents/MacOS/reminders-use" quit >/dev/null 2>&1 || true
  mv "$APP" "$old"
fi
mv "$staged" "$APP"
rm -rf "$old"
ln -sfn "$APP/Contents/MacOS/reminders-use" "$BIN_DIR/reminders-use"
echo "installed: $BIN_DIR/reminders-use $("$BIN_DIR/reminders-use" version)"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "note: add $BIN_DIR to your PATH" ;;
esac
if [ "${REMINDERS_USE_INSTALL_SKILLS:-1}" != "0" ]; then
  "$BIN_DIR/reminders-use" skill install || echo "warning: skill install failed; rerun: reminders-use skill install" >&2
fi
echo "next: reminders-use authorize   (macOS asks once)"
