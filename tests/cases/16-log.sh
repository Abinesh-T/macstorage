# shellcheck shell=bash
LOGF="$SANDBOX/Library/Logs/macstorage/macstorage.log"
entries(){ [ -f "$LOGF" ] && grep -c '^==== ' "$LOGF" || echo 0; }

section "log: what is written"
fixture
run --deep --no-report >/dev/null
run --json >/dev/null
run --links --json >/dev/null
run --venvs >/dev/null
[ "$(entries)" = 0 ];                     check "scans, listings and dry runs are not logged" $? "$(cat "$LOGF" 2>/dev/null)"

out=$(run --only "$SANDBOX/.Trash" --apply)
[ "$(entries)" = 1 ];                     check "a run that deletes is logged" $? "$(cat "$LOGF" 2>/dev/null)"
has "$out" "logged: ~/Library/Logs/macstorage/macstorage.log"; check "and says where" $? "$out"
log=$(cat "$LOGF")
has "$log" "| terminal | ok | ";          check "the entry says who ran it and that it worked" $? "$log"
has "$log" "\$ macstorage --only $SANDBOX/.Trash --apply"; check "it records the command" $? "$log"
has "$log" "$TILDE/.Trash";                     check "it records what was removed" $? "$log"
hasnt "$log" $'\033';                     check "colours are stripped" $? "$log"

MACSTORAGE_CALLER=app run --only /etc/hosts --apply >/dev/null
log=$(cat "$LOGF")
has "$log" "| app | failed (exit 2) | "; check "a refused run is logged as failed, with the caller" $? "$log"

section "log: survives cleanup"
mkdir -p "$SANDBOX/Library/Logs/SomeApp"; echo x > "$SANDBOX/Library/Logs/SomeApp/a.log"
run --junk --apply --no-report >/dev/null
[ -f "$LOGF" ] && [ ! -e "$SANDBOX/Library/Logs/SomeApp" ]
check "app logs are cleared but macstorage's own log stays" $? "$(ls -R "$SANDBOX/Library/Logs")"

section "log: reading it back"
out=$(run --log)
has "$out" "--only /etc/hosts --apply";   check "--log prints the entries" $? "$out"
hasnt "$out" "report saved";              check "--log writes no report" $? "$out"
before=$(entries); run --log >/dev/null
[ "$(entries)" = "$before" ];             check "--log is not itself logged" $?

out=$(run --log --json)
if command -v python3 >/dev/null; then
  printf '%s' "$out" | python3 -c '
import json, sys
d = json.load(sys.stdin)
e = d["entries"]
assert d["path"].endswith("/Library/Logs/macstorage/macstorage.log"), d["path"]
assert e[0]["command"].startswith("macstorage --junk"), e[0]   # newest first
assert e[1]["by"] == "app" and e[1]["exit"] == 2, e[1]
assert e[-1]["exit"] == 0 and "~/.Trash" in e[-1]["output"], e[-1]
' 2>&1
  check "--log --json lists entries newest first with their fields" $? "$out"
fi

for i in 1 2 3 4 5 6 7 8 9 10 11 12; do printf '==== 2026-01-01 00:00:%02d | terminal | ok | 0s\n$ macstorage old %s\nline\n\n' "$i" "$i" >> "$LOGF"; done
out=$(run --log)
hasnt "$out" "macstorage old 2"$'\n'; check "--log shows only the last 10 entries" $? "$out"
has "$out" "macstorage old 12";           check "including the newest" $? "$out"
out=$(run --log --all)
has "$out" "macstorage old 2"$'\n';       check "--log --all shows every entry" $? "$out"

section "log: rolls over"
MACSTORAGE_LOG_MAX=100 run --only "$SANDBOX/.gradle" --apply >/dev/null
[ -f "$LOGF.1" ] && [ "$(entries)" = 1 ]; check "a full log moves to macstorage.log.1 and a new one starts" $? "$(ls "$SANDBOX/Library/Logs/macstorage")"
out=$(run --log --all)
has "$out" "macstorage old 12";           check "--log --all still reads the rolled-over file" $? "$out"

rm -rf "$SANDBOX/Library/Logs/macstorage"
out=$(run --log)
has "$out" "nothing logged yet";          check "an empty log says so" $? "$out"
out=$(run --log --json)
[ "$out" = "{\"path\":\"$LOGF\",\"entries\":[]}" ]; check "and as JSON is an empty list" $? "$out"
