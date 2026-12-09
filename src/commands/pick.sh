# shellcheck shell=bash
#===============================================================================
# pick — interactive checklist. bash 3.2 compatible (no associative arrays).
#===============================================================================

# a category header is "checked" when every item under it is selected
cat_state(){ # <cat> -> all|some|none
  local c="$1" i on=0 off=0
  for ((i=0;i<COUNT;i++)); do
    [ "${K[i]}" = item ] && [ "${CG[i]}" = "$c" ] && { [ "${X[i]}" = 1 ] && on=$((on+1)) || off=$((off+1)); }
  done
  [ "$off" = 0 ] && echo all && return
  [ "$on"  = 0 ] && echo none && return
  echo some
}
cat_size(){ local c="$1" i t=0; for ((i=0;i<COUNT;i++)); do
    [ "${K[i]}" = item ] && [ "${CG[i]}" = "$c" ] && t=$((t+${S[i]})); done; echo "$t"; }
cat_toggle(){ local c="$1" v i; [ "$(cat_state "$c")" = all ] && v=0 || v=1
  for ((i=0;i<COUNT;i++)); do [ "${K[i]}" = item ] && [ "${CG[i]}" = "$c" ] && X[i]=$v; done; }
sel_total(){ local i t=0; for ((i=0;i<COUNT;i++)); do
    [ "${K[i]}" = item ] && [ "${X[i]}" = 1 ] && t=$((t+${S[i]})); done; echo "$t"; }
sel_count(){ local i t=0; for ((i=0;i<COUNT;i++)); do
    [ "${K[i]}" = item ] && [ "${X[i]}" = 1 ] && t=$((t+1)); done; echo "$t"; }

read_key(){
  local k rest
  IFS= read -rsn1 k 2>/dev/null || { echo quit; return; }
  case "$k" in
    $'\e') read -rsn2 -t 0.05 rest 2>/dev/null
           case "$rest" in
             '[A') echo up ;; '[B') echo down ;;
             '[C') echo right ;; '[D') echo left ;;
             *) echo esc ;;
           esac ;;
    "")  echo enter ;;
    " ") echo space ;;
    *)   echo "$k" ;;
  esac
}

pick_render(){
  local i line rows top marker box lbl st
  rows=$(( $(tput lines 2>/dev/null || echo 30) - 9 ))
  [ "$rows" -lt 6 ] && rows=6
  top=$CUR; [ $((CUR - rows + 3)) -gt 0 ] && top=$((CUR - rows + 3)) || top=0
  [ $((top + rows)) -gt "$COUNT" ] && top=$((COUNT - rows)); [ "$top" -lt 0 ] && top=0

  printf '\033[H\033[J'
  printf '%smacstorage — choose what to delete%s\n' "$B" "$N"
  printf '%s%s%s\n' "$D" "────────────────────────────────────────────────────────────────" "$N"

  for ((i=top;i<top+rows && i<COUNT;i++)); do
    [ "$i" = "$CUR" ] && marker="${C}❯${N}" || marker=" "
    if [ "${K[i]}" = head ]; then
      st=$(cat_state "${CG[i]}")
      case "$st" in all) box="[${G}x${N}]";; some) box="[${Y}-${N}]";; *) box="[ ]";; esac
      printf '%s %s %s%-28s%s %s\n' "$marker" "$box" "$B" "$(cat_label "${CG[i]}")" "$N" \
             "${D}$(human "$(cat_size "${CG[i]}")")${N}"
    else
      [ "${X[i]}" = 1 ] && box="[${G}x${N}]" || box="[ ]"
      lbl="$(tilde "${P[i]}")"
      [ "${#lbl}" -gt 44 ] && lbl="...${lbl: -41}"
      printf '%s   %s %-44s %9s %s\n' "$marker" "$box" "$lbl" "$(human "${S[i]}")" \
             "${D}${W[i]}${N}"
    fi
  done

  printf '%s%s%s\n' "$D" "────────────────────────────────────────────────────────────────" "$N"
  printf ' selected: %s%s%s in %s items   %s%d-%d of %d%s\n' \
         "$B$G" "$(human "$(sel_total)")" "$N" "$(sel_count)" \
         "$D" $((top+1)) $((top+rows>COUNT?COUNT:top+rows)) "$COUNT" "$N"
  printf ' %s↑↓%s move  %sspace%s toggle  %sa%s all  %sn%s none  %si%s invert  %senter%s delete  %sq%s quit\n' \
         "$B" "$N" "$B" "$N" "$B" "$N" "$B" "$N" "$B" "$N" "$B" "$N" "$B" "$N"
}

pick_ui(){
  hdr "INTERACTIVE CLEANUP"
  scan_manifest
  if [ "${COUNT:-0}" = 0 ]; then ok "nothing to clean — everything is already gone"; return 0; fi
  if [ ! -t 0 ]; then err "--pick needs an interactive terminal"; return 1; fi

  CUR=0
  local key i v
  printf '\033[?25l'                                  # hide cursor
  trap 'printf "\033[?25h\n"; stty sane 2>/dev/null' EXIT INT TERM
  while :; do
    pick_render
    key=$(read_key)
    case "$key" in
      up|k)    CUR=$((CUR-1)); [ "$CUR" -lt 0 ] && CUR=$((COUNT-1)) ;;
      down|j)  CUR=$((CUR+1)); [ "$CUR" -ge "$COUNT" ] && CUR=0 ;;
      g)       CUR=0 ;;
      G)       CUR=$((COUNT-1)) ;;
      space|x)
        if [ "${K[CUR]}" = head ]; then cat_toggle "${CG[CUR]}"
        else [ "${X[CUR]}" = 1 ] && X[CUR]=0 || X[CUR]=1; fi ;;
      right)   [ "${K[CUR]}" = head ] && cat_toggle "${CG[CUR]}" || X[CUR]=1 ;;
      left)    [ "${K[CUR]}" = head ] || X[CUR]=0 ;;
      a)       for ((i=0;i<COUNT;i++)); do [ "${K[i]}" = item ] && X[i]=1; done ;;
      n)       for ((i=0;i<COUNT;i++)); do [ "${K[i]}" = item ] && X[i]=0; done ;;
      i)       for ((i=0;i<COUNT;i++)); do [ "${K[i]}" = item ] && \
                 { [ "${X[i]}" = 1 ] && X[i]=0 || X[i]=1; }; done ;;
      enter)   break ;;
      q|esc|quit) printf '\033[?25h'; echo; echo "cancelled — nothing deleted"; return 0 ;;
    esac
  done
  printf '\033[?25h'

  if [ "$(sel_count)" = 0 ]; then echo; echo "nothing selected — nothing deleted"; return 0; fi

  printf '\033[H\033[J'
  hdr "ABOUT TO DELETE"
  for ((i=0;i<COUNT;i++)); do
    [ "${K[i]}" = item ] && [ "${X[i]}" = 1 ] && \
      printf '  %-10s %s\n' "$(human "${S[i]}")" "$(tilde "${P[i]}")"
  done
  printf '\n  %stotal: %s in %s items%s\n\n' "$B" "$(human "$(sel_total)")" "$(sel_count)" "$N"
  printf '  Type %syes%s to delete, anything else to cancel: ' "$B" "$N"
  local ans; read -r ans
  if [ "$ans" != "yes" ]; then echo "  cancelled — nothing deleted"; return 0; fi

  echo
  # Only now does --pick change anything, so only this part is logged.
  run_logged pick_delete
  rm -f "$LOGGED_OUTPUT"
  df -h /System/Volumes/Data 2>/dev/null | awk 'NR==2{printf "  now: %s used, %s free (%s full)\n",$3,$4,$5}'
}

# The ticked items, deleted. Runs in a pipeline (run_logged), so the total is
# printed here rather than read by the caller.
pick_delete(){
  local i
  for ((i=0;i<COUNT;i++)); do
    if [ "${K[i]}" = item ] && [ "${X[i]}" = 1 ]; then
      APPLY=1; purge "${P[i]}" "${W[i]}" "${AGE[i]}"
    fi
  done
  printf '\n  %sfreed: %s%s\n' "$B$G" "$(human "$RECLAIMED")" "$N"
}
