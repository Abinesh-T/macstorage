#!/usr/bin/env bash
#===============================================================================
# macstorage test suite
#
#   bash tests/run.sh                                  test the sources
#   MACSTORAGE_BIN=dist/macstorage bash tests/run.sh   test the built file
#
# Runs macstorage against a throwaway $HOME populated with fake caches.
# Never touches your real home directory.
#
# Cases live in tests/cases/ and run in filename order, in this one shell.
# Some build on the sandbox state the previous section left behind; each file
# says so where it does.
#===============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${MACSTORAGE_BIN:-$ROOT/bin/macstorage}"
case "$SCRIPT" in /*) ;; *) SCRIPT="$PWD/$SCRIPT" ;; esac
[ -f "$SCRIPT" ] || { echo "not found: $SCRIPT  (for dist/macstorage, run: make build)" >&2; exit 2; }

# Everything that ends up in the released file, for the static checks.
# shellcheck disable=SC2034  # read by tests/cases/01-static.sh
CODE=("$SCRIPT" "$ROOT"/src/*.sh "$ROOT"/src/commands/*.sh)

# shellcheck source=tests/lib/harness.sh
. "$ROOT/tests/lib/harness.sh"

printf '%smacstorage test suite%s  %s\n' "$B" "$N" "${SCRIPT#"$ROOT"/}"

for case_file in "$ROOT"/tests/cases/*.sh; do
  # shellcheck source=/dev/null  # each case file is linted on its own
  . "$case_file"
done

printf '\n%s────────────────────────%s\n' "$B" "$N"
printf ' %s%d passed%s' "$G" "$PASS" "$N"
[ "$FAIL" -gt 0 ] && printf '  %s%d failed%s' "$R" "$FAIL" "$N"
printf '\n'
[ "$FAIL" = 0 ] || exit 1
