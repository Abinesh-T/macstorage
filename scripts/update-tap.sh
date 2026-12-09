#!/usr/bin/env bash
#===============================================================================
# update-tap.sh — write a release's formula and cask into the Homebrew tap.
#
#   scripts/update-tap.sh <version> <path/to/homebrew-tap> [--app-zip FILE]
#
# Copies Formula/macstorage.rb and Casks/macstorage-app.rb from this repo into
# the tap, with the release's url, version and checksums filled in:
#
#   formula  sha256 of the source tarball GitHub serves for the tag
#   cask     sha256 of MacStorage-<version>.zip attached to the release, or of
#            --app-zip FILE when it is already on disk (the release workflow)
#
# The release workflow runs this after publishing and pushes the result. Run
# it by hand only when that job was skipped. It never commits or pushes.
#===============================================================================
set -euo pipefail

REPO="${MACSTORAGE_REPO:-abinesh-t/macstorage}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

die(){ printf 'update-tap: %s\n' "$1" >&2; exit 1; }

VER="${1:-}"; TAP="${2:-}"; APP_ZIP=""
[ -n "$VER" ] && [ -n "$TAP" ] || die "usage: $0 <version> <path/to/homebrew-tap> [--app-zip FILE]"
shift 2
while [ $# -gt 0 ]; do
  case "$1" in
    --app-zip) [ -f "${2:-}" ] || die "--app-zip needs an existing file"; APP_ZIP="$2"; shift ;;
    *)         die "unknown option $1" ;;
  esac
  shift
done

VER="${VER#v}"
[ -d "$TAP/.git" ] || die "$TAP is not a git checkout of the tap"

script_ver=$(grep -m1 '^VERSION=' "$ROOT/src/core.sh" | cut -d'"' -f2)
[ "$script_ver" = "$VER" ] || die "src/core.sh says $script_ver, not $VER: check out the tag first"

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

# Fetch, refusing an error page that a proxy might serve with status 200.
fetch(){
  curl -fsSL "$1" -o "$2" || die "could not download $1 — is the release published?"
}
sha_of(){ shasum -a 256 "$1" | awk '{print $1}'; }

tarball_url="https://github.com/$REPO/archive/refs/tags/v$VER.tar.gz"
fetch "$tarball_url" "$work/src.tar.gz"
tar -tzf "$work/src.tar.gz" >/dev/null 2>&1 || die "$tarball_url is not a tarball"
src_sha=$(sha_of "$work/src.tar.gz")

if [ -z "$APP_ZIP" ]; then
  APP_ZIP="$work/MacStorage-$VER.zip"
  fetch "https://github.com/$REPO/releases/download/v$VER/MacStorage-$VER.zip" "$APP_ZIP"
fi
unzip -tq "$APP_ZIP" >/dev/null || die "$APP_ZIP is not a zip"
app_sha=$(sha_of "$APP_ZIP")

mkdir -p "$TAP/Formula" "$TAP/Casks"
sed -E \
  -e "s#^(  url )\"[^\"]*\"#\\1\"$tarball_url\"#" \
  -e "s#^(  sha256 )\"[^\"]*\"#\\1\"$src_sha\"#" \
  "$ROOT/Formula/macstorage.rb" > "$TAP/Formula/macstorage.rb"
sed -E \
  -e "s#^(  version )\"[^\"]*\"#\\1\"$VER\"#" \
  -e "s#^(  sha256 )\"[^\"]*\"#\\1\"$app_sha\"#" \
  "$ROOT/Casks/macstorage-app.rb" > "$TAP/Casks/macstorage-app.rb"

# Every value must have been replaced; a template line that no longer matches
# the pattern above would otherwise ship the repo's placeholder.
grep -q "\"$src_sha\"" "$TAP/Formula/macstorage.rb" || die "formula sha256 was not written"
grep -q "\"$app_sha\"" "$TAP/Casks/macstorage-app.rb" || die "cask sha256 was not written"
grep -q "^  version \"$VER\"" "$TAP/Casks/macstorage-app.rb" || die "cask version was not written"

printf 'tap updated for %s\n  formula  %s\n  cask     %s\n' "$VER" "$src_sha" "$app_sha"
git -C "$TAP" status --short
