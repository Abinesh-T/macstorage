# shellcheck shell=bash
#===============================================================================
# fs — sizes, volumes, and the one function allowed to delete
#===============================================================================

# <du flags> <path> -> bytes. du exits non-zero when any file inside is
# unreadable but still prints the total, so its status is ignored and only a
# numeric answer is trusted; the result is always exactly one number.
disk_usage(){
  local kb=""
  [ -e "$2" ] && kb=$(du "$1" "$2" 2>/dev/null | awk 'NR==1{print $1}')
  case "$kb" in ''|*[!0-9]*) kb=0 ;; esac
  echo $(( kb * 1024 ))
}
# Follows links: a relocated cache is a link, and its target is what gets freed.
size_of(){ disk_usage -skL "$1"; }
# Does not follow links: what moving this path away actually frees. A sandboxed
# app's container links to ~/Desktop, ~/Downloads and the like, which stay put.
size_own(){ disk_usage -sk "$1"; }
mounted(){ [ -n "$DEVCACHE" ] && [ -d "$(dirname "$DEVCACHE")" ]; }

# True when <path> is a link into the drive folder --link made. Only those are
# emptied: a cache path can also be a link someone made by hand, to Documents
# or a project, and what it points at is not a cache. Resolved, not read raw,
# so a relative or "devcache/../Documents" link cannot pass as one.
links_to_devcache(){ # <path>
  local t root
  [ -L "$1" ] && [ -n "$DEVCACHE" ] || return 1
  t=$(real_path "$1") || return 1
  root=$(real_path "$DEVCACHE") || return 1
  case "$t" in "$root"/?*) return 0 ;; esac
  return 1
}

# device backing a path, e.g. /dev/disk3s1
dev_of(){ df -P "$1" 2>/dev/null | awk 'NR==2{print $1}'; }
# true if the path lives on the internal boot disk
internal_dev(){
  local d; d=$(dev_of /System/Volumes/Data)
  [ -n "$d" ] || d=$(dev_of "$H")     # fallback for non-macOS / unusual layouts
  printf '%s' "$d"
}
on_internal(){ [ -e "$1" ] && [ "$(dev_of "$1")" = "$(internal_dev)" ]; }

# "<total> <used> <free>" in bytes for a volume; with no argument, the one that
# holds the user's data
disk_stats(){
  local vol="${1:-/System/Volumes/Data}"
  [ -d "$vol" ] || vol="$H"            # fallback for non-macOS / unusual layouts
  df -Pk "$vol" 2>/dev/null | awk 'NR==2{printf "%.0f %.0f %.0f", $2*1024, $3*1024, $4*1024}'
}

# One line: how full a volume is, as a bar. Uses used / (used + free), the
# same ratio df prints as "capacity", so the bar agrees with the line above it.
disk_meter(){
  local total=0 used=0 free=0
  read -r total used free <<EOF
$(disk_stats "${1:-}")
EOF
  [ $(( ${used:-0} + ${free:-0} )) -gt 0 ] || return 0
  printf '  %s\n' "$(bar "$used" $((used + free)) 40)"
}

# Every manifest path, one per line, so aged_entries can skip what another row
# already owns. Built once, after the last add_* call.
MANIFEST_PATHS=""
index_manifest(){
  local e
  MANIFEST_PATHS=$'\n'
  for e in "${PURGEABLE[@]}"; do entry_fields "$e"; MANIFEST_PATHS="$MANIFEST_PATHS$E_PATH"$'\n'; done
}

# Folders that hold commands, one per line: the usual install locations plus
# everything on PATH, without the folders macOS seals. MACSTORAGE_BIN_DIRS is
# the test seam and replaces the list.
bin_dirs(){
  local rest dir seen=$'\n'
  rest="${MACSTORAGE_BIN_DIRS-/usr/local/bin:/opt/homebrew/bin:$H/bin:$H/.local/bin:$PATH}:"
  while [ -n "$rest" ]; do
    dir="${rest%%:*}"; rest="${rest#*:}"; dir="${dir%/}"
    [ -n "$dir" ] && [ -d "$dir" ] || continue
    case "$dir" in /usr/bin|/bin|/usr/sbin|/sbin|/System/*|/var/run/*|/Library/Apple/*) continue ;; esac
    case "$seen" in *$'\n'"$dir"$'\n'*) continue ;; esac
    seen="$seen$dir"$'\n'; printf '%s\n' "$dir"
  done
}

# NUL-separated paths (find -print0) -> one per line. A name holding a line
# break is dropped: every caller reads lines, and "x<newline>Documents" would
# reach it as the relative path "Documents", deleted from wherever this runs.
nul_lines(){
  local f
  while IFS= read -r -d '' f; do
    case "$f" in *$'\n'*) continue ;; esac
    printf '%s\n' "$f"
  done
}

# Links directly inside <dir> whose target does not exist. A target on an
# external disk that is not plugged in is absent, not broken, and is kept.
dangling_in(){ # <dir>
  local l t name
  [ -d "$1" ] || return 0
  # With -L, find follows links; one it still reports as a link has no target.
  find -L "$1" -maxdepth 1 -type l -print0 2>/dev/null | nul_lines | while IFS= read -r l; do
    t=$(readlink "$l")
    case "$t" in /Volumes/*) name="${t#/Volumes/}"; [ -d "/Volumes/${name%%/*}" ] || continue ;; esac
    printf '%s\n' "$l"
  done
}

# Sum of sizes given in 512-byte blocks, one per line, as bytes.
blocks_to_bytes(){ awk '{n+=$1} END{printf "%.0f", n*512}'; }

# What a rule row may take from <dir>. Five kinds of rule:
#   <days>       entries directly inside: the user's own, not a link, not
#                Apple's, not covered by another manifest row, not macstorage's
#                own log, and with nothing inside written in the last <days>
#                days (0: any age)
#   name:<file>  files with exactly that name, one folder down
#   dangling     links whose target is gone (see dangling_in)
#   bak:<days>   backup copies at any depth, untouched that long (see bak_files)
#   files:<glob> the user's files matching the glob, directly inside
aged_entries(){ # <dir> <rule>
  local dir="$1" days="$2" e
  [ -d "$dir" ] || return 0
  case "$days" in
    dangling) dangling_in "$dir"; return 0 ;;
    bak:*)    bak_files "$dir" "${days#bak:}"; return 0 ;;
    # The trailing slash reads through a folder relocated with --link.
    files:*) find "$dir/" -mindepth 1 -maxdepth 1 -type f -name "${days#files:}" -user "$(id -u)" -print0 2>/dev/null | nul_lines | sed 's#//*#/#g'; return 0 ;;
    name:*) find "$dir" -mindepth 2 -maxdepth 2 -type f -name "${days#name:}" -user "$(id -u)" -print0 2>/dev/null | nul_lines; return 0 ;;
  esac
  find "$dir" -mindepth 1 -maxdepth 1 -user "$(id -u)" -print0 2>/dev/null | nul_lines | while IFS= read -r e; do
    [ -L "$e" ] && continue
    case "$(basename "$e")" in com.apple.*) continue ;; esac
    [ "$e" = "$LOG_DIR" ] && continue
    case "$MANIFEST_PATHS" in *$'\n'"$e"$'\n'*|*$'\n'"$e"/*) continue ;; esac
    [ -n "$(find "$e" -mtime -"$days" 2>/dev/null | head -1)" ] && continue
    printf '%s\n' "$e"
  done
}

# Bytes a row would free: the whole path, or for an age rule its stale entries.
row_size(){ # <path> [days]
  local e kb total=0
  if [ -z "${2:-}" ]; then
    # A link elsewhere is never emptied (see purge), so it frees nothing.
    if [ -L "$1" ] && ! links_to_devcache "$1"; then echo 0; else size_of "$1"; fi
    return
  fi
  case "$2" in
    bak:*|files:*)                       # hundreds of small files: one stat, not a du each
      aged_entries "$1" "$2" | tr '\n' '\0' | xargs -0 stat -f %b 2>/dev/null | blocks_to_bytes; return ;;
  esac
  while IFS= read -r e; do
    [ -n "$e" ] || continue
    kb=$(size_own "$e"); total=$((total + ${kb:-0}))
  done <<AGED
$(aged_entries "$1" "$2")
AGED
  echo "$total"
}

# How many entries a rule row would take. Links have no size, so a dangling
# rule is judged by this count instead of by bytes.
row_count(){ # <path> <rule>
  local e n=0
  while IFS= read -r e; do [ -n "$e" ] && n=$((n+1)); done <<COUNTED
$(aged_entries "$1" "$2")
COUNTED
  echo "$n"
}

purge(){ # <path> [why] [days]
  local p="$1" why="${2:-}" days="${3:-}" bytes e n=0
  if [ -z "$days" ] && [ -L "$p" ] && [ -e "$p" ] && ! links_to_devcache "$p"; then
    warn "$(tilde "$p") is a link to $(real_path "$p") — not a macstorage drive folder, left alone"
    return 0
  fi
  bytes=$(row_size "$p" "$days")
  [ "$days" = dangling ] && n=$(row_count "$p" "$days")
  [ "${bytes:-0}" -eq 0 ] && [ "$n" -eq 0 ] && return 0
  RECLAIMED=$((RECLAIMED + bytes))
  if [ "$n" -gt 0 ]; then printf '  %-10s %s%s\n' "$n links" "$(tilde "$p")" "${why:+  ${D}# $why${N}}"
  else printf '  %-10s %s%s\n' "$(human "$bytes")" "$(tilde "$p")" "${why:+  ${D}# $why${N}}"; fi
  [ "$APPLY" = 1 ] || return 0
  if [ -n "$days" ]; then                    # age rule: stale entries only
    # Only ever inside the row's own folder, whatever a rule prints: the last
    # guard between a malformed entry and a relative or outside path.
    while IFS= read -r e; do
      case "$e" in "$p"/?*) rm -rf -- "$e" 2>/dev/null ;; esac
    done <<AGED
$(aged_entries "$p" "$days")
AGED
  elif [ -L "$p" ]; then                       # relocated: empty contents, keep link
    local t; t=$(real_path "$p") || return 0   # resolved from the link's own folder
    [ -d "$t" ] && find "$t" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
  else
    rm -rf "$p" 2>/dev/null
  fi
}
