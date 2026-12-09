# shellcheck shell=bash
#===============================================================================
# core — version, run state, terminal output helpers
#===============================================================================

VERSION="1.1.0"
CFG_DIR="$HOME/.config/macstorage"
CFG_FILE="$CFG_DIR/config"
H="$HOME"

# Run state. Defaults here; parse_args (cli.sh) is the only writer of the flags.
APPLY=0; CONFIRM=0; WRITE_REPORT=1
PICK=0; FIND=0; DOCKER_INFO=0; JSON=0; STATUS=0; INSTALL=0
# --only <path>, repeatable. A count is kept because bash 3.2 treats an empty
# array as unset under `set -u`.
ONLY=(); ONLY_COUNT=0
APPS=0; UNINSTALL=""; SYSTEM=0
DEV=0; DRIVES=0; SHOW_LOG=0; LOG_ALL=0; RUN_CMD=""; LOGGED_OUTPUT=""
DOCTOR=0; UNLINK=0; DO_LINK=0; LINKS=0; VENVS=0; VENV_ACTION=""; LINK_ROOT=""; DEVCACHE=""
LEVEL=2; LEVEL_SET=0; ERASE_SIMS=0
RECLAIMED=0

#--- colour --------------------------------------------------------------------
if [ -t 1 ]; then B=$'\033[1m'; D=$'\033[2m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; C=$'\033[36m'; N=$'\033[0m'
else B=""; D=""; G=""; Y=""; R=""; C=""; N=""; fi

#--- output --------------------------------------------------------------------
hdr(){ printf '\n%s== %s%s\n' "$B" "$1" "$N"; }
sub(){ printf '\n%s   %s%s\n' "$D" "$1" "$N"; }
ok(){   printf '  %sok%s      %s\n' "$G" "$N" "$1"; }
warn(){ printf '  %swarn%s    %s\n' "$Y" "$N" "$1"; }
err(){  printf '  %sfail%s    %s\n' "$R" "$N" "$1"; }
human(){ awk -v b="${1:-0}" 'BEGIN{s="B KB MB GB TB";split(s,u," ");i=1;
         while(b>=1024&&i<5){b/=1024;i++} printf (i==1?"%d %s":"%.1f %s"),b,u[i]}'; }
tilde(){ case "$1" in "$H"/*) printf '~%s' "${1#$H}" ;; *) printf '%s' "$1" ;; esac; }
# <word> -> the word as it must be typed into bash or zsh: as-is when it holds
# only characters neither shell reads specially, otherwise in single quotes.
# Every command macstorage suggests quotes names this way: inside double
# quotes a file called "invoice$(…).dmg" would run when the suggestion is
# pasted. No "=" in the plain set: zsh expands a word starting with one.
shq(){
  case "$1" in
    ''|*[!A-Za-z0-9@%+:,./_-]*) local q="'\\''"; printf "'%s'" "${1//\'/$q}" ;;
    *) printf '%s' "$1" ;;
  esac
}
# <text> -> the text with control characters shown as "?", for printing names
# found on disk: an escape sequence in a name could rewrite the line around it.
safe_name(){ printf '%s' "$1" | LC_ALL=C tr '\000-\037\177' '?'; }

# <text> -> success when a program whose command line contains that text is
# running. Fixed text, not a pattern: callers pass folder paths, and a name
# like "proj (v2)" read as a regular expression no longer matches itself.
# File tools that only read the folder are not "using" it: another macstorage
# scan measuring the same path with du/find/stat must not block a move.
# MACSTORAGE_PROC_TAG is the test seam: when set, only processes carrying it
# count, so a real Gradle daemon on the test machine cannot change a result.
in_use(){
  local pid args name procs
  procs=$(ps -axo pid=,args= 2>/dev/null)   # captured first: no pipe for pipefail to trip on
  while read -r pid args; do
    case "$args" in *"$1"*) ;; *) continue ;; esac
    [ "$pid" = "$$" ] && continue
    if [ -n "${MACSTORAGE_PROC_TAG:-}" ]; then
      case "$args" in *"$MACSTORAGE_PROC_TAG"*) ;; *) continue ;; esac
    fi
    # The program's own name: ps reports a path, or for a process started
    # with a custom argv[0] the whole command line ("du -sk /path").
    name=$(ps -o comm= -p "$pid" 2>/dev/null); name=${name%% *}; name=${name##*/}
    case "$name" in ''|du|find|stat|rsync|ls|ps) continue ;; esac
    return 0
  done <<PROCS
$procs
PROCS
  return 1
}

# <value> <max> [width] -> a block bar. Any non-zero value shows at least one
# block, so a small item never looks like nothing. Built in a loop rather than
# by slicing a string: bash 3.2 slices bytes, not characters, in the C locale.
bar(){
  local v="${1:-0}" max="${2:-0}" w="${3:-24}" n i on="" off=""
  [ "$max" -gt 0 ] || max=1
  n=$(( v * w / max ))
  [ "$v" -gt 0 ] && [ "$n" -eq 0 ] && n=1
  [ "$n" -gt "$w" ] && n=$w
  for ((i=0;i<w;i++)); do
    # Braces are required: bash 3.2 reads the bytes of █ as part of the name.
    if [ "$i" -lt "$n" ]; then on="${on}█"; else off="${off}░"; fi
  done
  printf '%s%s%s%s%s%s' "$C" "$on" "$N" "$D" "$off" "$N"
}
