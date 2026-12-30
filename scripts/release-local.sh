#!/bin/sh
# release-local.sh <version> [--dry-run] : build, sign, notarize, publish, from the Mac that has the certificate.
#   NOTARY_PROFILE  notarytool keychain profile (needed unless --dry-run)
#   BUILD_HOST      build and test over ssh there; unset: on this Mac
#   SIGN_IDENTITY   see packaging/bundle.sh
# --dry-run stops before anything leaves this Mac for Apple or GitHub.
set -eu
cd "$(dirname "$0")/.."
v=${1:?version, such as 0.1.0}; v=${v#v}
dry=${2:-}
[ -z "$dry" ] || [ "$dry" = --dry-run ] || { echo "unknown option: $dry" >&2; exit 2; }
repo=leeguooooo/reminders-use
a=reminders-use-darwin-universal.tar.gz

mkdir -p dist/bin
scripts/release-notes.sh "$v" > dist/notes.md
[ -z "$(git status --porcelain)" ] || { echo "commit first: a release is built from a commit" >&2; exit 1; }
commit=$(git rev-parse HEAD)
if [ "$dry" != --dry-run ]; then
  : "${NOTARY_PROFILE:?set it to the notarytool keychain profile}"
  [ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$commit" ] || { echo "push main first" >&2; exit 1; }
  if gh release view "v$v" -R "$repo" >/dev/null 2>&1; then echo "v$v is out already" >&2; exit 1; fi
fi

build='set -eu; swift test >&2; swift build -c release --arch arm64 --arch x86_64 >&2; cat "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/reminders-use"'
if [ -n "${BUILD_HOST:-}" ]; then
  # What is committed, nothing else, in a folder of its own.
  dir=$(ssh "$BUILD_HOST" 'mktemp -d')
  trap 'ssh "$BUILD_HOST" "rm -rf \"$dir\""' EXIT
  git archive "$commit" | ssh "$BUILD_HOST" "tar -x -C '$dir'"
  ssh "$BUILD_HOST" "cd '$dir' && $build" > dist/bin/reminders-use
else
  sh -c "$build" > dist/bin/reminders-use
fi
chmod +x dist/bin/reminders-use
for arch in arm64 x86_64; do lipo -archs dist/bin/reminders-use | grep -qw "$arch" || { echo "no $arch in the build" >&2; exit 1; }; done

packaging/bundle.sh "$v" dist/bin/reminders-use
app=dist/reminders-use.app
[ "$("$app/Contents/MacOS/reminders-use" version)" = "$v" ]
if [ "$dry" = --dry-run ]; then echo "ready to notarize: $app ($v, $commit)"; exit 0; fi

ditto -c -k --keepParent "$app" dist/notarize.zip
xcrun notarytool submit dist/notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m
rm -f dist/notarize.zip
xcrun stapler staple "$app"
spctl -a -vvv -t exec "$app"

tar -czf "dist/$a" -C dist reminders-use.app
(cd dist && shasum -a 256 "$a" > "$a.sha256")
gh release create "v$v" -R "$repo" --target "$commit" --title "v$v" --notes-file dist/notes.md "dist/$a" "dist/$a.sha256"
