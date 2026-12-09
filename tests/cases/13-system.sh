# shellcheck shell=bash
section "system data: stale caches and temp files"
TMPD="$SANDBOX/tmpdir"
old(){ touch -t 202001010000 "$@"; }
system_fixture(){
  fixture
  mkdir -p "$TMPD/stale-job" "$TMPD/live-job" "$TMPD/com.apple.thing" \
           "$SANDBOX/Library/Caches/oldtool/sub" "$SANDBOX/Library/Caches/newtool" "$SANDBOX/Library/Caches/mixed/sub"
  head -c 300000 /dev/urandom > "$TMPD/stale-job/data";       old "$TMPD/stale-job/data" "$TMPD/stale-job"
  head -c 300000 /dev/urandom > "$TMPD/live-job/data"
  head -c 300000 /dev/urandom > "$TMPD/com.apple.thing/data";  old "$TMPD/com.apple.thing/data" "$TMPD/com.apple.thing"
  head -c 300000 /dev/urandom > "$TMPD/stale-file";            old "$TMPD/stale-file"
  head -c 400000 /dev/urandom > "$SANDBOX/Library/Caches/oldtool/sub/blob"
  old "$SANDBOX/Library/Caches/oldtool/sub/blob" "$SANDBOX/Library/Caches/oldtool/sub" "$SANDBOX/Library/Caches/oldtool"
  head -c 400000 /dev/urandom > "$SANDBOX/Library/Caches/newtool/blob"
  # An old folder with one fresh file deep inside is in use, not stale.
  head -c 400000 /dev/urandom > "$SANDBOX/Library/Caches/mixed/old";      old "$SANDBOX/Library/Caches/mixed/old"
  head -c 1000 /dev/urandom   > "$SANDBOX/Library/Caches/mixed/sub/fresh"; old "$SANDBOX/Library/Caches/mixed"
  old "$SANDBOX/Library/Caches/Yarn/pkg" "$SANDBOX/Library/Caches/Yarn"   # owned by its own manifest row
}
run_sys(){ TMP_DIRS="$TMPD" run "$@"; }

system_fixture
out=$(run_sys --json)
has "$out" "\"a\":\"$TMPD\"";                   check "the temp folder is offered as an age rule" $?
has "$out" "\"a\":\"$SANDBOX/Library/Caches\""; check "the caches folder is offered as an age rule" $?
row=${out#*\"a\":\"$TMPD\"}; row=${row#*\"s\":}; row=${row%%,*}
[ "$row" -ge 500000 ] && [ "$row" -lt 900000 ]; check "the rule counts only stale entries, and not Apple's" $? "bytes=$row"

out=$(run_sys --apply --no-report); rc=$?
[ "$rc" = 0 ];                                             check "cleanup with age rules succeeds" $? "$out"
[ ! -e "$TMPD/stale-job" ] && [ ! -e "$TMPD/stale-file" ]; check "stale temp entries are removed" $?
[ -f "$TMPD/live-job/data" ];                              check "a temp entry written recently survives" $?
[ -f "$TMPD/com.apple.thing/data" ];                       check "Apple's temp entries are left alone" $?
[ -d "$TMPD" ];                                            check "the temp folder itself survives" $?
[ ! -e "$SANDBOX/Library/Caches/oldtool" ];                check "a cache untouched for a month is removed" $?
[ -f "$SANDBOX/Library/Caches/newtool/blob" ];             check "a cache written recently survives" $?
[ -f "$SANDBOX/Library/Caches/mixed/old" ];                check "a cache with one fresh file inside survives whole" $?
[ -d "$SANDBOX/Library/Caches" ];                          check "the caches folder itself survives" $?

system_fixture
run_sys --junk --apply --no-report > /dev/null
[ -e "$TMPD/stale-job" ] && [ -e "$SANDBOX/Library/Caches/oldtool" ]; check "the junk level does not apply age rules" $?
run_sys --only "$TMPD" --apply --no-report > /dev/null
[ ! -e "$TMPD/stale-job" ] && [ -f "$TMPD/live-job/data" ];           check "--only on an age rule removes stale entries only" $?
out=$(run_sys --only "$TMPD/live-job" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$TMPD/live-job/data" ];                       check "--only refuses an entry inside the rule's folder" $?

section "leftover state of apps that are no longer installed"
orphan_fixture(){
  uninstall_fixture
  mkdir -p "$LIB/Saved Application State/com.gone.app.savedState" "$LIB/Saved Application State/com.example.helper.savedState" \
           "$LIB/Saved Application State/com.fresh.app.savedState" "$LIB/Saved Application State/com.apple.Thing.savedState" \
           "$LIB/Application Support/com.gone.app" "$LIB/HTTPStorages/notanid"
  for d in com.gone.app com.example.helper com.apple.Thing; do
    echo x > "$LIB/Saved Application State/$d.savedState/w"
    old "$LIB/Saved Application State/$d.savedState/w" "$LIB/Saved Application State/$d.savedState"
  done
  echo x > "$LIB/Saved Application State/com.fresh.app.savedState/w"
  echo x > "$LIB/Application Support/com.gone.app/settings"; old "$LIB/Application Support/com.gone.app/settings" "$LIB/Application Support/com.gone.app"
  echo x > "$LIB/HTTPStorages/notanid/w"; old "$LIB/HTTPStorages/notanid/w" "$LIB/HTTPStorages/notanid"
}
orphan_fixture
out=$(run_apps --deep --no-report)
has "$out" "com.gone.app.savedState";        check "state of an app that is gone and idle is offered at deep" $? "$out"
hasnt "$out" "com.example.helper.savedState"; check "state from the vendor of an installed app is kept" $?
hasnt "$out" "com.fresh.app.savedState";     check "state written recently is kept" $?
hasnt "$out" "com.apple.Thing";              check "Apple's state is kept" $?
hasnt "$out" "notanid";                      check "a folder not named like an identifier is kept" $?
out=$(run_apps --no-report)
hasnt "$out" "com.gone.app.savedState";      check "leftover state is not offered below deep" $?
run_apps --deep --apply --no-report > /dev/null
[ ! -e "$LIB/Saved Application State/com.gone.app.savedState" ]; check "deep removes the leftover state" $?
[ -f "$LIB/Application Support/com.gone.app/settings" ];         check "a removed app's settings are never deleted automatically" $?
out=$(run_apps --find --no-report)
has "$out" "Application Support/com.gone.app"; check "--find lists a removed app's settings for review" $?

section "name rules and system files"
WS="$SANDBOX/Library/Application Support/Code/User/workspaceStorage"
fixture
mkdir -p "$WS/abc" "$WS/def"
head -c 200000 /dev/urandom > "$WS/abc/state.vscdb.backup"
head -c 200000 /dev/urandom > "$WS/def/state.vscdb.backup"
echo live > "$WS/abc/state.vscdb"; echo live > "$WS/abc/workspace.json"
run --junk --apply --no-report > /dev/null
[ ! -e "$WS/abc/state.vscdb.backup" ] && [ ! -e "$WS/def/state.vscdb.backup" ]; check "editor state backups are removed" $?
[ -f "$WS/abc/state.vscdb" ] && [ -f "$WS/abc/workspace.json" ];                 check "the live workspace state beside them survives" $?

before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
out=$(run --system --json)
case "$out" in '{"tasks":['*']}') true ;; *) false ;; esac; check "--system --json prints the task list" $? "$out"
out=$(run --system --no-report)
has "$out" "dry run";                 check "--system without --apply is a dry run" $?
out=$(run --system --only bogus --apply --no-report); rc=$?
[ "$rc" != 0 ] && has "$out" "not a system task"; check "--system refuses a task that is not in its list" $? "$out"
out=$(run --system --only /private/var/log --apply --no-report); rc=$?
[ "$rc" != 0 ];                       check "--system refuses a path in place of a task" $?
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ];             check "--system changed nothing in the home folder" $?
out=$(run --deep --apply --no-report)
hasnt "$out" "SYSTEM FILES";          check "no cleanup level runs the system tasks" $?
grep -q 'sudo ' "$ROOT/src/commands/admin.sh"; [ $? != 0 ]; check "the admin module never calls sudo itself" $?

section "commands that point at nothing"
BIN="$SANDBOX/bin"
links_fixture(){
  fixture
  mkdir -p "$BIN"
  echo tool > "$SANDBOX/realtool"
  ln -s "$SANDBOX/realtool" "$BIN/good"
  ln -s "$SANDBOX/gone/tool" "$BIN/dead"
  ln -s "/Volumes/__macstorage_no_such_disk__/bin/tool" "$BIN/unplugged"
  echo script > "$BIN/plainfile"
}
run_links(){ BIN_DIRS="$BIN" run "$@"; }

links_fixture
out=$(run_links --json)
row=${out#*\"a\":\"$BIN\"}; row=${row%%\}*}
has "$row" '"l":1';                    check "a folder with a dead command is offered at the junk level" $? "$row"
has "$row" "1 commands that point";    check "the row says how many links it found" $? "$row"
out=$(run_links --find --no-report)
has "$out" "$BIN/dead" || has "$out" "$TILDE/bin/dead"; check "--find lists the dead command" $? "$out"
hasnt "$out" "bin/good";               check "--find does not list a working command" $?
hasnt "$out" "bin/unplugged";          check "a link to a disk that is not plugged in is not called dead" $?

out=$(run_links --junk --apply --no-report); rc=$?
[ "$rc" = 0 ] && [ ! -L "$BIN/dead" ]; check "the dead command is removed" $? "$out"
[ -L "$BIN/good" ] && [ -f "$SANDBOX/realtool" ]; check "a working command and its target survive" $?
[ -L "$BIN/unplugged" ];               check "a link to an unplugged disk survives" $?
[ -f "$BIN/plainfile" ] && [ -d "$BIN" ]; check "ordinary files and the folder itself survive" $?

links_fixture; rm "$BIN/dead"
out=$(run_links --json)
hasnt "$out" "\"a\":\"$BIN\"";         check "a folder with no dead commands is not listed" $?

section "old backup copies"
ago(){ date -v-"$1"d +%Y%m%d%H%M 2>/dev/null || date -d "$1 days ago" +%Y%m%d%H%M; }
bak_fixture(){
  uninstall_fixture                       # Foo.app is installed; nothing called Gonetool is
  mkdir -p "$LIB/Application Support/Foo/deep/er" "$LIB/Application Support/Gonetool" "$SANDBOX/Documents"
  head -c 100000 /dev/urandom > "$LIB/Application Support/Foo/deep/er/db.bak";      touch -t "$(ago 200)" "$LIB/Application Support/Foo/deep/er/db.bak"
  head -c 100000 /dev/urandom > "$LIB/Application Support/Foo/recent.bak";          touch -t "$(ago 45)"  "$LIB/Application Support/Foo/recent.bak"
  head -c 100000 /dev/urandom > "$LIB/Application Support/Foo/today.old"
  head -c 100000 /dev/urandom > "$LIB/Application Support/Foo/data.sqlite";         touch -t "$(ago 200)" "$LIB/Application Support/Foo/data.sqlite"
  head -c 100000 /dev/urandom > "$LIB/Application Support/Gonetool/prefs.backup";   touch -t "$(ago 45)"  "$LIB/Application Support/Gonetool/prefs.backup"
  head -c 100000 /dev/urandom > "$LIB/Application Support/Gonetool/new.bak"
  echo keep > "$LIB/Application Support/Gonetool/settings.json";                    touch -t "$(ago 200)" "$LIB/Application Support/Gonetool/settings.json"
  head -c 100000 /dev/urandom > "$SANDBOX/Documents/thesis.bak";                    touch -t "$(ago 400)" "$SANDBOX/Documents/thesis.bak"
}
bak_fixture
out=$(run_apps --json)
row=${out#*\"a\":\"$LIB/Application Support/Foo\"}; row=${row%%\}*}
has "$row" '"l":3';                check "old backup copies are offered at the deep level only" $? "$row"
has "$row" "1 files";              check "an installed app's folder counts only copies older than 90 days" $? "$row"
row=${out#*\"a\":\"$LIB/Application Support/Gonetool\"}; row=${row%%\}*}
has "$row" "no installed app";     check "a folder no installed app uses is marked as such" $? "$row"

run_apps --apply --no-report > /dev/null
[ -f "$LIB/Application Support/Foo/deep/er/db.bak" ];  check "the safe level leaves backup copies alone" $?
run_apps --deep --apply --no-report > /dev/null
[ ! -e "$LIB/Application Support/Foo/deep/er/db.bak" ];        check "deep removes a backup copy untouched for 90+ days" $?
[ -f "$LIB/Application Support/Foo/recent.bak" ];              check "an installed app's 45-day-old copy survives" $?
[ -f "$LIB/Application Support/Foo/today.old" ];               check "a fresh backup copy survives" $?
[ -f "$LIB/Application Support/Foo/data.sqlite" ];             check "old files that are not backup copies survive" $?
[ ! -e "$LIB/Application Support/Gonetool/prefs.backup" ];     check "a removed app's copy goes after 30 days" $?
[ -f "$LIB/Application Support/Gonetool/new.bak" ];            check "a removed app's fresh copy survives" $?
[ -f "$LIB/Application Support/Gonetool/settings.json" ];      check "a removed app's settings survive" $?
[ -f "$SANDBOX/Documents/thesis.bak" ];                        check "a .bak in Documents is never touched" $?
[ -d "$LIB/Application Support/Foo/deep/er" ];                 check "the folders that held the copies survive" $?

section "backup copies everywhere else: listed, never removed automatically"
WIDE="$SANDBOX/Projects"
wide_fixture(){
  bak_fixture
  mkdir -p "$WIDE/app/node_modules/pkg" "$WIDE/app/.git" "$WIDE/small"
  head -c 2000000 /dev/urandom > "$WIDE/app/dump.sql.bak";            touch -t "$(ago 200)" "$WIDE/app/dump.sql.bak"
  head -c 3000000 /dev/urandom > "$WIDE/app/bigger.old";              touch -t "$(ago 200)" "$WIDE/app/bigger.old"
  head -c 2000000 /dev/urandom > "$WIDE/app/recent.bak";              touch -t "$(ago 20)"  "$WIDE/app/recent.bak"
  head -c 2000000 /dev/urandom > "$WIDE/app/node_modules/pkg/x.bak";  touch -t "$(ago 200)" "$WIDE/app/node_modules/pkg/x.bak"
  head -c 2000000 /dev/urandom > "$WIDE/app/.git/y.orig";             touch -t "$(ago 200)" "$WIDE/app/.git/y.orig"
  head -c 2000    /dev/urandom > "$WIDE/small/tiny.bak";              touch -t "$(ago 200)" "$WIDE/small/tiny.bak"
  head -c 2000000 /dev/urandom > "$WIDE/app/report.pdf";              touch -t "$(ago 200)" "$WIDE/app/report.pdf"
}
run_wide(){ BAK_ROOTS="$WIDE" run_apps "$@"; }

wide_fixture
out=$(run_wide --json)
row=${out#*\"a\":\"$WIDE/app/dump.sql.bak\"}; row=${row%%\}*}
has "$out" "\"a\":\"$WIDE/app/dump.sql.bak\"" && has "$row" '"l":4'; check "a large old backup copy elsewhere is listed at the review level" $? "$row"
hasnt "$out" "recent.bak\"";      check "a copy newer than 90 days is not listed" $?
hasnt "$out" "node_modules";      check "copies inside node_modules are not listed" $?
hasnt "$out" "y.orig";            check "copies inside .git are not listed" $?
hasnt "$out" "tiny.bak";          check "copies under 1 MB are not listed" $?
hasnt "$out" "report.pdf";        check "a file that is not a backup copy is not listed" $?
first=${out%%dump.sql.bak*}; has "$first" "bigger.old"; check "the largest copy is listed first" $?
n=$(ls "$SANDBOX/.config/macstorage" 2>/dev/null | wc -l | tr -d ' ')
[ "$n" = 0 ];                     check "with the cache off, a scan writes nothing" $?

run_wide --max --yes --apply --no-report > /dev/null
[ -f "$WIDE/app/dump.sql.bak" ] && [ -f "$WIDE/app/bigger.old" ]; check "no cleanup level, not even --max, removes them" $?
out=$(run_wide --only "$WIDE/app/dump.sql.bak" --apply --no-report); rc=$?
[ "$rc" = 0 ] && [ ! -e "$WIDE/app/dump.sql.bak" ];  check "one picked by hand is removed" $? "$out"
[ -f "$WIDE/app/bigger.old" ];                       check "the ones not picked survive" $?
out=$(run_wide --only "$WIDE/app/recent.bak" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$WIDE/app/recent.bak" ];     check "a copy that was not listed cannot be picked" $?
out=$(run_wide --only "$WIDE/app/report.pdf" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$WIDE/app/report.pdf" ];     check "an ordinary file cannot be picked" $?

wide_fixture
out=$(MACSTORAGE_BAK_CACHE_MIN=15 BAK_ROOTS="$WIDE" MACSTORAGE_APP_DIRS="$APPS" HOME="$SANDBOX" MACSTORAGE_VOLUMES="" MACSTORAGE_NO_FINDER=1 MACSTORAGE_NO_ADMIN=1 MACSTORAGE_BIN_DIRS="" MACSTORAGE_TMP_DIRS="" MACSTORAGE_BAK_ROOTS="$WIDE" bash "$SCRIPT" --json 2>&1)
[ -f "$SANDBOX/.config/macstorage/backup-scan.tsv" ]; check "the search result is cached in the config folder" $?
has "$out" "dump.sql.bak";                            check "a cached scan still lists the copies" $?
