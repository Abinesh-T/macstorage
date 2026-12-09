# shellcheck shell=bash
#===============================================================================
# admin — system files that belong to root: logs, crash reports, leftovers of
# macOS updates. Reached only through --system, never by a cleanup level.
#
# Everything here is a fixed, literal command from ADMIN_TASKS. Nothing found
# on disk is ever pasted into a command that runs as root. macOS asks for the
# administrator password in its own dialog; this tool never sees it.
#===============================================================================

# "<id>|<label>|<command run as root>"
ADMIN_TASKS=(
  "logs|System log archive — every past log entry is erased (what Console and investigations read); macOS starts a fresh one|/usr/bin/log erase --all"
  "rotated|Old rotated logs in /private/var/log|/usr/bin/find /private/var/log -type f \\( -name '*.gz' -o -name '*.bz2' -o -name '*.[0-9]' \\) -delete"
  "reports|System crash and diagnostic reports older than 7 days|/usr/bin/find /Library/Logs/DiagnosticReports -type f -mtime +7 -delete"
  "updates|Downloaded macOS update files|/usr/bin/find /Library/Updates -mindepth 1 -maxdepth 1 -type d -exec /bin/rm -rf {} +"
  "installers|macOS installers — re-downloadable from the App Store|/bin/rm -rf /Applications/Install\\ macOS*.app '/macOS Install Data'"
  "snapshots|Time Machine local snapshots — the restore points kept on this Mac are deleted; backups on your backup disk stay|/usr/bin/tmutil deletelocalsnapshots /"
  "links|Commands in /usr/local/bin that point at nothing|for l in /usr/local/bin/*; do [ -L \"\$l\" ] && [ ! -e \"\$l\" ] || continue; t=\$(/usr/bin/readlink \"\$l\"); case \"\$t\" in /Volumes/*) n=\"\${t#/Volumes/}\"; [ -d \"/Volumes/\${n%%/*}\" ] || continue ;; esac; /bin/rm -f \"\$l\"; done"
)
admin_field(){ # <row> <1|2|3>
  local rest="$1"
  case "$2" in
    1) printf '%s' "${rest%%|*}" ;;
    2) rest="${rest#*|}"; printf '%s' "${rest%%|*}" ;;
    3) rest="${rest#*|}"; printf '%s' "${rest#*|}" ;;
  esac
}

# Bytes a task would free, measured without privileges; 0 hides the task.
admin_size(){ # <id>
  local total=0 kb p
  case "$1" in
    logs)
      for p in /private/var/db/diagnostics /private/var/db/uuidtext; do
        kb=$(size_own "$p"); total=$((total + ${kb:-0}))
      done; echo "$total" ;;
    rotated)
      find /private/var/log -type f \( -name '*.gz' -o -name '*.bz2' -o -name '*.[0-9]' \) -exec stat -f %b {} + 2>/dev/null | blocks_to_bytes ;;
    reports)
      find /Library/Logs/DiagnosticReports -type f -mtime +7 -exec stat -f %b {} + 2>/dev/null | blocks_to_bytes ;;
    updates)
      for p in /Library/Updates/*/; do
        [ -d "$p" ] || continue
        kb=$(size_own "${p%/}"); total=$((total + ${kb:-0}))
      done; echo "$total" ;;
    installers)
      for p in /Applications/Install\ macOS*.app "/macOS Install Data"; do
        [ -e "$p" ] || continue
        kb=$(size_own "$p"); total=$((total + ${kb:-0}))
      done; echo "$total" ;;
    snapshots)
      # Their size is not reported to ordinary users: 1 byte marks "present".
      command -v tmutil >/dev/null || { echo 0; return; }
      p=$(tmutil listlocalsnapshots / 2>/dev/null)
      case "$p" in *com.apple.*) echo 1 ;; *) echo 0 ;; esac ;;
    links)
      # Links have no size either: 1 byte marks "at least one".
      [ -n "$(dangling_in /usr/local/bin | head -1)" ] && echo 1 || echo 0 ;;
    *) echo 0 ;;
  esac
}

# Run one shell command as root through the macOS password dialog.
# MACSTORAGE_NO_ADMIN turns this off for tests.
run_as_admin(){ # <command>
  [ -z "${MACSTORAGE_NO_ADMIN:-}" ] && command -v osascript >/dev/null || return 1
  osascript -e 'on run argv' \
            -e 'do shell script (item 1 of argv) with administrator privileges' \
            -e 'end run' "$1" >/dev/null 2>&1
}

# true if this task was asked for: all of them, or those named with --only.
admin_wanted(){ # <id>
  local i
  [ "$ONLY_COUNT" = 0 ] && return 0
  for ((i=0;i<ONLY_COUNT;i++)); do [ "${ONLY[i]}" = "$1" ] && return 0; done
  return 1
}

#--- --system ------------------------------------------------------------------
system_clean(){
  local row id i known bytes total=0 script="" sep="" count=0 before=0 after=0 used=0 free=0
  for ((i=0;i<ONLY_COUNT;i++)); do
    known=0
    for row in "${ADMIN_TASKS[@]}"; do [ "$(admin_field "$row" 1)" = "${ONLY[i]}" ] && known=1; done
    if [ "$known" = 0 ]; then
      if [ "$JSON" != 1 ]; then err "not a system task, refusing: ${ONLY[i]}"; echo "  nothing was removed"; fi
      return 2
    fi
  done

  if [ "$JSON" = 1 ]; then              # the list, for the Mac app. Never acts.
    printf '{"tasks":['
    for row in "${ADMIN_TASKS[@]}"; do
      id=$(admin_field "$row" 1); bytes=$(admin_size "$id"); [ "${bytes:-0}" -gt 0 ] || continue
      printf '%s{"id":%s,"label":%s,"bytes":%s,"command":%s}' "$sep" "$(json_str "$id")" \
             "$(json_str "$(admin_field "$row" 2)")" "$bytes" "$(json_str "$(admin_field "$row" 3)")"; sep=","
    done
    printf ']}\n'
    return 0
  fi

  hdr "SYSTEM FILES — need an administrator"
  if [ "$APPLY" = 1 ]; then echo "${B}${R}APPLY MODE — macOS will ask for an administrator password${N}"
  else echo "${D}dry run — nothing will be removed${N}"; fi
  for row in "${ADMIN_TASKS[@]}"; do
    id=$(admin_field "$row" 1); admin_wanted "$id" || continue
    bytes=$(admin_size "$id"); [ "${bytes:-0}" -gt 0 ] || continue
    count=$((count+1)); total=$((total + bytes))
    # Snapshots report no size to ordinary users, and links have none.
    if [ "$bytes" -le 1 ]; then printf '  %-10s %s\n' "present" "$(admin_field "$row" 2)"
    else printf '  %-10s %s\n' "$(human "$bytes")" "$(admin_field "$row" 2)"; fi
    printf '             %s%s%s\n' "$D" "$(admin_field "$row" 3)" "$N"
    script="$script${script:+; }$(admin_field "$row" 3)"
  done
  if [ "$count" = 0 ]; then echo "  ${D}nothing found${N}"; return 0; fi
  printf '\n  %sTotal: about %s%s\n' "$B" "$(human "$total")" "$N"
  if [ "$APPLY" != 1 ]; then
    printf '  %smacstorage --system --apply%s   %srun the commands above as an administrator%s\n' "$C" "$N" "$D" "$N"
    return 0
  fi
  read -r before used free <<EOF
$(disk_stats)
EOF
  before=${free:-0}
  # One script, so the password is asked for once. A task that fails does not
  # stop the ones after it.
  if ! run_as_admin "$script"; then
    err "not run — the administrator password was not given, or macOS refused"
    echo "  nothing was removed"; return 1
  fi
  read -r after used free <<EOF
$(disk_stats)
EOF
  after=${free:-0}
  ok "$count system tasks run"
  [ "$after" -gt "$before" ] && printf '  %sfreed: %s%s\n' "$B$G" "$(human $((after - before)))" "$N"
  return 0
}
