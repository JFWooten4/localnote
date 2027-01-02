#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Localnote packaging requires macOS." >&2
  exit 1
fi

app="$PWD/dist/Localnote.app"
arch="$(/usr/bin/lipo -archs "$app/Contents/MacOS/Localnote")"
if [[ "$arch" != arm64 && "$arch" != x86_64 ]]; then
  echo "Expected a single native architecture, found: $arch" >&2
  exit 1
fi
name="Localnote-macOS-$arch.zip"
work="$(mktemp -d "${TMPDIR:-/tmp}/localnote-archive.XXXXXX")"
trap 'rm -rf "$work"' EXIT

/usr/bin/ditto -c -k --keepParent "$app" "$work/$name"
/usr/bin/ditto -x -k "$work/$name" "$work/extracted"
bundle="$work/extracted/Localnote.app"
/usr/bin/plutil -lint "$bundle/Contents/Info.plist"
/usr/bin/codesign --verify --strict "$bundle"
test -x "$bundle/Contents/MacOS/Localnote"

# Check the archived app icon, not merely the source or build staging files.
icon_file="$(/usr/bin/plutil -extract CFBundleIconFile raw -o - "$bundle/Contents/Info.plist")"
test "$icon_file" = Localnote.icns
test -s "$bundle/Contents/Resources/$icon_file"
/usr/bin/iconutil -c iconset -o "$work/verified.iconset" "$bundle/Contents/Resources/$icon_file"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [[ "$scale" = 2 ]]; then suffix="@2x"; fi
    image="$work/verified.iconset/icon_${size}x${size}${suffix}.png"
    pixels="$((size * scale))"
    dimensions="$(/usr/bin/sips -g pixelWidth -g pixelHeight "$image")"
    grep -Eq "pixelWidth: $pixels$" <<< "$dimensions"
    grep -Eq "pixelHeight: $pixels$" <<< "$dimensions"
  done
done

# Launch the extracted release binary from outside the source tree with a minimal
# environment and network access denied. The verification mode uses only a
# uniquely named temporary directory, never the user's notes.
mkdir -p "$work/home" "$work/tmp"
(
  cd "$work"
  /usr/bin/env -i PATH=/usr/bin:/bin HOME="$work/home" TMPDIR="$work/tmp/" \
    /usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' \
    "$bundle/Contents/MacOS/Localnote" --verify-offline
)
(
  cd "$work"
  /usr/bin/shasum -a 256 "$name" > "$name.sha256"
)
/bin/mv -f "$work/$name" "$work/$name.sha256" "$PWD/dist/"
printf 'Verified offline archive %s\n' "$PWD/dist/$name"
