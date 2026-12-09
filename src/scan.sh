# shellcheck shell=bash
#===============================================================================
# scan — size every manifest entry once; shared by --pick and --json
#===============================================================================

# parallel arrays: K=kind(head|item) CG=category P=path S=size W=why L=level X=selected
# AGE=days for an age rule, empty for an ordinary row
# Rows are grouped by category in CAT_ORDER; each group opens with a head row.
# Paths that are absent or empty are left out.
K=(); CG=(); P=(); S=(); W=(); L=(); X=(); AGE=(); COUNT=0

scan_manifest(){
  local c e sz links first n=0 done_n=0 total=${#PURGEABLE[@]} progress=0
  [ -t 1 ] && progress=1               # no progress dots into a pipe or a file
  [ "$progress" = 1 ] && printf 'scanning %d locations' "$total"
  for c in "${CAT_ORDER[@]}"; do
    first=1
    for e in "${PURGEABLE[@]}"; do
      entry_fields "$e"
      [ "$E_CAT" = "$c" ] || continue
      done_n=$((done_n+1)); [ "$progress" = 1 ] && [ $((done_n % 4)) = 0 ] && printf '.'
      sz=$(row_size "$E_PATH" "$E_DAYS")
      case "$E_DAYS" in bak:*|files:*) [ "${sz:-0}" -gt 0 ] && E_WHY="$(row_count "$E_PATH" "$E_DAYS") files — $E_WHY" ;; esac
      # Dangling links have no size: the row is kept when there is at least one.
      if [ "${sz:-0}" -eq 0 ]; then
        [ "$E_DAYS" = dangling ] || continue
        links=$(row_count "$E_PATH" dangling); [ "$links" -gt 0 ] || continue
        E_WHY="$links $E_WHY"
      fi
      if [ "$first" = 1 ]; then
        K[n]="head"; CG[n]="$c"; P[n]=""; S[n]=0; W[n]=""; L[n]=0; X[n]=0; AGE[n]=""; n=$((n+1)); first=0
      fi
      K[n]=item; CG[n]="$c"; P[n]="$E_PATH"; S[n]="$sz"; W[n]="$E_WHY"; L[n]="$E_LEVEL"; AGE[n]="$E_DAYS"
      # preselect the safe tiers; level 3 is opt-in
      [ "$E_LEVEL" -le 2 ] && X[n]=1 || X[n]=0
      n=$((n+1))
    done
  done
  COUNT=$n
  [ "$progress" = 1 ] && printf '\r\033[K'
  return 0
}

# Encode a value as a JSON string. "<" is escaped too, so the output stays
# safe if a consumer ever embeds it in a page.
json_str(){
  local s="$1"
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//</\\u003c}
  s=${s//$'\n'/ }; s=${s//$'\t'/ }; s=${s//[[:cntrl:]]/}
  printf '"%s"' "$s"
}

# The external disks, as JSON objects joined by commas: {name,path,total,free}
volumes_json(){
  local i sep="" total=0 used=0 free=0
  for ((i=0;i<EXT_COUNT;i++)); do
    read -r total used free <<EOF
$(disk_stats "${EXT_VOLUMES[i]}")
EOF
    printf '%s{"name":%s,"path":%s,"total":%s,"free":%s}' "$sep" "$(json_str "$(basename "${EXT_VOLUMES[i]}")")" \
           "$(json_str "${EXT_VOLUMES[i]}")" "${total:-0}" "${free:-0}"; sep=","
  done
}

# --drives: the external drives plugged in. The app reads --drives --json to
# decide whether to show its External Drive screen, without waiting for
# --links to size every folder.
drives_json(){ printf '{"drives":['; volumes_json; printf ']}\n'; }

drives_list(){
  local i total used free
  hdr "EXTERNAL DRIVES"
  [ "$EXT_COUNT" -gt 0 ] || { echo "  none plugged in"; return 0; }
  for ((i=0;i<EXT_COUNT;i++)); do
    read -r total used free <<STATS
$(disk_stats "${EXT_VOLUMES[i]}")
STATS
    printf '  %-24s %s free of %s\n' "${EXT_VOLUMES[i]}" "$(human "${free:-0}")" "$(human "${total:-0}")"
  done
}

# The scan as one JSON document: what --json prints, for the Mac app.
# Per item: c=category  p=path for display  a=absolute path  s=bytes  l=level  w=why
#           v=the external disk the bytes are on, "" for the internal disk
scan_json(){
  local i c vol sep="" total=0 used=0 free=0 lvl="$LEVEL"
  [ "$lvl" -gt 3 ] && lvl=3            # the manifest has no level 4 paths
  read -r total used free <<EOF
$(disk_stats)
EOF
  printf '{"version":%s,"generated":%s,"level":%d,' \
         "$(json_str "$VERSION")" "$(json_str "$(date '+%Y-%m-%d %H:%M')")" "$lvl"
  printf '"disk":{"total":%s,"free":%s},"volumes":[' "${total:-0}" "${free:-0}"
  volumes_json
  printf '],"categories":['
  for c in "${CAT_ORDER[@]}"; do
    printf '%s{"id":%s,"label":%s}' "$sep" "$(json_str "$c")" "$(json_str "$(cat_label "$c")")"; sep=","
  done
  printf '],"items":['; sep=""
  for ((i=0;i<COUNT;i++)); do
    [ "${K[i]}" = item ] || continue
    vol=$(vol_of "${P[i]}") || vol=""
    printf '%s{"c":%s,"p":%s,"a":%s,"s":%s,"l":%s,"w":%s,"v":%s}' "$sep" "$(json_str "${CG[i]}")" \
           "$(json_str "$(tilde "${P[i]}")")" "$(json_str "${P[i]}")" "${S[i]}" "${L[i]}" "$(json_str "${W[i]}")" \
           "$(json_str "$vol")"; sep=","
  done
  printf ']}\n'
}
