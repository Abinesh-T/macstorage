# shellcheck shell=bash
#===============================================================================
# status — free space and link health, one screen
#===============================================================================

do_status(){
  printf '%sstatus%s\n\n' "$B" "$N"
  df -h /System/Volumes/Data 2>/dev/null | awk 'NR==2{printf "  disk    %s used, %s free (%s full)\n",$3,$4,$5}'
  disk_meter
  local i
  for ((i=0;i<EXT_COUNT;i++)); do
    df -h "${EXT_VOLUMES[i]}" 2>/dev/null | awk -v n="$(basename "${EXT_VOLUMES[i]}")" \
      'NR==2{printf "  disk    %s used, %s free (%s full)  external: %s\n",$3,$4,$5,n}'
    disk_meter "${EXT_VOLUMES[i]}"
  done
  if [ -z "$DEVCACHE" ]; then echo "  link    ${D}not configured (optional)${N}"
  elif mounted; then ok "target mounted: $DEVCACHE"
  else err "target NOT mounted: $LINK_ROOT"; fi
  local entry src broken=0 linked=0
  for entry in "${RELOCATABLE[@]}"; do
    src="${entry%%|*}"
    if [ -L "$src" ]; then linked=$((linked+1)); [ -e "$src" ] || { broken=$((broken+1)); err "dangling: $(tilde "$src")"; }; fi
  done
  [ "$linked" -gt 0 ] && printf '  links   %d relocated, %d broken\n' "$linked" "$broken"
  [ "$broken" -gt 0 ] && echo "  ${Y}fix: macstorage --doctor --apply${N}"
  local last; last=$(ls -1t "$CFG_DIR"/report-*.txt 2>/dev/null | head -1)
  [ -n "$last" ] && printf '  last    %s\n' "$(basename "$last" | sed 's/report-//;s/\.txt//')"
  printf '\n  %smacstorage --help%s\n' "$C" "$N"
}
