# shellcheck shell=bash
#===============================================================================
# system — what macOS counts as "System Data": stale caches and temp files,
# and state left behind by apps that are no longer installed.
#
# These rows are rules, not single paths: "inside this folder, only what has
# sat untouched for N days". Whatever is newer, in use, or already covered by
# its own manifest row is left where it is.
#===============================================================================

# "<days>|<folder>" for the per-user temp folders. MACSTORAGE_TMP_DIRS is the
# test seam: when set (even to nothing) it replaces the real folders,
# colon-separated, each with the temp-file age.
system_dirs(){
  local rest dir
  if [ -n "${MACSTORAGE_TMP_DIRS+set}" ]; then
    rest="$MACSTORAGE_TMP_DIRS:"
    while [ -n "$rest" ]; do
      dir="${rest%%:*}"; rest="${rest#*:}"
      [ -n "$dir" ] && printf '%s|%s\n' "$TMP_STALE_DAYS" "$dir"
    done
    return 0
  fi
  command -v getconf >/dev/null || return 0
  dir=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null);  [ -n "$dir" ] && printf '%s|%s\n' "$TMP_STALE_DAYS"   "${dir%/}"
  dir=$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null); [ -n "$dir" ] && printf '%s|%s\n' "$CACHE_STALE_DAYS" "${dir%/}"
  printf '%s|%s\n' "$TMP_STALE_DAYS" /private/tmp
}

add_system(){
  local line days dir
  # Command folders the user owns. Root-owned ones (/usr/local/bin) are a
  # --system task instead; anything else is only reported by --find.
  while IFS= read -r dir; do
    [ -n "$dir" ] && [ -w "$dir" ] || continue
    PURGEABLE+=("1|system|$dir|commands that point at nothing (the app or tool is gone)|dangling")
  done <<BINS
$(bin_dirs)
BINS
  PURGEABLE+=("2|system|$H/Library/Caches|caches of other apps — only those untouched for ${CACHE_STALE_DAYS}+ days|$CACHE_STALE_DAYS")
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    days="${line%%|*}"; dir="${line#*|}"
    [ -d "$dir" ] || continue
    PURGEABLE+=("2|system|$dir|temporary files — only those untouched for ${days}+ days|$days")
  done <<DIRS
$(system_dirs)
DIRS
  return 0
}

# Bundle identifiers and names of every app in APP_DIRS, one per line, the
# names in lower case. Filled once.
INSTALLED_IDS=""; INSTALLED_NAMES=""
index_installed(){
  local d app id
  INSTALLED_IDS=$'\n'; INSTALLED_NAMES=$'\n'
  for d in "${APP_DIRS[@]}"; do
    for app in "$d"/*.app "$d"/*/*.app; do
      [ -d "$app" ] || continue
      id=$(plist_value "$app/Contents/Info.plist" CFBundleIdentifier)
      [ -n "$id" ] && INSTALLED_IDS="$INSTALLED_IDS$id"$'\n'
      INSTALLED_NAMES="$INSTALLED_NAMES$(basename "$app" .app | tr '[:upper:]' '[:lower:]')"$'\n'
    done
  done
}

# true if no installed app could own this identifier. Deliberately cautious:
# any installed app from the same vendor (the first two parts, "com.google")
# counts as an owner, and so does anything Spotlight knows by that identifier.
app_gone(){ # <bundle id>
  local id="$1" vendor
  vendor=$(printf '%s' "$id" | cut -d. -f1-2)
  case "$INSTALLED_IDS" in *$'\n'"$vendor".*|*$'\n'"$vendor"$'\n'*) return 1 ;; esac
  if [ -z "${MACSTORAGE_APP_DIRS:-}" ] && command -v mdfind >/dev/null; then
    [ -z "$(mdfind "kMDItemCFBundleIdentifier == '$id'" 2>/dev/null | head -1)" ] || return 1
  fi
  return 0
}

# Prints "<folder>|<identifier>|<path>" for each entry in the ORPHAN_DIRS
# folders that is named after a bundle identifier, belongs to no installed
# app, and has not been written for ORPHAN_STALE_DAYS.
orphans(){ # <table: "<level>|<folder>|<suffix>" rows>
  local row rest folder suffix p name id
  for row in "$@"; do
    rest="${row#*|}"; folder="${rest%%|*}"; suffix="${rest#*|}"
    for p in "$H/$folder"/*"$suffix"; do
      [ -e "$p" ] && [ ! -L "$p" ] || continue
      name=$(basename "$p"); id="${name%"$suffix"}"
      # Reverse-DNS with at least three parts, and never Apple's or a group's.
      case "$id" in
        com.apple.*|group.*|*[!A-Za-z0-9.-]*|.*|*.) continue ;;
        *.*.*) ;;
        *) continue ;;
      esac
      [ -n "$(find "$p" -mtime -"$ORPHAN_STALE_DAYS" 2>/dev/null | head -1)" ] && continue
      app_gone "$id" || continue
      printf '%s|%s|%s\n' "${row%%|*}" "$id" "$p"
    done
  done
}

# State that regenerates, left by apps that are gone, joins the manifest at
# level 3. Their settings and documents (ORPHAN_REPORT) are only ever listed
# by --find: this tool cannot tell which of those someone still wants.
add_orphans(){
  local line lvl rest
  index_installed
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    lvl="${line%%|*}"; rest="${line#*|}"
    PURGEABLE+=("$lvl|leftovers|${rest#*|}|${rest%%|*} is not installed — leftover state, untouched ${ORPHAN_STALE_DAYS}+ days")
  done <<ROWS
$(orphans "${ORPHAN_DIRS[@]}")
ROWS
  return 0
}

# Backup copies under <dir>, at any depth, not written for <days> days. The
# editors' state.vscdb.backup is left to its own level 1 rule.
bak_files(){ # <dir> <days>
  find "$1" -type f \( -name '*.bak' -o -name '*.old' -o -name '*.backup' -o -name '*.orig' \) \
       ! -name 'state.vscdb.backup' -user "$(id -u)" -mtime +"$2" -print0 2>/dev/null | nul_lines
}

# true if nothing installed seems to use an app folder of this name. Folder
# names are free text ("Code", "Google", "zoom.us"), so this only ever
# shortens the waiting time for a backup copy; it never deletes on its own.
owner_gone(){ # <folder name>
  local name lower n
  name="$1"; lower=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')
  case "$name" in com.apple.*) return 1 ;; *.*.*) app_gone "$name"; return ;; esac
  [ "${#lower}" -ge 3 ] || return 1
  command -v "$lower" >/dev/null 2>&1 && return 1
  # "code" is part of "visual studio code"; "zoom.us" contains "zoom".
  case "$INSTALLED_NAMES$(printf '%s' "$INSTALLED_IDS" | tr '[:upper:]' '[:lower:]')" in *"$lower"*) return 1 ;; esac
  while IFS= read -r n; do
    [ "${#n}" -ge 4 ] || continue
    case "$lower" in *"$n"*) return 1 ;; esac
  done <<NAMES
$INSTALLED_NAMES
NAMES
  if [ -z "${MACSTORAGE_APP_DIRS:-}" ] && command -v mdfind >/dev/null; then
    [ -z "$(mdfind "kMDItemContentType == 'com.apple.application-bundle' && kMDItemDisplayName == '*$name*'cd" 2>/dev/null | head -1)" ] || return 1
  fi
  return 0
}

# One level 3 row per app folder that holds old backup copies. Requires
# index_installed (add_orphans) to have run.
add_backups(){
  local root dir file owner days why e taken seen
  for root in "${BAK_ROOTS[@]}"; do
    dir="$H/$root"; [ -d "$dir" ] || continue
    seen=$'\n'
    while IFS= read -r file; do
      [ -n "$file" ] || continue
      owner="${file#"$dir"/}"; owner="${owner%%/*}"
      case "$seen" in *$'\n'"$owner"$'\n'*) continue ;; esac
      seen="$seen$owner"$'\n'
      case "$owner" in com.apple.*) continue ;; esac
      taken=0                            # the whole folder may already be a row
      for e in "${PURGEABLE[@]}"; do entry_fields "$e"; [ "$E_PATH" = "$dir/$owner" ] && taken=1; done
      [ "$taken" = 1 ] && continue
      if owner_gone "$owner"; then
        days=$BAK_ORPHAN_DAYS; why="backup copies untouched ${days}+ days — no installed app uses this folder"
      else
        days=$BAK_STALE_DAYS;  why="backup copies untouched ${days}+ days"
      fi
      PURGEABLE+=("3|backups|$dir/$owner|$why|bak:$days")
    done <<FILES
$(bak_files "$dir" "$BAK_ORPHAN_DAYS")
FILES
  done
  return 0
}

# Roots of the wide backup search, one per line. MACSTORAGE_BAK_ROOTS is the
# test seam: when set (even to nothing) it replaces them, colon-separated.
bak_wide_roots(){
  local rest i
  if [ -n "${MACSTORAGE_BAK_ROOTS+set}" ]; then
    rest="$MACSTORAGE_BAK_ROOTS:"
    while [ -n "$rest" ]; do [ -n "${rest%%:*}" ] && printf '%s\n' "${rest%%:*}"; rest="${rest#*:}"; done
    return 0
  fi
  printf '%s\n' "$H" /usr/local /opt /Library /Users/Shared
  for ((i=0;i<EXT_COUNT;i++)); do printf '%s\n' "${EXT_VOLUMES[i]}"; done
}

# "<kilobytes>\t<path>" for every large, old backup copy under the wide roots,
# largest first. Skips what regenerates or is not a person's to judge
# (node_modules, .git, caches, Trash, a disk's own bookkeeping) and the
# BAK_ROOTS folders, which have their own rule.
bak_wide_scan(){
  local root skip=()
  local r; for r in "${BAK_ROOTS[@]}"; do skip+=(-o -path "$H/$r"); done
  while IFS= read -r root; do
    [ -n "$root" ] && [ -d "$root" ] || continue
    find -x "$root" \( -name node_modules -o -name .git -o -name .Trash -o -name .Trashes -o -name Caches \
                       -o -name '.Spotlight-V100' -o -name '.fseventsd' -o -name '.DocumentRevisions-V100*' \
                       -o -name '.TemporaryItems' "${skip[@]}" \) -prune \
         -o -type f \( -name '*.bak' -o -name '*.old' -o -name '*.backup' -o -name '*.orig' \) \
            ! -name 'state.vscdb.backup' -user "$(id -u)" -size +"$((BAK_WIDE_MIN_KB * 2))" -mtime +"$BAK_STALE_DAYS" \
            -exec stat -f '%b %N' {} + 2>/dev/null
  done <<ROOTS | awk '{kb=int($1/2); sub(/^[0-9]+ /,""); printf "%d\t%s\n", kb, $0}' | sort -rn | head -"$BAK_WIDE_MAX"
$(bak_wide_roots)
ROOTS
}

# The wide search walks whole disks (minutes on a large external disk, the
# first time), so its result is kept for a day (MACSTORAGE_BAK_CACHE_MIN,
# default 1440; 0 turns it off) in the config folder. Every copy it lists is
# already 90 days old, so a day-old list misses little; one deleted since is
# dropped because each row is checked on disk. The cache is
# the only thing a scan ever writes. A run with
# --only reuses it whatever its age: the paths were picked from that list, and
# each is still checked on disk before anything is removed.
BAK_CACHE="$CFG_DIR/backup-scan.tsv"
bak_wide_list(){
  local ttl="${MACSTORAGE_BAK_CACHE_MIN:-1440}"
  if [ -f "$BAK_CACHE" ]; then
    if [ "$ONLY_COUNT" -gt 0 ] || { [ "$ttl" -gt 0 ] && [ -n "$(find "$BAK_CACHE" -mmin -"$ttl" 2>/dev/null)" ]; }; then
      cat "$BAK_CACHE"; return 0
    fi
  fi
  [ "$ttl" -gt 0 ] || { bak_wide_scan; return 0; }     # 0 turns the cache off
  mkdir -p "$CFG_DIR" 2>/dev/null
  bak_wide_scan | tee "$BAK_CACHE" 2>/dev/null
}

# One level 4 row per backup copy found outside ~/Library's app folders.
add_wide_backups(){
  local line file
  while IFS= read -r line; do
    file="${line#*$'\t'}"
    [ -n "$file" ] && [ -f "$file" ] || continue
    case "$file" in *"|"*) continue ;; esac          # "|" separates manifest fields
    PURGEABLE+=("4|backups|$file|backup copy untouched ${BAK_STALE_DAYS}+ days — yours to judge, never removed automatically")
  done <<LIST
$(bak_wide_list)
LIST
  return 0
}
