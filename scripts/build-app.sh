#!/usr/bin/env bash
#===============================================================================
# build-app.sh — build dist/MacStorage.app, the native Mac app.
#
#   scripts/build-app.sh
#
# The app is a window onto the same engine as the command line: the built
# single-file macstorage is copied into the bundle and the app runs it. Needs
# Xcode's Swift toolchain. The result is ad-hoc signed, which is enough to run
# on this Mac; distributing it to others needs a Developer ID and notarization.
#===============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/dist/MacStorage.app"

die(){ printf 'build-app: %s\n' "$1" >&2; exit 1; }
command -v swift >/dev/null || die "swift not found — install Xcode or its command line tools"

bash "$ROOT/scripts/build.sh"
VERSION=$("$ROOT/dist/macstorage" --version | awk '{print $2}')

swift build -c release --package-path "$ROOT/app"
BIN="$(swift build -c release --package-path "$ROOT/app" --show-bin-path)/MacStorage"
[ -x "$BIN" ] || die "swift build produced no binary at $BIN"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacStorage"
cp "$ROOT/dist/macstorage" "$APP/Contents/Resources/macstorage"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>MacStorage</string>
  <key>CFBundleDisplayName</key><string>MacStorage</string>
  <key>CFBundleIdentifier</key><string>io.github.abinesh-t.macstorage</string>
  <key>CFBundleExecutable</key><string>MacStorage</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>MacStorage asks Finder to move an app to the Trash when the app belongs to an administrator, so Finder can ask for the password.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || die "ad-hoc code signing failed"
printf 'built %s (version %s)\n  open "%s"\n' "$APP" "$VERSION" "$APP"
