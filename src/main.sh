# shellcheck shell=bash
#===============================================================================
# main — the closing cheatsheet, dispatch, and report capture
#===============================================================================

cheatsheet(){
  local c="macstorage"; command -v macstorage >/dev/null 2>&1 || c="bash $SELF"
  local lvlflag=""; [ "$LEVEL_SET" = 1 ] && case $LEVEL in 1) lvlflag=" --junk";; 3) lvlflag=" --deep";; 4) lvlflag=" --max --yes";; esac
  printf '\n%sWHAT NOW%s\n' "$B" "$N"
  if [ "$APPLY" = 0 ]; then
    printf '  %s%s%s%s        %sactually do it%s\n' "$C" "$c$lvlflag" " --apply" "$N" "$D" "$N"
    [ "$LEVEL" -lt 3 ] && printf '  %s%s --deep%s              %sfree more (iOS DeviceSupport, Chrome AI model)%s\n' "$C" "$c" "$N" "$D" "$N"
  else
    printf '  %s%s --status%s            %squick check%s\n' "$C" "$c" "$N" "$D" "$N"
    printf '  %s%s --apply%s             %sre-run monthly, caches always come back%s\n' "$C" "$c" "$N" "$D" "$N"
  fi
  printf '  %s%s --pick%s              %schoose item by item%s\n' "$C" "$c" "$N" "$D" "$N"
  printf '  %s%s --find%s              %sone-off junk needing your judgement%s\n' "$C" "$c" "$N" "$D" "$N"
  printf '  %s%s --help%s              %sall commands%s\n' "$C" "$c" "$N" "$D" "$N"
  [ "$c" != "macstorage" ] && printf '  %sbash %s --install%s   %sget a short "macstorage" command%s\n' "$C" "$SELF" "$N" "$D" "$N"
  return 0
}

# --links, or --link/--doctor/--unlink naming folders with --only: moving
# folders, which needs none of the cleanup searches.
link_mode(){
  [ "$LINKS" = 1 ] && return 0
  [ "$ONLY_COUNT" -gt 0 ] && { [ "$DO_LINK" = 1 ] || [ "$UNLINK" = 1 ]; }
}

main(){
  # --json output must be the document alone, so these run before the banner.
  if [ "$JSON" = 1 ]; then
    if   [ "$SHOW_LOG" = 1 ];  then log_json
    elif [ "$DEV" = 1 ];       then do_dev
    elif [ "$DRIVES" = 1 ];    then drives_json
    elif [ "$VENVS" = 1 ];     then do_venvs
    elif [ "$LINKS" = 1 ];     then links_json
    elif [ "$APPS" = 1 ];      then apps_list
    elif [ "$SYSTEM" = 1 ];    then system_clean
    elif [ -n "$UNINSTALL" ];  then uninstall_app
    else scan_manifest; scan_json; fi
    return
  fi
  printf '%smacstorage %s%s  %s\n' "$B" "$VERSION" "$N" "$(date '+%Y-%m-%d %H:%M')"
  if [ "$SHOW_LOG" = 1 ]; then show_log; return; fi
  if [ "$INSTALL" = 1 ]; then do_install; return; fi
  if [ "$STATUS"  = 1 ]; then do_status;  return; fi
  if [ "$PICK"    = 1 ]; then pick_ui;      cheatsheet; return; fi
  if [ "$DEV" = 1 ];          then do_dev; return; fi
  if [ "$DRIVES" = 1 ];       then drives_list; return; fi
  if [ "$VENVS" = 1 ];        then do_venvs; return; fi
  if [ "$LINKS" = 1 ];        then links_list; return; fi
  if [ "$APPS" = 1 ];         then apps_list; return; fi
  if [ "$SYSTEM" = 1 ];       then system_clean; return; fi
  # Before --only: with --uninstall, --only names linked files of that app.
  if [ -n "$UNINSTALL" ];     then uninstall_app; return; fi
  if link_mode;               then link_only; return; fi
  if [ "$ONLY_COUNT" -gt 0 ]; then reclaim_only; return; fi
  if [ "$DOCKER_INFO" = 1 ]; then docker_report; cheatsheet; return; fi
  if [ "$FIND"    = 1 ]; then find_junk;  cheatsheet; return; fi
  if [ "$UNLINK"  = 1 ]; then do_unlink;  cheatsheet; return; fi
  if [ "$DOCTOR"  = 1 ]; then do_link;    cheatsheet; return; fi

  audit
  reclaim
  [ "$DO_LINK" = 1 ] && do_link
  if [ "$APPLY" = 1 ]; then
    hdr "FREE SPACE NOW"
    df -h /System/Volumes/Data 2>/dev/null | awk 'NR==2{printf "  %s used, %s free (%s full)\n",$3,$4,$5}'
    disk_meter
  fi
  cheatsheet
}

# Keeps the newest 10 reports. Their names sort by date (report-YYYYmmdd-HHMMSS),
# so the glob's own order is the age order; no `ls | xargs`, which splits names.
prune_reports(){
  local f all=() i
  for f in "$CFG_DIR"/report-*.txt; do [ -f "$f" ] && all+=("$f"); done
  for ((i=0; i<${#all[@]}-10; i++)); do rm -f -- "${all[i]}"; done
}

# Entry point: flags, saved config, then the run. A run that changes something
# is logged (log.sh); a dry run of the cleanup is saved as a report file.
macstorage(){
  local report="" status
  RUN_CMD="macstorage$(printf ' %q' "$@")"
  parse_args "$@"
  load_config
  add_volumes                          # before add_leftovers: it widens APP_DIRS
  add_python                           # conda rows, and folders --link may move
  # The searches below are only for the cleanup commands; the app list, an
  # uninstall, the system tasks, --status, --log, --dev, Python environments and
  # moving folders do not use the manifest.
  if [ "$APPS" = 0 ] && [ -z "$UNINSTALL" ] && [ "$SYSTEM" = 0 ] && [ "$STATUS" = 0 ] && [ "$VENVS" = 0 ] &&
     [ "$DEV" = 0 ] && [ "$DRIVES" = 0 ] && [ "$SHOW_LOG" = 0 ] && ! link_mode; then
    add_leftovers
    add_orphans
    add_system
    add_backups                        # after add_orphans: it needs the installed-app index
    # Level 4 rows are only ever shown to someone choosing by hand.
    if [ "$PICK" = 1 ] || [ "$JSON" = 1 ] || [ "$ONLY_COUNT" -gt 0 ]; then add_wide_backups; fi
    index_manifest                     # last: age rules skip what other rows own
  fi
  if ! changes_something; then
    if [ "$WRITE_REPORT" != 1 ]; then main; return; fi
    report="$CFG_DIR/report-$(date +%Y%m%d-%H%M%S).txt"
    main 2>&1 | tee "$report"
    status=${PIPESTATUS[0]}            # main's own status, not tee's
  else
    run_logged main
    status=$?
    if [ "$WRITE_REPORT" = 1 ]; then
      report="$CFG_DIR/report-$(date +%Y%m%d-%H%M%S).txt"
      cp "$LOGGED_OUTPUT" "$report"
    fi
    rm -f "$LOGGED_OUTPUT"
    printf '\nlogged: %s\n' "$(tilde "$LOG_FILE")"
  fi
  if [ -n "$report" ]; then
    printf '\nreport saved: %s\n' "$report"
    prune_reports
  fi
  return "$status"
}
