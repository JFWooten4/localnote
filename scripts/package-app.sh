#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Packaging requires macOS." >&2
  exit 1
fi

app="$PWD/dist/Localnote.app"
plist="$app/Contents/Info.plist"
binary="$app/Contents/MacOS/Localnote"
test -x "$binary"
/usr/bin/plutil -lint "$plist"
/usr/bin/codesign --verify --strict "$app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" == com.jfwooten4.localnote ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$plist")" == Localnote ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$plist")" == APPL ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$plist")" == 13.0 ]]
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
if [[ "${GITHUB_REF_TYPE:-}" == tag ]]; then
  [[ "$GITHUB_REF_NAME" == "v$version" ]] || {
    echo "Release tag does not match bundle version $version." >&2
    exit 1
  }
fi

arch="$(/usr/bin/lipo -archs "$binary")"
case "$arch" in
  arm64|x86_64) ;;
  *) echo "Unexpected executable architecture: $arch" >&2; exit 1 ;;
esac
archive="Localnote-macOS-$arch.zip"

stage="$(mktemp -d /tmp/localnote-distribution.XXXXXX)"
trap 'rm -rf "$stage"' EXIT
/usr/bin/ditto -c -k --keepParent "$app" "$stage/$archive"
mkdir -p "$stage/extracted" "$stage/home" "$stage/tmp"
/usr/bin/ditto -x -k "$stage/$archive" "$stage/extracted"
extracted="$stage/extracted/Localnote.app"
/usr/bin/codesign --verify --strict "$extracted"
# Run the actual release executable from outside the source/build tree, without
# toolchain environment variables or networking, using isolated scratch storage.
(
  cd "$stage"
  /usr/bin/env -i PATH=/usr/bin:/bin HOME="$stage/home" TMPDIR="$stage/tmp/" \
    /usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' \
    "$extracted/Contents/MacOS/Localnote" --verify-offline
)
(
  cd "$stage"
  /usr/bin/shasum -a 256 "$archive" > "$archive.sha256"
  /usr/bin/shasum -a 256 -c "$archive.sha256"
)
mv "$stage/$archive" "$stage/$archive.sha256" "$PWD/dist/"
printf 'Packaged %s\n' "$PWD/dist/$archive"
