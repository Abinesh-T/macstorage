#!/usr/bin/env bash
#===============================================================================
# macstorage test suite
#
#   bash tests/test.sh
#
# Runs the script against a throwaway $HOME populated with fake caches.
# Never touches your real home directory.
#
# Note: output is captured into variables rather than piped into `grep -q`.
# `grep -q` exits on first match, which SIGPIPEs the producer, which `pipefail`
# then reports as a failure. Capture first, match second.
#===============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/macstorage"
PASS=0; FAIL=0

if [ -t 1 ]; then G=$'\033[32m'; R=$'\033[31m'; B=$'\033[1m'; N=$'\033[0m'
else G=""; R=""; B=""; N=""; fi

ok(){  PASS=$((PASS+1)); printf '  %sPASS%s %s\n' "$G" "$N" "$1"; }
bad(){ FAIL=$((FAIL+1)); printf '  %sFAIL%s %s\n' "$R" "$N" "$1"
       [ -n "${2:-}" ] && printf '        %s\n' "$2"; return 0; }
check(){ if [ "$2" = 0 ]; then ok "$1"; else bad "$1" "${3:-}"; fi; }

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

run(){ HOME="$SANDBOX" bash "$SCRIPT" "$@" 2>&1; }
has(){    case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }
hasnt(){  case "$1" in *"$2"*) return 1 ;; *) return 0 ;; esac; }

fixture(){
  rm -rf "${SANDBOX:?}"/* "${SANDBOX:?}"/.[!.]* 2>/dev/null
  mkdir -p "$SANDBOX"/.Trash \
           "$SANDBOX"/.npm/_cacache \
           "$SANDBOX"/.gradle/caches \
           "$SANDBOX"/Library/Caches/Yarn \
           "$SANDBOX"/Library/Developer/Xcode/DerivedData \
           "$SANDBOX/Library/Developer/Xcode/iOS DeviceSupport" \
           "$SANDBOX"/Documents "$SANDBOX"/Desktop "$SANDBOX"/Pictures
  head -c 2000000 /dev/urandom > "$SANDBOX"/.Trash/junk
  head -c 4000000 /dev/urandom > "$SANDBOX"/.npm/_cacache/pkg
  head -c 3000000 /dev/urandom > "$SANDBOX"/.gradle/caches/dep
  head -c 3000000 /dev/urandom > "$SANDBOX"/Library/Caches/Yarn/pkg
  head -c 5000000 /dev/urandom > "$SANDBOX"/Library/Developer/Xcode/DerivedData/build
  head -c 6000000 /dev/urandom > "$SANDBOX/Library/Developer/Xcode/iOS DeviceSupport/sym"
  echo "important" > "$SANDBOX"/Documents/thesis.txt
  echo "important" > "$SANDBOX"/Desktop/notes.txt
  echo "important" > "$SANDBOX"/Pictures/holiday.jpg
}

printf '%smacstorage test suite%s\n\n' "$B" "$N"

#-- static ---------------------------------------------------------------------
printf '%sstatic%s\n' "$B" "$N"
bash -n "$SCRIPT" 2>/dev/null; check "script parses" $?

net=$(grep -nE '^[^#]*\b(curl|wget|nc)\b' "$SCRIPT" | grep -v 'echo\|printf' || true)
[ -z "$net" ]; check "makes no network calls" $? "$net"

glob=$(grep -n 'rm -rf .*Caches/\*' "$SCRIPT" || true)
[ -z "$glob" ]; check "no blind wildcard deletion" $? "$glob"

out=$(run --version);  has "$out" "macstorage 1"; check "--version prints a version" $?
out=$(run --help);     has "$out" "THE SHORT VERSION"; check "--help renders" $?
out=$(run --badflag);  has "$out" "unknown flag"; check "rejects unknown flags" $?

#-- dry run --------------------------------------------------------------------
printf '\n%sdry run%s\n' "$B" "$N"
fixture
before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
run --deep --no-report > /dev/null
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ]; check "dry run deletes nothing ($before files, unchanged)" $?

out=$(run --no-report); has "$out" "dry run"; check "dry run is announced" $?

#-- tiers ----------------------------------------------------------------------
printf '\n%stiers%s\n' "$B" "$N"
fixture; out=$(run --junk --no-report)
hasnt "$out" "_cacache";        check "--junk excludes level 2 items" $?
has   "$out" ".Trash";          check "--junk includes level 1 items" $?

fixture; out=$(run --no-report)
has   "$out" "_cacache";        check "--safe includes level 2 items" $?
hasnt "$out" "Xcode/iOS DeviceSupport"; check "--safe excludes level 3 items" $?

fixture; out=$(run --deep --no-report)
has   "$out" "Xcode/iOS DeviceSupport"; check "--deep includes level 3 items" $?

fixture; out=$(run --max --no-report)
has   "$out" "requires --yes";  check "--max refuses without --yes" $?

#-- apply ----------------------------------------------------------------------
printf '\n%sapply%s\n' "$B" "$N"
fixture; run --junk --apply --no-report > /dev/null
[ ! -e "$SANDBOX/.Trash" ];      check "--apply removes level 1 targets" $?
[ -e "$SANDBOX/.npm/_cacache" ]; check "--apply leaves higher tiers alone" $?

fixture; run --deep --apply --no-report > /dev/null
[ -f "$SANDBOX/Documents/thesis.txt" ];  check "Documents survive --deep --apply" $?
[ -f "$SANDBOX/Desktop/notes.txt" ];     check "Desktop survives --deep --apply" $?
[ -f "$SANDBOX/Pictures/holiday.jpg" ];  check "Pictures survive --deep --apply" $?
[ ! -e "$SANDBOX/.npm/_cacache" ];       check "caches are actually removed" $?

#-- idempotency ----------------------------------------------------------------
printf '\n%sidempotency%s\n' "$B" "$N"
out=$(run --deep --apply --no-report)
has "$out" "Reclaimable at this level: 0 B"; check "second --apply finds nothing" $?
hasnt "$out" "No such file";                 check "second run produces no errors" $?

#-- relocation -----------------------------------------------------------------
printf '\n%srelocation%s\n' "$B" "$N"
fixture                                  # fixture first: it wipes the sandbox
EXT="$SANDBOX/ext"; mkdir -p "$EXT"      # then create the fake external drive
run --doctor --link "$EXT" --apply --no-report > /dev/null
[ -L "$SANDBOX/.gradle" ];                check "--link creates a symlink" $?
[ -f "$EXT/devcache/gradle/caches/dep" ]; check "--link preserves file contents" $?

out=$(run --doctor --apply --no-report)
has "$out" "ok"; check "re-linking is a no-op" $?

rm -rf "$EXT/devcache/gradle"
out=$(run --doctor --apply --no-report)
has "$out" "recreating"; check "broken link target is repaired" $?
[ -d "$EXT/devcache/gradle" ]; check "repair recreates the target directory" $?

# cleaning a relocated dir must empty its contents, never remove the link
mkdir -p "$EXT/devcache/npm/_cacache"
head -c 1000000 /dev/urandom > "$EXT/devcache/npm/_cacache/pkg"
run --apply --no-report > /dev/null
[ -L "$SANDBOX/.npm" ]; check "cleaning a relocated dir preserves the symlink" $?
[ ! -e "$EXT/devcache/npm/_cacache/pkg" ]; check "cleaning a relocated dir empties it" $?

#-- unmounted drive ------------------------------------------------------------
printf '\n%sunmounted drive%s\n' "$B" "$N"
rm -rf "$EXT"
out=$(run --doctor --apply --no-report)
has "$out" "not mounted"; check "refuses to touch links when target is gone" $?
[ -L "$SANDBOX/.gradle" ]; check "dangling links are left intact, not deleted" $?
out=$(run --status)
has "$out" "dangling"; check "--status reports dangling links" $?

#-- reports --------------------------------------------------------------------
printf '\n%sreports%s\n' "$B" "$N"
fixture
run --deep > /dev/null
n=$(ls "$SANDBOX"/.config/macstorage/report-*.txt 2>/dev/null | wc -l | tr -d ' ')
[ "$n" -ge 1 ]; check "writes a report by default" $?
run --deep --no-report > /dev/null
n2=$(ls "$SANDBOX"/.config/macstorage/report-*.txt 2>/dev/null | wc -l | tr -d ' ')
[ "$n" = "$n2" ]; check "--no-report writes nothing" $?

#-- summary --------------------------------------------------------------------
printf '\n%s────────────────────────%s\n' "$B" "$N"
printf ' %s%d passed%s' "$G" "$PASS" "$N"
[ "$FAIL" -gt 0 ] && printf '  %s%d failed%s' "$R" "$FAIL" "$N"
printf '\n'
[ "$FAIL" = 0 ] || exit 1
