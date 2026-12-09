# shellcheck shell=bash
#===============================================================================
# core — version, run state, terminal output helpers
#===============================================================================

VERSION="1.0.0"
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
DOCTOR=0; UNLINK=0; DO_LINK=0; LINKS=0; VENVS=0; VENV_ACTION=""; LINK_ROOT=""; DEVCACHE=""
LEVEL=2; LEVEL_SET=0; ERASE_SIMS=0; DOCKER_PRUNE=0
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

# <pgrep -f pattern> -> success when a program whose command line matches is
# running. File tools that only read the folder are not "using" it: another
# macstorage scan measuring the same path with du/find/stat must not block a move.
in_use(){
  local pid
  for pid in $(pgrep -f "$1" 2>/dev/null); do
    case "$(ps -o comm= -p "$pid" 2>/dev/null)" in
      ''|*/du|du|*/find|find|*/stat|stat|*/rsync|rsync|*/ls|ls) continue ;;
    esac
    return 0
  done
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
