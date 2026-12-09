# shellcheck shell=bash
#===============================================================================
# log — a record of every run that changed something
#
# Scans, listings and dry runs are never written: the log answers "what did
# macstorage do to my disk", not "what did it look at". Each entry is built in
# a temporary file and appended whole when the run ends, so two runs at once
# (the app starts one per action) never interleave their lines.
#
# Entry format, parsed by log_json and by people:
#   ==== 2026-12-09 12:30:01 | app | ok | 12s
#   $ macstorage --link /Volumes/SSD --only /Users/me/.gradle --apply
#   <the run's output, colours stripped>
#===============================================================================

LOG_DIR="$HOME/Library/Logs/macstorage"     # where macOS keeps app logs; Console.app lists it
LOG_FILE="$LOG_DIR/macstorage.log"
LOG_MAX="${MACSTORAGE_LOG_MAX:-1048576}"   # bytes; past this the file becomes macstorage.log.1
LOG_SHOW=10                                 # entries `--log` prints
LOG_JSON_MAX=200                            # entries `--log --json` returns, newest first
LOG_HEADER='^==== .* [|] .* [|] .* [|] [0-9]+s$'   # bracketed: awk -v would read \| as alternation

# -> success when this run deletes, moves, rebuilds or writes something.
# --pick is not here: it only changes something after the user types "yes",
# so it writes its own entry at that point (pick_ui).
changes_something(){
  [ "$INSTALL" = 1 ] && return 0
  [ "$APPLY" = 1 ] || return 1
  # These list things whatever else is passed, --apply included.
  if [ "$JSON" = 1 ] || [ "$LINKS" = 1 ] || [ "$STATUS" = 1 ] || [ "$APPS" = 1 ] ||
     [ "$FIND" = 1 ] || [ "$DOCKER_INFO" = 1 ] || [ "$SHOW_LOG" = 1 ]; then return 1; fi
  if [ "$VENVS" = 1 ] && [ -z "$VENV_ACTION" ]; then return 1; fi
  return 0
}

# <exit status> <seconds> <file holding the run's output> -> appends one entry.
# A log that cannot be written never fails the run itself, but says so.
log_write(){
  local result="ok" entry
  [ "$1" = 0 ] || result="failed (exit $1)"
  if ! mkdir -p "$LOG_DIR" 2>/dev/null; then
    printf 'macstorage: cannot create %s — this run was not logged\n' "$LOG_DIR" >&2; return 0
  fi
  if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE")" -ge "$LOG_MAX" ]; then
    mv -f "$LOG_FILE" "$LOG_FILE.1"
  fi
  entry=$(mktemp "${TMPDIR:-/tmp}/macstorage-log.XXXXXX") || {
    printf 'macstorage: no temporary file — this run was not logged\n' >&2; return 0; }
  {
    printf '==== %s | %s | %s | %ss\n' "$(date '+%Y-%m-%d %H:%M:%S')" "${MACSTORAGE_CALLER:-terminal}" "$result" "$2"
    printf '$ %s\n' "$RUN_CMD"
    # Colours stripped, other control characters shown as "?", and an output
    # line that starts like an entry header indented: names printed by the
    # run come from disk, and must not be able to add a fake entry.
    sed -e $'s/\033\\[[0-9;]*[A-Za-z]//g' -e 's/^====/ ====/' "$3" | LC_ALL=C tr '\000-\010\013-\037\177' '?'
    echo
  } > "$entry"
  cat "$entry" >> "$LOG_FILE" || printf 'macstorage: cannot write %s — this run was not logged\n' "$LOG_FILE" >&2
  rm -f "$entry"
}

# <command...> -> runs it with its output shown and recorded, then logs it.
# Ctrl-C still leaves an entry: an interrupted delete is the one most worth reading.
run_logged(){
  local out started status
  out=$(mktemp "${TMPDIR:-/tmp}/macstorage-run.XXXXXX") || { "$@"; return; }
  started=$(date +%s)
  trap 'log_write 130 $(( $(date +%s) - started )) "$out"; rm -f "$out"; exit 130' INT TERM
  "$@" 2>&1 | tee "$out"
  status=${PIPESTATUS[0]}
  trap - INT TERM
  log_write "$status" $(( $(date +%s) - started )) "$out"
  LOGGED_OUTPUT="$out"                     # the caller copies it to a report, then removes it
  return "$status"
}

#--- reading it back -----------------------------------------------------------

show_log(){
  if [ "$JSON" = 1 ]; then log_json; return; fi
  if [ ! -s "$LOG_FILE" ]; then
    printf '  nothing logged yet — runs that delete, move or rebuild something are recorded in %s\n' "$(tilde "$LOG_FILE")"
    return 0
  fi
  if [ "$LOG_ALL" = 1 ]; then
    cat "$LOG_FILE.1" "$LOG_FILE" 2>/dev/null
  else
    # Two passes over the file: find where each entry starts, then print the last few.
    awk -v n="$LOG_SHOW" -v h="$LOG_HEADER" \
      'FNR==NR { if ($0 ~ h) s[++c]=FNR; next } FNR >= s[c>n ? c-n+1 : 1]' "$LOG_FILE" "$LOG_FILE"
  fi
  printf '%slog: %s   (--log --all for everything)%s\n' "$D" "$(tilde "$LOG_FILE")" "$N"
}

# {"path":"…","entries":[{"time","by","exit","secs","command","output"}]}, newest first.
log_json(){
  printf '{"path":%s,"entries":' "$(json_str "$LOG_FILE")"
  if [ -s "$LOG_FILE" ]; then
    awk -v max="$LOG_JSON_MAX" -v h="$LOG_HEADER" '
      function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s)
                        gsub(/</, "\\u003c", s); gsub(/[\001-\037\177]/, "", s); return s }
      $0 ~ h {
        n++; split(substr($0, 6), f, / \| /)
        t[n] = f[1]; by[n] = f[2]; secs[n] = f[4] + 0; cmd[n] = ""; out[n] = ""; hascmd[n] = 0
        ex[n] = f[3]; if (ex[n] == "ok") ex[n] = 0; else { sub(/^failed \(exit /, "", ex[n]); sub(/\)$/, "", ex[n]) }
        next
      }
      n && !hascmd[n] && /^\$ / { cmd[n] = substr($0, 3); hascmd[n] = 1; next }
      n { out[n] = out[n] esc($0) "\\n" }
      END {
        printf "["
        for (i = n; i > 0 && i > n - max; i--) {
          o = out[i]; while (o ~ /\\n$/) o = substr(o, 1, length(o) - 2)
          printf "%s{\"time\":\"%s\",\"by\":\"%s\",\"exit\":%d,\"secs\":%d,\"command\":\"%s\",\"output\":\"%s\"}",
                 (i == n ? "" : ","), esc(t[i]), esc(by[i]), ex[i] + 0, secs[i], esc(cmd[i]), o
        }
        printf "]"
      }' "$LOG_FILE"
  else
    printf '[]'
  fi
  printf '}\n'
}
