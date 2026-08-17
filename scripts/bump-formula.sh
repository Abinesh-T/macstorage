#!/usr/bin/env bash
#===============================================================================
# bump-formula.sh — update the Homebrew formula for a new macstorage release.
#
#   scripts/bump-formula.sh 1.1.0 [path/to/homebrew-tap]
#
# Downloads the release tarball for the given version, computes its sha256, and
# rewrites `url` and `sha256` in the formula. Prints a diff and asks before
# writing. Does not commit or push.
#
# Run this AFTER the git tag is pushed and the GitHub release exists.
#===============================================================================
set -euo pipefail

REPO="${MACSTORAGE_REPO:-abinesh-t/macstorage}"
VER="${1:-}"
TAP="${2:-}"

if [ -t 1 ]; then B=$'\033[1m'; G=$'\033[32m'; R=$'\033[31m'; N=$'\033[0m'
else B=""; G=""; R=""; N=""; fi
die(){ printf '%serror:%s %s\n' "$R" "$N" "$1" >&2; exit 1; }

[ -n "$VER" ] || die "usage: $0 <version> [path/to/homebrew-tap]
example: $0 1.1.0 ~/code/homebrew-tap"

VER="${VER#v}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Locate the formula: prefer the tap if given, else the copy in this repo.
if [ -n "$TAP" ]; then
  FORMULA="$TAP/Formula/macstorage.rb"
  [ -f "$FORMULA" ] || die "no formula at $FORMULA"
else
  FORMULA="$ROOT/Formula/macstorage.rb"
  printf '%snote:%s no tap path given, editing the copy in this repo:\n      %s\n\n' \
         "$B" "$N" "$FORMULA"
fi

# The version in the formula should match the script it ships.
SCRIPT_VER=$(grep -m1 '^VERSION=' "$ROOT/macstorage" | cut -d'"' -f2)
if [ "$SCRIPT_VER" != "$VER" ]; then
  die "VERSION in macstorage is $SCRIPT_VER but you asked for $VER.
Bump the script first, then tag, then run this."
fi

URL="https://github.com/$REPO/archive/refs/tags/v$VER.tar.gz"
printf '%sfetching%s %s\n' "$B" "$N" "$URL"

tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
curl -fsSL "$URL" -o "$tmp" || die "could not download the tarball.
Is the tag pushed and the release published?"

# A GitHub 404 page is still a 200 for some proxies; sanity-check it's a tarball.
tar -tzf "$tmp" >/dev/null 2>&1 || die "downloaded file is not a valid tarball"

SHA=$(shasum -a 256 "$tmp" | awk '{print $1}')
printf '%ssha256%s   %s\n\n' "$B" "$N" "$SHA"

new=$(mktemp); trap 'rm -f "$tmp" "$new"' EXIT
sed -E \
  -e "s#^(  url ).*#\\1\"$URL\"#" \
  -e "s#^(  sha256 ).*#\\1\"$SHA\"#" \
  "$FORMULA" > "$new"

if diff -u "$FORMULA" "$new" > /dev/null; then
  printf '%sformula already up to date%s\n' "$G" "$N"; exit 0
fi

diff -u "$FORMULA" "$new" | sed -n '4,$p'
printf '\nwrite these changes? [y/N] '
read -r ans
case "$ans" in
  y|Y) cp "$new" "$FORMULA"; printf '%supdated%s %s\n' "$G" "$N" "$FORMULA" ;;
  *)   printf 'cancelled\n'; exit 0 ;;
esac

cat <<EOF

Next:
  cd $(dirname "$(dirname "$FORMULA")")
  git add -A && git commit -m "macstorage $VER" && git push

Then verify:
  brew update && brew upgrade macstorage && macstorage --version
EOF
