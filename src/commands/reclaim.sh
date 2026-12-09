# shellcheck shell=bash
#===============================================================================
# reclaim — the tiered cleanup. A dry run unless --apply is given.
#===============================================================================

# Reclaimable bytes per category, parallel to CAT_ORDER.
CAT_BYTES=()
cat_add(){ # <category> <bytes>
  local i
  for i in "${!CAT_ORDER[@]}"; do
    [ "${CAT_ORDER[i]}" = "$1" ] && CAT_BYTES[i]=$(( ${CAT_BYTES[i]:-0} + $2 ))
  done
  return 0
}

# Bars share one scale (the largest category), so lengths compare directly.
reclaim_chart(){
  local i bytes max=0
  for i in "${!CAT_ORDER[@]}"; do
    bytes=${CAT_BYTES[i]:-0}; [ "$bytes" -gt "$max" ] && max=$bytes
  done
  [ "$max" -gt 0 ] || return 0
  sub "by category"
  for i in "${!CAT_ORDER[@]}"; do
    bytes=${CAT_BYTES[i]:-0}; [ "$bytes" -gt 0 ] || continue
    printf '  %-10s %s  %s\n' "$(human "$bytes")" "$(bar "$bytes" "$max")" "$(cat_label "${CAT_ORDER[i]}")"
  done
}

reclaim(){
local names=("" "L1 junk" "L2 safe" "L3 deep" "L4 max")
hdr "RECLAIM — ${names[$LEVEL]}"
if [ "$APPLY" = 1 ]; then echo "${B}${R}APPLY MODE — deleting${N}"
else echo "${D}dry run — nothing will be deleted${N}"; fi

local lvl entry last=0 before
for lvl in 1 2 3; do
  [ "$lvl" -gt "$LEVEL" ] && break
  case $lvl in
    1) sub "L1  pure garbage — zero cost" ;;
    2) sub "L2  rebuildable caches — re-download or rebuild on next use" ;;
    3) sub "L3  bulky re-downloadables, and data left by uninstalled apps and AI tools" ;;
  esac
  last=$RECLAIMED
  for entry in "${PURGEABLE[@]}"; do
    entry_fields "$entry"
    [ "$E_LEVEL" = "$lvl" ] || continue
    before=$RECLAIMED
    purge "$E_PATH" "$E_WHY" "$E_DAYS"
    cat_add "$E_CAT" $((RECLAIMED - before))
  done
  [ "$RECLAIMED" = "$last" ] && echo "  ${D}nothing found${N}"
done

if [ "$LEVEL" -ge 2 ]; then
  sub "package managers — pruned, not deleted ${D}(hardlinked into node_modules)${N}"
  # These run the user's own pnpm, brew and conda, which write their own
  # caches as they go. MACSTORAGE_NO_PRUNE turns them off for tests.
  if [ "$APPLY" = 1 ] && [ -z "${MACSTORAGE_NO_PRUNE:-}" ]; then
    command -v pnpm >/dev/null && { pnpm store prune >/dev/null 2>&1; ok "pnpm store pruned"; }
    command -v brew >/dev/null && { brew cleanup -s --prune=all >/dev/null 2>&1; ok "brew cleaned"; }
    # Only unpacked packages no environment links to; downloads are manifest rows.
    [ -n "$CONDA_BASE" ] && { "$CONDA_BASE/bin/conda" clean --packages --index-cache --yes >/dev/null 2>&1; ok "conda cleaned"; }
  else echo "  pnpm store prune;  brew cleanup -s --prune=all${CONDA_BASE:+;  conda clean --packages --index-cache}"; fi

  sub "Cursor state DB — vacuumed, keeps your history"
  local db="$H/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
  if [ -f "$db" ]; then
    echo "  current size: $(du -h "$db" | cut -f1)"
    if [ "$APPLY" = 1 ]; then
      if pgrep -qx Cursor; then warn "Cursor is running — quit it and re-run to reclaim this"
      elif command -v sqlite3 >/dev/null; then
        sqlite3 "$db" "VACUUM;" 2>/dev/null && ok "vacuumed -> $(du -h "$db" | cut -f1)"; fi
    fi
  else echo "  ${D}not present${N}"; fi
fi

if [ "$LEVEL" -ge 3 ] && command -v xcrun >/dev/null; then
  sub "iOS simulators"
  if [ "$APPLY" = 1 ]; then xcrun simctl delete unavailable >/dev/null 2>&1 && ok "deleted unavailable simulators"
  else echo "  simctl delete unavailable  ${D}(safe — removes sims for uninstalled runtimes)${N}"; fi
fi

if [ "$LEVEL" -ge 4 ]; then
  sub "L4  DESTRUCTIVE"
  if [ "$CONFIRM" != 1 ]; then
    err "--max requires --yes. Skipping."
    echo "  ${D}would wipe iOS simulator app data (test logins, seeded DBs)${N}"
  else
    if [ "$ERASE_SIMS" = 1 ] && command -v xcrun >/dev/null; then
      if [ "$APPLY" = 1 ]; then
        xcrun simctl shutdown all >/dev/null 2>&1
        xcrun simctl erase all >/dev/null 2>&1 && ok "erased all simulator content"
      else echo "  will wipe app data inside every iOS simulator"; fi
    fi
  fi
  # Docker: only worth touching if its disk image is on the internal disk.
  local dd; dd=$(docker_disk)
  if [ -n "$dd" ]; then
    if on_internal "$dd"; then
      echo "  Docker image is on the internal disk: $(tilde "$dd") ($(human "$(size_of "$dd")"))"
      if [ "$CONFIRM" = 1 ] && [ "$APPLY" = 1 ] && docker info >/dev/null 2>&1; then
        docker image prune -a -f >/dev/null 2>&1 && ok "pruned unused images (volumes untouched)"
        echo "  ${D}note: the .raw file won't shrink until you use${N}"
        echo "  ${D}Docker Desktop > Troubleshoot > Clean / Purge data${N}"
      else
        echo "  ${C}docker image prune -a${N}  ${D}# unused images. Never --volumes: that deletes databases.${N}"
      fi
    else
      ok "Docker image is on $(dev_of "$dd") — not the internal disk, skipping"
      echo "  ${D}pruning it would free space on that drive, not the one that's full${N}"
    fi
  fi
fi

reclaim_chart
printf '\n  %sReclaimable at this level: %s%s\n' "$B" "$(human "$RECLAIMED")" "$N"
[ "$LEVEL" -lt 3 ] && echo "  ${D}--deep would also cover iOS DeviceSupport and Chrome's AI model${N}"
[ "$FIND" = 0 ] && echo "  ${D}--find lists one-off junk this doesn't touch automatically${N}"
}

# --only: clean exactly the given paths. Each one must be a manifest entry —
# checked for all of them before anything is touched — so this adds no way to
# delete something the manifest does not already list.
manifest_entry(){ # <path> -> sets E_* ; non-zero if the path is not listed
  local e
  for e in "${PURGEABLE[@]}"; do
    entry_fields "$e"; [ "$E_PATH" = "$1" ] && return 0
  done
  return 1
}

reclaim_only(){
  local want
  hdr "RECLAIM — selected items"
  for want in "${ONLY[@]}"; do
    manifest_entry "$want" || { err "not in the manifest, refusing: $want"; echo "  nothing was deleted"; return 2; }
  done
  if [ "$APPLY" = 1 ]; then echo "${B}${R}APPLY MODE — deleting${N}"
  else echo "${D}dry run — nothing will be deleted${N}"; fi
  for want in "${ONLY[@]}"; do
    manifest_entry "$want" && purge "$E_PATH" "$E_WHY" "$E_DAYS"
  done
  printf '\n  %sReclaimable in this selection: %s%s\n' "$B" "$(human "$RECLAIMED")" "$N"
}
