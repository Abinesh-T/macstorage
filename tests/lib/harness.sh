# shellcheck shell=bash
#===============================================================================
# Test harness: assertions, the sandbox $HOME, and the base fixture.
#
# Output is captured into variables rather than piped into `grep -q`.
# `grep -q` exits on first match, which SIGPIPEs the producer, which `pipefail`
# then reports as a failure. Capture first, match second.
#===============================================================================

PASS=0; FAIL=0

if [ -t 1 ]; then G=$'\033[32m'; R=$'\033[31m'; B=$'\033[1m'; N=$'\033[0m'
else G=""; R=""; B=""; N=""; fi

section(){ printf '\n%s%s%s\n' "$B" "$1" "$N"; }
ok(){  PASS=$((PASS+1)); printf '  %sPASS%s %s\n' "$G" "$N" "$1"; }
bad(){ FAIL=$((FAIL+1)); printf '  %sFAIL%s %s\n' "$R" "$N" "$1"
       [ -n "${2:-}" ] && printf '        %s\n' "$2"; return 0; }
check(){ if [ "$2" = 0 ]; then ok "$1"; else bad "$1" "${3:-}"; fi; }

SANDBOX=$(mktemp -d)
PROC_TAG="macstorage-test-$$"
# The script prints paths under the home folder with a literal "~"; spelled
# through a variable so the checks don't read as an unexpanded tilde.
# shellcheck disable=SC2034  # read by tests/cases
TILDE='~'
trap 'rm -rf "$SANDBOX" "$SYSTEM_STANDINS"' EXIT

# Commands that change the machine itself rather than $HOME: Chrome's settings
# (`defaults write`) and the simulators (`xcrun simctl`). They ignore $HOME, so
# a test run once pointed the developer's real Chrome cache into a deleted
# sandbox. Stand-ins first on PATH record each call in $SYSTEM_CALLS instead;
# reads go through to the real `defaults`. Outside the sandbox so fixture()
# cannot wipe them.
SYSTEM_STANDINS=$(mktemp -d)
SYSTEM_CALLS="$SYSTEM_STANDINS/calls.log"
: > "$SYSTEM_CALLS"
cat > "$SYSTEM_STANDINS/defaults" <<'FAKE'
#!/bin/bash
case "${1:-}" in read|read-type|domains|find|export) exec /usr/bin/defaults "$@" ;; esac
printf 'defaults %s\n' "$*" >> "${0%/*}/calls.log"
FAKE
cat > "$SYSTEM_STANDINS/xcrun" <<'FAKE'
#!/bin/bash
printf 'xcrun %s\n' "$*" >> "${0%/*}/calls.log"
FAKE
chmod +x "$SYSTEM_STANDINS/defaults" "$SYSTEM_STANDINS/xcrun"
# The real setting as the run found it; tests/cases/18-security.sh checks it
# is unchanged. The name is unusual on purpose: a case that set its own
# FAKEBIN once took the stand-ins off PATH.
# shellcheck disable=SC2034  # read by tests/cases
REAL_CHROME_CACHE=$(/usr/bin/defaults read com.google.Chrome DiskCacheDir 2>/dev/null)

# MACSTORAGE_VOLUMES is always set, empty by default, so a run never detects
# (or touches) the external disks plugged into the machine running the suite.
# MACSTORAGE_NO_FINDER keeps a failed move from reaching the real Finder.
# MACSTORAGE_CONDA_BASE is always set too, so the real conda is never used;
# the BREW_PREFIXES and SYSTEM_JVMS seams keep --dev off the real runtimes.
# PROC_TAG: only stand-in processes carrying it count as "in use", never the
# machine's own (a Gradle daemon from Android Studio, say).
# PATH starts with the stand-ins above.
run(){ PATH="$SYSTEM_STANDINS:$PATH" HOME="$SANDBOX" MACSTORAGE_VOLUMES="${VOLUMES:-}" MACSTORAGE_NO_FINDER=1 MACSTORAGE_NO_ADMIN=1 MACSTORAGE_NO_PRUNE=1 MACSTORAGE_BIN_DIRS="${BIN_DIRS:-}" MACSTORAGE_TMP_DIRS="${TMP_DIRS:-}" MACSTORAGE_BAK_ROOTS="${BAK_ROOTS:-}" MACSTORAGE_BAK_CACHE_MIN=0 MACSTORAGE_CONDA_BASE="${CONDA_BASE:-}" MACSTORAGE_BREW_PREFIXES="${BREW_PREFIXES:-}" MACSTORAGE_SYSTEM_JVMS="${SYSTEM_JVMS:-$SANDBOX/no-jvms}" MACSTORAGE_PROC_TAG="$PROC_TAG" MACSTORAGE_APP_DIRS="${MACSTORAGE_APP_DIRS:-$SANDBOX/Applications}" bash "$SCRIPT" "$@" 2>&1; }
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
