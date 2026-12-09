# shellcheck shell=bash
#===============================================================================
# link — move developer caches to an external drive and symlink them back:
#        --link / --doctor / --unlink, --links (the list), and --only for one
#===============================================================================

# Splits a RELOCATABLE row into R_SRC R_NAME R_LABEL R_BUSY.
reloc_fields(){
  IFS='|' read -r R_SRC R_NAME R_LABEL R_BUSY <<EOF
$1
EOF
}

# Where a folder lives now:
#   local      a real folder on the internal disk — it can be moved
#   linked     a link to its folder on the drive, which is there
#   broken     a link to its folder on the drive, which is gone — relink recreates it
#   offline    a link to the drive, which is not plugged in
#   elsewhere  a link somewhere else, made by hand or to another drive — left alone
#   absent     nothing there yet
reloc_state(){ # <src> <dst>
  local cur
  if [ -L "$1" ]; then
    cur=$(readlink "$1")
    if [ -z "$2" ] || [ "$cur" != "$2" ]; then echo elsewhere
    elif ! mounted; then echo offline
    elif [ -d "$2" ]; then echo linked
    else echo broken; fi
  elif [ -e "$1" ]; then echo local
  else echo absent; fi
}

# True while the program that writes this folder runs.
reloc_busy(){ [ -n "$R_BUSY" ] && in_use "$R_BUSY"; }

# Free bytes on the volume holding a path. MACSTORAGE_FREE_BYTES stands in
# for it in tests, which cannot fill a real disk.
free_bytes(){
  if [ -n "${MACSTORAGE_FREE_BYTES:-}" ]; then echo "$MACSTORAGE_FREE_BYTES"; return; fi
  local total used free
  read -r total used free <<EOF
$(disk_stats "$1")
EOF
  echo "${free:-0}"
}

# True when <bytes> fit on the volume holding <path>. Both sides in bytes.
fits(){ [ "$1" -lt "$(free_bytes "$2")" ]; }

# Moves one folder to the drive, links a fresh one, or repairs a broken link.
# Returns 1 when it could not, leaving the folder as it was.
link_one(){ # <src> <dst> <label>
  local src="$1" dst="$2" label="$3" cur
  if [ -L "$src" ]; then
    cur=$(readlink "$src")
    if [ "$cur" = "$dst" ]; then
      if [ -d "$dst" ]; then ok "$(tilde "$src")"
      else warn "$(tilde "$src") -> target missing, recreating"
           [ "$APPLY" = 1 ] && mkdir -p "$dst" && ok "repaired"; fi
    else warn "$(tilde "$src") points elsewhere ($cur) — left alone"; fi
    return 0
  fi
  if [ ! -e "$src" ]; then
    # Only for a tool that is set up: no ~/go just because Go might be one day.
    [ -d "$(dirname "$src")" ] || return 0
    printf '  %slink%s    %s -> %s %s\n' "$G" "$N" "$(tilde "$src")" "$dst" "${D}(fresh)${N}"
    [ "$APPLY" = 1 ] && { mkdir -p "$dst" && ln -s "$dst" "$src"; }
    return 0
  fi
  printf '  %smove%s    %-9s %s -> %s\n' "$Y" "$N" "$(human "$(size_own "$src")")" "$(tilde "$src")" "$dst"
  [ "$APPLY" = 1 ] || return 0
  if reloc_busy; then err "$label is in use — quit the program using it, then try again"; return 1; fi
  if ! fits "$(size_own "$src")" "$LINK_ROOT"; then
    err "not enough free space on $LINK_ROOT for $label — nothing was moved"; return 1
  fi
  mkdir -p "$dst"
  # Copy, then delete: an interrupted copy leaves the original untouched.
  if rsync -a "$src/" "$dst/" 2>/dev/null; then rm -rf "$src" && ln -s "$dst" "$src" && ok "relocated"
  else err "copy to $LINK_ROOT failed — original left in place"; return 1; fi
}

# Copies one folder back to the internal disk and removes the drive's copy.
# Only a link to <dst>, the folder --link made: a link anywhere else is the
# "elsewhere" of the listing, and its target is not ours to copy and delete.
unlink_one(){ # <src> <dst> <label>
  local src="$1" dst="$2" label="$3" cur
  [ -L "$src" ] || { ok "$(tilde "$src") not a link"; return 0; }
  cur=$(readlink "$src")
  if [ "$cur" != "$dst" ]; then warn "$(tilde "$src") points elsewhere ($cur) — left alone"; return 0; fi
  printf '  %sback%s    %s <- %s\n' "$Y" "$N" "$(tilde "$src")" "$cur"
  [ "$APPLY" = 1 ] || return 0
  if reloc_busy; then err "$label is in use — quit the program using it, then try again"; return 1; fi
  if [ -d "$cur" ]; then
    if ! fits "$(size_own "$cur")" "$H"; then
      err "not enough free space on this Mac for $label — nothing was moved"; return 1
    fi
  fi
  rm -f "$src"
  if [ ! -d "$cur" ]; then mkdir -p "$src"
  elif rsync -a "$cur/" "$src/" 2>/dev/null; then rm -rf "$cur"
  else
    # Put the link back so the tool keeps working from the drive.
    rm -rf "$src"; ln -s "$cur" "$src"
    err "copy back from $LINK_ROOT failed — $label stays on the drive"; return 1
  fi
  ok "restored"
}

zshrc_block(){
  local rc="$H/.zshrc" m="# >>> macstorage devcache >>>" e="# <<< macstorage devcache <<<" tmp
  [ "$APPLY" = 1 ] || { echo "  would write a guarded env block to ~/.zshrc"; return 0; }
  tmp=$(mktemp)
  [ -f "$rc" ] && awk -v m="$m" -v e="$e" '$0==m{s=1} !s{print} $0==e{s=0}' "$rc" > "$tmp"
  # No HOMEBREW_CACHE: Homebrew downloads inside a macOS sandbox that cannot
  # read external drives, so a cache there makes installs fail.
  # %q: the drive name is free text, and every new shell reads this block.
  # Its backslash and $'…' quoting reads the same in zsh as in bash.
  { echo "$m"
    printf 'if [ -d %q ]; then\n' "$DEVCACHE"
    printf '  export npm_config_cache=%q\n' "$DEVCACHE/npm"
    printf '  export YARN_CACHE_FOLDER=%q\n' "$DEVCACHE/yarn"
    printf '  export PIP_CACHE_DIR=%q\n' "$DEVCACHE/pip"
    echo "fi"; echo "$e"; } >> "$tmp"
  # shellcheck disable=SC2088  # a message for people to read, not a path
  mv "$tmp" "$rc" && ok "~/.zshrc block written (replaced, never duplicated)"
}

# Chrome: move only the HTTP cache, via the supported policy. The profile
# (History, Cookies, extensions) stays internal — SQLite/LevelDB on a
# removable volume corrupts if the drive disappears mid-write.
chrome_cache(){
  local dir="$DEVCACHE/chrome-cache" cap=1073741824   # 1 GB
  if [ "$APPLY" != 1 ]; then
    echo "  would set Chrome DiskCacheDir -> $dir (capped 1 GB)"; return 0
  fi
  mkdir -p "$dir"
  defaults write com.google.Chrome DiskCacheDir -string "$dir" 2>/dev/null
  defaults write com.google.Chrome DiskCacheSize -int "$cap"  2>/dev/null
  ok "Chrome disk cache -> $dir, capped at 1 GB"
  echo "  ${D}restart Chrome, then confirm at chrome://policy${N}"
  echo "  ${D}profile stays internal on purpose — moving it risks corruption${N}"
  if [ -d "$H/Library/Caches/Google/Chrome" ]; then
    echo "  ${D}old cache still present; it is safe to delete:${N}"
    echo "  ${C}rm -rf ~/Library/Caches/Google/Chrome${N}"
  fi
}

# The drive must be set and plugged in before any link is touched.
link_ready(){
  [ -n "$DEVCACHE" ] || { err "no drive set. Choose one with: --link /Volumes/YourDrive"; return 1; }
  if ! mounted; then
    err "$LINK_ROOT is not mounted — refusing to touch symlinks."
    echo "  Plug it in and re-run; links repair automatically."
    return 1
  fi
}

do_link(){
  hdr "RELOCATE / REPAIR LINKS"
  link_ready || return 1
  [ "$APPLY" = 1 ] && mkdir -p "$DEVCACHE"
  echo "${D}target: $DEVCACHE${N}"
  local entry
  for entry in "${RELOCATABLE[@]}"; do
    reloc_fields "$entry"; link_one "$R_SRC" "$DEVCACHE/$R_NAME" "$R_LABEL" || true
  done
  sub "shell env  ${D}(npm, yarn, pip)${N}"; zshrc_block
  sub "Chrome"; chrome_cache
  sub "manual, once"
  echo "  Docker Desktop > Settings > Resources > Disk image location -> $LINK_ROOT/docker"
  echo "  Xcode > Settings > Components -> delete unused iOS runtimes"
  sub "deliberately NOT moved"
  echo "  ${D}Chrome profile      SQLite/LevelDB, corrupts on unexpected unmount${N}"
  echo "  ${D}Cursor/VS Code state  same reason${N}"
  echo "  ${D}/Library/Developer  signature-verified, mounted by root at boot${N}"
  echo "  ${D}Homebrew            its installs run in a sandbox that cannot read external drives${N}"
}

do_unlink(){
  hdr "RESTORE TO INTERNAL DISK"
  link_ready || return 1
  local entry
  for entry in "${RELOCATABLE[@]}"; do reloc_fields "$entry"; unlink_one "$R_SRC" "$DEVCACHE/$R_NAME" "$R_LABEL" || true; done
}

# --link/--doctor/--unlink with --only: act on just the named folders. Every
# path must be a RELOCATABLE folder; one that is not stops the run untouched.
link_only(){
  local i entry found failed=0
  for ((i=0;i<ONLY_COUNT;i++)); do
    found=0
    for entry in "${RELOCATABLE[@]}"; do reloc_fields "$entry"; [ "$R_SRC" = "${ONLY[i]}" ] && found=1; done
    if [ "$found" = 0 ]; then
      err "not a folder macstorage moves, refusing: ${ONLY[i]}"; echo "  nothing was moved"; return 2
    fi
  done
  link_ready || return 1
  [ "$APPLY" = 1 ] && mkdir -p "$DEVCACHE"
  for ((i=0;i<ONLY_COUNT;i++)); do
    for entry in "${RELOCATABLE[@]}"; do
      reloc_fields "$entry"; [ "$R_SRC" = "${ONLY[i]}" ] || continue
      if [ "$UNLINK" = 1 ]; then unlink_one "$R_SRC" "$DEVCACHE/$R_NAME" "$R_LABEL" || failed=$((failed+1))
      else link_one "$R_SRC" "$DEVCACHE/$R_NAME" "$R_LABEL" || failed=$((failed+1)); fi
    done
  done
  [ "$failed" = 0 ]
}

# Bytes a folder holds wherever it is now; nothing for a link with no target.
reloc_bytes(){ # <state> <src> <dst>
  case "$1" in
    local)     size_own "$2" ;;
    linked)    size_own "$3" ;;
    elsewhere) if [ -e "$2" ]; then size_of "$2"; else echo 0; fi ;;
    *)         echo 0 ;;
  esac
}

# --links --json: the drive, the drives it could be, and every folder in use.
#   {"target","mounted","free","drives":[{name,path,total,free}],
#    "items":[{"id","label","p","dest","state","s","busy"}]}
links_json(){
  local entry dst state dest busy sep="" total=0 used=0 free=0 is_mounted=false
  if mounted; then
    is_mounted=true
    read -r total used free <<EOF
$(disk_stats "$LINK_ROOT")
EOF
  fi
  printf '{"target":%s,"mounted":%s,"free":%s,"drives":[' "$(json_str "$LINK_ROOT")" "$is_mounted" "${free:-0}"
  volumes_json
  printf '],"items":['
  for entry in "${RELOCATABLE[@]}"; do
    reloc_fields "$entry"
    dst="${DEVCACHE:+$DEVCACHE/$R_NAME}"
    state=$(reloc_state "$R_SRC" "$dst")
    [ "$state" = absent ] && continue
    dest="$dst"; [ -L "$R_SRC" ] && dest=$(readlink "$R_SRC")
    busy=false; reloc_busy && busy=true
    printf '%s{"id":%s,"label":%s,"p":%s,"dest":%s,"state":%s,"s":%s,"busy":%s}' "$sep" \
      "$(json_str "$R_NAME")" "$(json_str "$R_LABEL")" "$(json_str "$R_SRC")" "$(json_str "$dest")" \
      "$(json_str "$state")" "$(reloc_bytes "$state" "$R_SRC" "$dst")" "$busy"; sep=","
  done
  printf ']}\n'
}

# --links: the same list for a person.
links_list(){
  hdr "FOLDERS THAT CAN LIVE ON AN EXTERNAL DRIVE"
  if [ -z "$DEVCACHE" ]; then echo "  drive   ${D}none chosen — pick one with --link /Volumes/YourDrive${N}"
  elif mounted; then ok "drive: $LINK_ROOT"
  else err "drive not plugged in: $LINK_ROOT"; fi
  local entry dst state shown=0
  for entry in "${RELOCATABLE[@]}"; do
    reloc_fields "$entry"
    dst="${DEVCACHE:+$DEVCACHE/$R_NAME}"
    state=$(reloc_state "$R_SRC" "$dst")
    [ "$state" = absent ] && continue
    printf '  %-10s %-9s %-24s %s\n' "$state" "$(human "$(reloc_bytes "$state" "$R_SRC" "$dst")")" "$R_LABEL" "$(tilde "$R_SRC")"
    shown=$((shown+1))
  done
  [ "$shown" = 0 ] && echo "  ${D}none of these tools are set up on this Mac${N}"
  echo
  echo "  ${C}macstorage --link /Volumes/YourDrive --only <path> --apply${N}  move one folder"
  echo "  ${C}macstorage --unlink --only <path> --apply${N}                   bring it back"
  echo "  ${C}macstorage --doctor --only <path> --apply${N}                   relink a broken one"
  return 0
}
