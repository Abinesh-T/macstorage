# shellcheck shell=bash
#===============================================================================
# uninstall — remove one app and the files it left in ~/Library.
#
# Unlike the cleanup tiers this removes things that do not regenerate, so it
# works differently: one named app at a time, never as part of --apply, and
# everything is moved to the Trash rather than deleted, so it can be put back.
#===============================================================================

# Value of a top-level string key in a plist. PlistBuddy reads binary plists;
# the awk fallback covers XML ones where it is absent (the test suite on Linux).
plist_value(){ # <plist> <key>
  if [ -x /usr/libexec/PlistBuddy ]; then
    /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null
  else
    awk -v k="<key>$2</key>" '
      { line = $0
        if (!found) { i = index(line, k); if (!i) next; found = 1; line = substr(line, i + length(k)) }
        if (match(line, /<string>[^<]*<\/string>/)) { print substr(line, RSTART + 8, RLENGTH - 17); exit } }
    ' "$1" 2>/dev/null
  fi
}

# Checks that <path> is an app this tool may remove and sets A_NAME and A_ID.
# On refusal, A_WHY says why and the status is non-zero.
app_info(){ # <app path>
  local app="$1" d parent inside=0
  A_NAME=""; A_ID=""; A_WHY=""
  case "$app" in *.app) ;; *) A_WHY="not an .app bundle"; return 1 ;; esac
  [ -d "$app" ] && [ ! -L "$app" ] || { A_WHY="no such app"; return 1; }
  # Compared with links resolved: /Volumes paths and /var are often spelled two ways.
  parent=$(real_path "$(dirname "$app")")
  for d in "${APP_DIRS[@]}"; do [ -n "$parent" ] && [ "$parent" = "$(real_path "$d")" ] && inside=1; done
  [ "$inside" = 1 ] || { A_WHY="only apps directly inside ${APP_DIRS[*]} can be uninstalled"; return 1; }
  A_NAME=$(basename "$app" .app)
  # The name is substituted into paths below too: "..app" would make it ".",
  # and ~/Library/Caches/@NAME@ the whole Caches folder.
  case "$A_NAME" in ''|.|..|*$'\n'*) A_WHY="the app's name cannot be used to find its files"; return 1 ;; esac
  A_ID=$(plist_value "$app/Contents/Info.plist" CFBundleIdentifier)
  # The identifier is substituted into paths below, so it must look like one.
  case "$A_ID" in
    ""|*[!A-Za-z0-9.-]*|.*|*.) A_WHY="the app has no usable bundle identifier"; return 1 ;;
    *.*) ;;
    *) A_WHY="the app has no usable bundle identifier"; return 1 ;;
  esac
  case "$A_ID" in com.apple.*) A_WHY="Apple's own apps are managed by macOS"; return 1 ;; esac
  return 0
}

app_running(){ # <app path>
  local procs
  procs=$(ps -axo command= 2>/dev/null)   # captured: a pipe into grep -q would trip pipefail
  case "$procs" in *"$1/Contents/MacOS/"*) return 0 ;; esac
  return 1
}

# Everything linked to the app described by A_NAME / A_ID that exists on disk:
# its rows from APP_LEFTOVERS and APP_EXTRAS, and command-line links that point
# into the bundle. Parallel arrays, LEFT_COUNT entries:
#   LEFT=path  LEFT_LVL=2 (regenerates) | 3 (settings, data)  LEFT_KIND=data|link
LEFT=(); LEFT_LVL=(); LEFT_KIND=(); LEFT_COUNT=0
left_add(){ # <path> <level> <kind>
  local i
  [ -e "$1" ] || [ -L "$1" ] || return 0
  for ((i=0;i<LEFT_COUNT;i++)); do [ "${LEFT[i]}" = "$1" ] && return 0; done
  LEFT[LEFT_COUNT]="$1"; LEFT_LVL[LEFT_COUNT]="$2"; LEFT_KIND[LEFT_COUNT]="$3"
  LEFT_COUNT=$((LEFT_COUNT+1))
}
app_leftovers(){ # <app path>
  local row lvl tpl id p dir rest
  LEFT=(); LEFT_LVL=(); LEFT_KIND=(); LEFT_COUNT=0
  for row in "${APP_LEFTOVERS[@]}"; do
    lvl="${row%%|*}"; tpl="${row#*|}"
    p="$H/${tpl//@ID@/$A_ID}"; left_add "${p//@NAME@/$A_NAME}" "$lvl" data
  done
  for row in "${APP_EXTRAS[@]}"; do
    id="${row%%|*}"; rest="${row#*|}"; lvl="${rest%%|*}"; tpl="${rest#*|}"
    [ "$id" = "$A_ID" ] || continue
    case "$tpl" in
      *'*') for p in "$H/${tpl%\*}"*; do left_add "$p" "$lvl" data; done ;;   # version suffix only
      *)    left_add "$H/$tpl" "$lvl" data ;;
    esac
  done
  # Commands that are links into the bundle (`code`, `docker`, …) stop working
  # the moment the app is gone.
  while IFS= read -r dir; do
    [ -n "$dir" ] || continue
    while IFS= read -r p; do
      [ -n "$p" ] && left_add "$p" 3 link
    done <<LINKS
$(find "$dir" -maxdepth 1 -type l -lname "$1/*" 2>/dev/null)
LINKS
  done <<BINS
$(bin_dirs)
BINS
  return 0
}

# Prints the path of another installed copy of the app described by A_ID (the
# same app in /Applications and on an external disk, say); non-zero if this is
# the only one. Both copies share one set of files in ~/Library.
app_twin(){ # <app path>
  local d other self
  self=$(real_path "$1")
  for d in "${APP_DIRS[@]}"; do
    for other in "$d"/*.app; do
      [ -d "$other" ] && [ "$(real_path "$other")" != "$self" ] || continue
      [ "$(plist_value "$other/Contents/Info.plist" CFBundleIdentifier)" = "$A_ID" ] || continue
      printf '%s' "$other"; return 0
    done
  done
  return 1
}

# Move to the Trash. A name already there gets a time suffix, never overwritten.
# Something on an external disk goes to that disk's own Trash, as Finder does:
# moving it to ~/.Trash would copy it onto the internal disk instead.
trash(){ # <path>
  local dir="$H/.Trash" vol dest
  if vol=$(vol_of "$(dirname "$1")"); then
    dir="$vol/.Trashes/$(id -u)"
    mkdir -p "$dir" 2>/dev/null || dir="$H/.Trash"
  fi
  dest="$dir/$(basename "$1")"
  [ -e "$dest" ] && dest="$dest $(date '+%H.%M.%S')"
  mkdir -p "$dir" 2>/dev/null && mv "$1" "$dest" 2>/dev/null
}

# Ask Finder to move a path to the Trash. Used when a plain move is refused:
# an app installed from the App Store or a .pkg belongs to root, and Finder is
# what asks for the administrator password. The path is passed as an argument,
# never pasted into the script. MACSTORAGE_NO_FINDER turns this off for tests.
finder_trash(){ # <path>
  [ -z "${MACSTORAGE_NO_FINDER:-}" ] && command -v osascript >/dev/null || return 1
  osascript -e 'on run argv' \
            -e 'tell application "Finder" to delete (POSIX file (item 1 of argv) as alias)' \
            -e 'end run' "$1" >/dev/null 2>&1
  [ ! -e "$1" ]
}

# Move to the Trash by whichever way works; non-zero if the path is still there.
remove_to_trash(){ trash "$1" || finder_trash "$1"; }

#--- --apps --------------------------------------------------------------------
apps_list(){
  local d app sep="" bytes running
  if [ "$JSON" != 1 ]; then
    hdr "INSTALLED APPS  ${D}(Apple's own are left out)${N}"
  else printf '{"apps":['; fi
  for d in "${APP_DIRS[@]}"; do
    for app in "$d"/*.app; do
      app_info "$app" || continue
      bytes=$(size_of "$app")
      if [ "$JSON" = 1 ]; then
        running=false; app_running "$app" && running=true
        printf '%s{"name":%s,"path":%s,"id":%s,"bytes":%s,"running":%s}' "$sep" \
               "$(json_str "$A_NAME")" "$(json_str "$app")" "$(json_str "$A_ID")" "${bytes:-0}" "$running"; sep=","
      else
        printf '  %-10s %s  %s%s%s\n' "$(human "$bytes")" "$app" "$D" "$A_ID" "$N"
      fi
    done
  done
  if [ "$JSON" = 1 ]; then printf ']}\n'
  else printf '\n  %smacstorage --uninstall "/Applications/Name.app"%s   %sshow what would be removed%s\n' "$C" "$N" "$D" "$N"; fi
}

#--- --uninstall ---------------------------------------------------------------
level_name(){ case "$1" in 2) printf 'safe' ;; *) printf 'deep' ;; esac; }

# One row of the plan as JSON. l is 0 for the app itself.
plan_row(){ # <path> <bytes> <kind> <level>
  printf '{"a":%s,"p":%s,"s":%s,"kind":"%s","l":%s}' "$(json_str "$1")" "$(json_str "$(tilde "$1")")" "${2:-0}" "$3" "$4"
}

uninstall_app(){
  local app="${UNINSTALL%/}" i bytes total=0 failed=0 running=false twin=""
  if ! app_info "$app"; then
    err "cannot uninstall $app: $A_WHY"; echo "  nothing was removed"; return 2
  fi
  app_leftovers "$app"
  twin=$(app_twin "$app") || twin=""
  app_running "$app" && running=true
  [ "$ONLY_COUNT" -gt 0 ] && { uninstall_linked "$app" "$running"; return; }

  # The plan, for the Mac app. Never acts. Every linked file is listed, so the
  # app can offer them one by one; "total" is what a full uninstall would move,
  # which leaves the linked files out when another copy still uses them.
  if [ "$JSON" = 1 ]; then
    bytes=$(size_own "$app"); total=${bytes:-0}
    printf '{"name":%s,"path":%s,"id":%s,"running":%s,"items":[' \
           "$(json_str "$A_NAME")" "$(json_str "$app")" "$(json_str "$A_ID")" "$running"
    plan_row "$app" "$bytes" app 0
    for ((i=0;i<LEFT_COUNT;i++)); do
      bytes=$(size_own "${LEFT[i]}"); [ -z "$twin" ] && total=$((total + ${bytes:-0}))
      printf ','; plan_row "${LEFT[i]}" "$bytes" "${LEFT_KIND[i]}" "${LEFT_LVL[i]}"
    done
    printf '],"total":%s,"twin":%s}\n' "$total" "$(json_str "$twin")"
    return 0
  fi

  hdr "UNINSTALL — $A_NAME  ${D}$A_ID${N}"
  if [ "$APPLY" = 1 ]; then echo "${B}${R}APPLY MODE — moving to the Trash${N}"
  else echo "${D}dry run — nothing will be removed${N}"; fi
  sub "the app"
  bytes=$(size_own "$app"); total=${bytes:-0}
  printf '  %-10s %s\n' "$(human "$bytes")" "$(tilde "$app")"
  sub "files linked to it  ${R}(deep = settings, logins, saved data)${N}"
  [ "$LEFT_COUNT" = 0 ] && echo "  ${D}none found${N}"
  for ((i=0;i<LEFT_COUNT;i++)); do
    bytes=$(size_own "${LEFT[i]}"); [ -z "$twin" ] && total=$((total + ${bytes:-0}))
    printf '  %-10s %-5s %s\n' "$(human "$bytes")" "$(level_name "${LEFT_LVL[i]}")" "$(tilde "${LEFT[i]}")"
  done
  [ -n "$twin" ] && [ "$LEFT_COUNT" -gt 0 ] && echo "  ${D}kept — another copy of $A_NAME uses them: $twin${N}"
  printf '\n  %sTotal: %s%s\n' "$B" "$(human "$total")" "$N"

  if [ "$APPLY" != 1 ]; then
    printf '  %smacstorage --uninstall "%s" --apply%s   %smove all of it to the Trash%s\n' "$C" "$app" "$N" "$D" "$N"
    [ "$LEFT_COUNT" -gt 0 ] && printf '  %smacstorage --uninstall "%s" --only <path> --apply%s   %skeep the app, move only that file%s\n' "$C" "$app" "$N" "$D" "$N"
    return 0
  fi
  if [ "$running" = true ]; then
    err "$A_NAME is running — quit it and run this again"; echo "  nothing was removed"; return 1
  fi
  # The app goes first. If it cannot be moved, its data is left alone: an app
  # that is still installed but has lost its settings is the worst outcome.
  if ! remove_to_trash "$app"; then
    err "could not move $A_NAME to the Trash — it belongs to an administrator and Finder was not given the password (or was not allowed to help)"
    echo "  nothing was removed"; return 1
  fi
  [ -n "$twin" ] && LEFT_COUNT=0        # the other copy still needs them
  for ((i=0;i<LEFT_COUNT;i++)); do
    remove_to_trash "${LEFT[i]}" || { warn "could not move $(tilde "${LEFT[i]}") — macOS may be protecting it"; failed=$((failed+1)); }
  done
  ok "$A_NAME and $((LEFT_COUNT - failed)) of $LEFT_COUNT linked items moved to the Trash"
  echo "  ${D}changed your mind? drag them back out of the Trash before emptying it${N}"
  [ "$failed" = 0 ]
}

# --uninstall <app> --only <path>…: keep the app, move only the named linked
# files. Every path must be one app_leftovers found for this app; one that is
# not stops the run before anything moves. The app bundle is never accepted.
uninstall_linked(){ # <app path> <running: true|false>
  local app="$1" running="$2" i j found bytes total=0 failed=0
  for ((i=0;i<ONLY_COUNT;i++)); do
    found=0
    for ((j=0;j<LEFT_COUNT;j++)); do [ "${LEFT[j]}" = "${ONLY[i]}" ] && found=1; done
    if [ "$found" = 0 ]; then
      err "not a file linked to $A_NAME: ${ONLY[i]}"; echo "  nothing was removed"; return 2
    fi
  done
  hdr "CLEAN — $A_NAME  ${D}the app itself stays${N}"
  if [ "$APPLY" = 1 ]; then echo "${B}${R}APPLY MODE — moving to the Trash${N}"
  else echo "${D}dry run — nothing will be removed${N}"; fi
  for ((i=0;i<ONLY_COUNT;i++)); do
    bytes=$(size_own "${ONLY[i]}"); total=$((total + ${bytes:-0}))
    printf '  %-10s %s\n' "$(human "$bytes")" "$(tilde "${ONLY[i]}")"
  done
  printf '\n  %sTotal: %s%s\n' "$B" "$(human "$total")" "$N"
  [ "$APPLY" = 1 ] || return 0
  if [ "$running" = true ]; then
    err "$A_NAME is running — quit it and run this again"; echo "  nothing was removed"; return 1
  fi
  for ((i=0;i<ONLY_COUNT;i++)); do
    remove_to_trash "${ONLY[i]}" || { warn "could not move $(tilde "${ONLY[i]}") — macOS may be protecting it"; failed=$((failed+1)); }
  done
  ok "$((ONLY_COUNT - failed)) of $ONLY_COUNT items moved to the Trash; $A_NAME is still installed"
  echo "  ${D}the space is freed when the Trash is emptied${N}"
  [ "$failed" = 0 ]
}
