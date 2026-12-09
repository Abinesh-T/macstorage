# shellcheck shell=bash
section "moving one folder to a drive"
fixture
EXT="$SANDBOX/ssd"; mkdir -p "$EXT"
json_state(){ # <json> <path> — the "state" of that folder's row
  local row=${1#*\"p\":\"$2\"}; row=${row%%\}*}; row=${row#*\"state\":\"}; printf '%s' "${row%%\"*}"
}

out=$(run --links --json)
if command -v python3 >/dev/null; then
  printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null
  check "--links --json parses" $? "$out"
fi
has "$out" '"target":"","mounted":false'; check "--links with no drive chosen says so" $? "$out"
[ "$(json_state "$out" "$SANDBOX/.npm")" = local ]; check "a real folder is listed as local" $? "$out"
hasnt "$out" "/.cargo/registry";      check "a tool that is not set up is not listed" $?

out=$(run --link "$EXT" --only "$SANDBOX/.npm" --apply); rc=$?
[ "$rc" = 0 ] && [ -L "$SANDBOX/.npm" ];  check "--link --only moves that folder" $? "$out"
[ -f "$EXT/devcache/npm/_cacache/pkg" ];  check "its files are on the drive" $?
[ -d "$SANDBOX/.gradle" ] && [ ! -L "$SANDBOX/.gradle" ]; check "the other folders stay where they were" $?
[ -f "$SANDBOX/.Trash/junk" ];            check "moving one folder runs no cleanup" $?
[ ! -f "$SANDBOX/.zshrc" ];               check "moving one folder leaves ~/.zshrc alone" $?

out=$(run --links --json)
[ "$(json_state "$out" "$SANDBOX/.npm")" = linked ]; check "the moved folder is listed as linked" $? "$out"
has "$out" "\"dest\":\"$EXT/devcache/npm\""; check "the listing says where it lives" $?

out=$(run --doctor --only "$SANDBOX/Documents" --apply); rc=$?
[ "$rc" != 0 ] && [ -d "$SANDBOX/Documents" ] && [ ! -L "$SANDBOX/Documents" ]
check "--only refuses a folder that is not on the list" $? "$out"

rm -rf "$EXT/devcache/npm"
out=$(run --links --json)
[ "$(json_state "$out" "$SANDBOX/.npm")" = broken ]; check "a link whose folder is gone is listed as broken" $? "$out"
run --doctor --only "$SANDBOX/.npm" --apply > /dev/null
[ -d "$EXT/devcache/npm" ] && [ -L "$SANDBOX/.npm" ]; check "--doctor --only relinks it" $?

mkdir -p "$EXT/devcache/npm/_cacache"; echo "kept" > "$EXT/devcache/npm/_cacache/pkg"
out=$(run --unlink --only "$SANDBOX/.npm" --apply); rc=$?
[ "$rc" = 0 ] && [ -d "$SANDBOX/.npm" ] && [ ! -L "$SANDBOX/.npm" ]; check "--unlink --only brings the folder back" $? "$out"
[ "$(cat "$SANDBOX/.npm/_cacache/pkg" 2>/dev/null)" = kept ]; check "its files come back with it" $?
[ ! -e "$EXT/devcache/npm" ];             check "the drive's copy is removed" $?

ln -s "$SANDBOX/Documents" "$SANDBOX/.m2"
out=$(run --links --json)
[ "$(json_state "$out" "$SANDBOX/.m2")" = elsewhere ]; check "a link made by hand is listed as elsewhere" $? "$out"
run --link "$EXT" --only "$SANDBOX/.m2" --apply > /dev/null
[ "$(readlink "$SANDBOX/.m2")" = "$SANDBOX/Documents" ]; check "a link made by hand is left alone" $?

section "a folder in use"
# exec -a gives the stand-in process the command line the busy check looks for.
( exec -a "GradleDaemon $PROC_TAG" sleep 30 ) & daemon=$!
sleep 0.3
out=$(run --links --json)
row=${out#*\"p\":\"$SANDBOX/.gradle\"}; row=${row%%\}*}
has "$row" '"busy":true';                 check "a folder whose program runs is listed as busy" $? "$row"
out=$(run --link "$EXT" --only "$SANDBOX/.gradle" --apply); rc=$?
[ "$rc" != 0 ] && [ ! -L "$SANDBOX/.gradle" ] && [ -f "$SANDBOX/.gradle/caches/dep" ]
check "a folder in use is not moved" $? "$out"
has "$out" "in use";                      check "and the reason is given" $? "$out"
kill "$daemon" 2>/dev/null; wait "$daemon" 2>/dev/null

# Regression: the app scans all tabs at once, so another macstorage run's du of
# a folder matched its busy pattern and hid the Move button. A copy of sleep
# named du stands in for that du, carrying the pattern on its command line.
# Re-signed ad-hoc: newer macOS kills a copied system binary on launch, which
# left nothing running and let this test pass without testing anything.
mkdir -p "$SANDBOX/readers"; cp /bin/sleep "$SANDBOX/readers/du"
codesign --force --sign - "$SANDBOX/readers/du" 2>/dev/null
( exec -a "du -sk GradleDaemon $PROC_TAG" "$SANDBOX/readers/du" 30 ) & reader=$!
sleep 0.3
kill -0 "$reader" 2>/dev/null;            check "the stand-in reader is running" $?
out=$(run --links --json)
row=${out#*\"p\":\"$SANDBOX/.gradle\"}; row=${row%%\}*}
has "$row" '"busy":false';                check "a file tool reading the folder does not make it busy" $? "$row"
kill "$reader" 2>/dev/null; wait "$reader" 2>/dev/null

section "drive unplugged"
run --link "$EXT" --only "$SANDBOX/.npm" --apply > /dev/null
mv "$EXT" "$SANDBOX/ssd-away"
out=$(run --links --json)
[ "$(json_state "$out" "$SANDBOX/.npm")" = offline ]; check "links to an unplugged drive are listed as offline" $? "$out"
out=$(run --unlink --only "$SANDBOX/.npm" --apply); rc=$?
[ "$rc" != 0 ] && [ -L "$SANDBOX/.npm" ]; check "nothing is moved back while the drive is away" $? "$out"
mv "$SANDBOX/ssd-away" "$EXT"

section "shell settings"
run --doctor --apply --no-report > /dev/null
rc_text=$(cat "$SANDBOX/.zshrc" 2>/dev/null)
has "$rc_text" "npm_config_cache";        check "--link writes the cache settings to ~/.zshrc" $?
hasnt "$rc_text" "HOMEBREW_CACHE";        check "Homebrew's cache is never pointed at the drive" $?

section "room on the drive"
# Regression: the folder's size (bytes) was compared with the drive's free
# space in kilobytes, so any folder over 1/1024 of the free space was refused.
fixture
mkdir -p "$EXT"
npm_bytes=$(du -sk "$SANDBOX/.npm" | awk '{print $1 * 1024}')
out=$(MACSTORAGE_FREE_BYTES=$((npm_bytes * 2)) run --link "$EXT" --only "$SANDBOX/.npm" --apply); rc=$?
[ "$rc" = 0 ] && [ -L "$SANDBOX/.npm" ]; check "a folder that fits on the drive is moved" $? "$out"
run --unlink --only "$SANDBOX/.npm" --apply > /dev/null
out=$(MACSTORAGE_FREE_BYTES=$((npm_bytes / 2)) run --link "$EXT" --only "$SANDBOX/.npm" --apply); rc=$?
[ "$rc" != 0 ] && [ -d "$SANDBOX/.npm" ] && [ ! -L "$SANDBOX/.npm" ]; check "a folder too big for the drive is not moved" $? "$out"
has "$out" "not enough free space";       check "and the reason is given" $? "$out"
