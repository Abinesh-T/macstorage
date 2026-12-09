# shellcheck shell=bash
#===============================================================================
# volumes — external disks: which are plugged in, and what on them is cleanable
#===============================================================================

# Mount points of the external disks in play. MACSTORAGE_VOLUMES is the test
# seam: when set (even to nothing) it replaces detection, colon-separated, so
# the suite never sees the host's real disks.
EXT_VOLUMES=(); EXT_COUNT=0

# The path with every link resolved; non-zero if it does not exist.
real_path(){
  local d="$1" b=""
  [ -d "$d" ] || { b="/$(basename "$d")"; d=$(dirname "$d"); }
  d=$(cd "$d" 2>/dev/null && pwd -P) || return 1
  printf '%s%s' "${d%/}" "$b"
}

# /dev/disk7s1 -> /dev/disk7: the whole disk a volume is a slice of
disk_of(){ printf '%s' "$1" | sed 's|^\(/dev/disk[0-9]*\).*|\1|'; }

# An external disk is a writable local volume under /Volumes that is not a
# slice of the boot disk. That leaves out "Macintosh HD" (a link), Recovery,
# network shares and read-only installer images.
find_volumes(){
  local v dev boot rest
  EXT_VOLUMES=(); EXT_COUNT=0
  if [ -n "${MACSTORAGE_VOLUMES+set}" ]; then
    rest="$MACSTORAGE_VOLUMES:"
    while [ -n "$rest" ]; do
      v="${rest%%:*}"; rest="${rest#*:}"
      [ -n "$v" ] && v=$(real_path "$v") && [ -d "$v" ] || continue
      EXT_VOLUMES[EXT_COUNT]="$v"; EXT_COUNT=$((EXT_COUNT+1))
    done
    return 0
  fi
  boot=$(disk_of "$(internal_dev)")
  for v in /Volumes/*; do
    [ -d "$v" ] && [ ! -L "$v" ] && [ -w "$v" ] || continue
    dev=$(dev_of "$v")
    case "$dev" in /dev/disk*) ;; *) continue ;; esac
    [ "$(disk_of "$dev")" = "$boot" ] && continue
    EXT_VOLUMES[EXT_COUNT]="$v"; EXT_COUNT=$((EXT_COUNT+1))
  done
  return 0
}

# Prints the external disk a path's bytes really live on (links followed, so a
# relocated cache counts as external); non-zero when they are on the boot disk.
vol_of(){
  local p i
  [ "$EXT_COUNT" -gt 0 ] || return 1
  p=$(real_path "$1") || return 1
  for ((i=0;i<EXT_COUNT;i++)); do
    case "$p" in "${EXT_VOLUMES[i]}"|"${EXT_VOLUMES[i]}"/*) printf '%s' "${EXT_VOLUMES[i]}"; return 0 ;; esac
  done
  return 1
}

# Each plugged-in disk contributes its VOLUME_PURGEABLE rows to the manifest
# and its Applications folder to APP_DIRS; the --link target contributes the
# caches that were pointed at it. Everything else (--pick, --json, --only,
# --uninstall) then treats external disks like any other location.
add_volumes(){
  local i v row uid
  find_volumes
  uid=$(id -u)
  for ((i=0;i<EXT_COUNT;i++)); do
    v="${EXT_VOLUMES[i]}"
    for row in "${VOLUME_PURGEABLE[@]}"; do
      row="${row//@VOL@/$v}"; PURGEABLE+=("${row//@UID@/$uid}")
    done
    [ -d "$v/Applications" ] && APP_DIRS+=("$v/Applications")
  done
  if mounted && vol_of "$DEVCACHE" >/dev/null; then
    for row in "${DEVCACHE_PURGEABLE[@]}"; do PURGEABLE+=("${row//@DEVCACHE@/$DEVCACHE}"); done
  fi
  return 0
}
