#!/usr/bin/env bash
#===============================================================================
# build.sh — assemble the single-file macstorage that gets released.
#
#   scripts/build.sh [output-path]        default: dist/macstorage
#
# bin/macstorage sources one module per line from src/. This inlines each of
# those lines, in order, so the result has no dependency on the repository
# layout. The module list lives in bin/macstorage and nowhere else.
#===============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENTRY="$ROOT/bin/macstorage"
OUT="${1:-$ROOT/dist/macstorage}"

die(){ printf 'build: %s\n' "$1" >&2; exit 1; }

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

awk -v src="$ROOT/src" '
  /# build:strip$/ { next }                     # repo-only lines
  /^\. "\$SRC\// {
    file = $0; sub(/^\. "\$SRC\//, "", file); sub(/"$/, "", file)
    path = src "/" file; lines = 0
    printf "\n#--- %s\n", file
    while ((getline line < path) > 0) {
      if (line == "# shellcheck shell=bash") continue
      print line; lines++
    }
    close(path)
    if (lines == 0) { printf "build: missing or empty module %s\n", path > "/dev/stderr"; failed = 1; exit 1 }
    next
  }
  { print }
  END { exit failed }
' "$ENTRY" > "$tmp" || die "could not assemble $ENTRY"

# A module line the pattern above did not match would ship a broken file.
if grep -q '\$SRC' "$tmp"; then
  die "unresolved \$SRC reference left in the output — check the module lines in bin/macstorage"
fi
bash -n "$tmp" || die "assembled script does not parse"

mkdir -p "$(dirname "$OUT")"
install -m 0755 "$tmp" "$OUT"
printf 'built %s (%s lines, version %s)\n' "$OUT" "$(wc -l < "$OUT" | tr -d ' ')" "$("$OUT" --version | awk '{print $2}')"
