#!/usr/bin/env bash
#===============================================================================
# build-app.sh — build dist/MacStorage.app, the native Mac app.
#
#   scripts/build-app.sh                       this Mac's architecture, ad-hoc signed
#   scripts/build-app.sh --universal --zip     what a release ships
#   scripts/build-app.sh --sign "Developer ID Application: Name (TEAMID)"
#
#   --universal   one binary for Apple silicon and Intel (needs full Xcode)
#   --sign ID     sign with this identity, hardened runtime and a timestamp,
#                 as notarization requires; without it the app is ad-hoc
#                 signed, which runs on the Mac that built it
#   --zip         also write dist/MacStorage-<version>.zip for a release
#
# The app is a window onto the same engine as the command line: the built
# single-file macstorage is copied into the bundle and the app runs it.
#===============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/dist/MacStorage.app"

die(){ printf 'build-app: %s\n' "$1" >&2; exit 1; }

UNIVERSAL=0; IDENTITY=""; ZIP=0
while [ $# -gt 0 ]; do
  case "$1" in
    --universal) UNIVERSAL=1 ;;
    --sign)      [ -n "${2:-}" ] || die "--sign needs an identity"; IDENTITY="$2"; shift ;;
    --zip)       ZIP=1 ;;
    *)           die "unknown option $1 (see the header of this script)" ;;
  esac
  shift
done

command -v swift >/dev/null || die "swift not found — install Xcode or its command line tools"

bash "$ROOT/scripts/build.sh"
VERSION=$("$ROOT/dist/macstorage" --version | awk '{print $2}')

# --arch twice builds both slices and joins them; the products then land in
# a different directory, which --show-bin-path reports for the same flags.
build_flags=(-c release --package-path "$ROOT/app")
[ "$UNIVERSAL" = 1 ] && build_flags+=(--arch arm64 --arch x86_64)
swift build "${build_flags[@]}"
BIN="$(swift build "${build_flags[@]}" --show-bin-path)/MacStorage"
[ -x "$BIN" ] || die "swift build produced no binary at $BIN"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacStorage"
cp "$ROOT/dist/macstorage" "$APP/Contents/Resources/macstorage"

# The icon is drawn by a script and converted here, so no binary is committed.
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
swift "$ROOT/scripts/make-icon.swift" "$work/icon.png"
mkdir "$work/AppIcon.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$work/icon.png" --out "$work/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" "$work/icon.png" --out "$work/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$work/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>MacStorage</string>
  <key>CFBundleDisplayName</key><string>MacStorage</string>
  <key>CFBundleIdentifier</key><string>io.github.abinesh-t.macstorage</string>
  <key>CFBundleExecutable</key><string>MacStorage</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0-or-later</string>
  <key>NSAppleEventsUsageDescription</key><string>MacStorage asks Finder to move an app to the Trash when the app belongs to an administrator, so Finder can ask for the password.</string>
</dict>
</plist>
PLIST

# Sign the bundled script before the bundle: codesign seals what is inside,
# and notarization rejects any executable file that carries no signature.
if [ -n "$IDENTITY" ]; then
  sign=(codesign --force --timestamp --options runtime --sign "$IDENTITY")
  "${sign[@]}" "$APP/Contents/Resources/macstorage"
  "${sign[@]}" --entitlements "$ROOT/app/MacStorage.entitlements" "$APP"
  codesign --verify --strict --deep "$APP" || die "the signature does not verify"
  signed_as="$IDENTITY"
else
  # The hardened runtime needs no certificate. Without it, anything running as
  # the user could start the app with an injected library (DYLD_INSERT_LIBRARIES)
  # and use the folder access the user granted it.
  sign=(codesign --force --options runtime --sign -)
  "${sign[@]}" "$APP/Contents/Resources/macstorage" >/dev/null 2>&1 || die "ad-hoc code signing failed"
  "${sign[@]}" --entitlements "$ROOT/app/MacStorage.entitlements" "$APP" >/dev/null 2>&1 || die "ad-hoc code signing failed"
  signed_as="ad-hoc, hardened runtime (runs on this Mac; others must allow it in Privacy & Security)"
fi

printf 'built %s\n  version  %s\n  arch     %s\n  signed   %s\n' \
       "$APP" "$VERSION" "$(lipo -archs "$APP/Contents/MacOS/MacStorage")" "$signed_as"

if [ "$ZIP" = 1 ]; then
  # ditto keeps the signature and extended attributes that `zip` would drop.
  out="$ROOT/dist/MacStorage-$VERSION.zip"
  rm -f "$out"
  ditto -c -k --keepParent "$APP" "$out"
  printf '  zip      %s\n' "$out"
fi
