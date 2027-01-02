#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Localnote requires macOS and the Swift toolchain." >&2
  exit 1
fi

swift build --configuration release --product Localnote
bin_dir="$(swift build --configuration release --show-bin-path)"
mkdir -p dist
stage="$(mktemp -d "$PWD/dist/.localnote.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Localnote.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin_dir/Localnote" "$app/Contents/MacOS/Localnote"
install -m 644 packaging/Info.plist "$app/Contents/Info.plist"
swift scripts/generate-app-icon.swift "$stage/Localnote.iconset"
/usr/bin/iconutil -c icns -o "$app/Contents/Resources/Localnote.icns" "$stage/Localnote.iconset"
/usr/bin/plutil -lint "$app/Contents/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict "$app"
rm -rf "$PWD/dist/Localnote.app"
mv "$app" "$PWD/dist/Localnote.app"
printf 'Built %s\n' "$PWD/dist/Localnote.app"
