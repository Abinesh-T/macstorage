# shellcheck shell=bash
section "external disks"
VOL="$SANDBOX/Volumes/Work"
ME=$(id -u)
volume_fixture(){
  fixture
  mkdir -p "$VOL/.Trashes/$ME" "$VOL/.pnpm-store/v3" "$VOL/Projects" "$VOL/Applications" "$VOL/devcache/pip"
  head -c 300000 /dev/urandom > "$VOL/.Trashes/$ME/old"
  head -c 400000 /dev/urandom > "$VOL/.pnpm-store/v3/pkg"
  head -c 200000 /dev/urandom > "$VOL/devcache/pip/wheel"
  echo "important" > "$VOL/Projects/work.txt"
}
run_vol(){ VOLUMES="$VOL" MACSTORAGE_APP_DIRS="$SANDBOX/Applications" run "$@"; }

volume_fixture
out=$(run --json)
has "$out" '"volumes":[]';              check "with no external disk the scan lists none" $?
hasnt "$out" ".pnpm-store";             check "an undeclared disk is never scanned" $?

out=$(run_vol --json)
has "$out" '"name":"Work"';             check "--json lists the external disk" $?
has "$out" "/.Trashes/$ME\"";           check "the disk's Trash is offered" $?
has "$out" '/.pnpm-store"';             check "the disk's pnpm store is offered" $?
hasnt "$out" "Projects";                check "nothing else on the disk is offered" $?
if command -v python3 >/dev/null; then
  printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null
  check "--json with an external disk still parses" $?
fi

# A cache relocated onto the disk has a path under $HOME but frees the disk.
rm -rf "$SANDBOX/.gradle"; mkdir -p "$VOL/devcache/gradle/caches"
head -c 500000 /dev/urandom > "$VOL/devcache/gradle/caches/dep"
ln -s "$VOL/devcache/gradle" "$SANDBOX/.gradle"
out=$(run_vol --json)
row=${out#*\"a\":\"$SANDBOX/.gradle/caches\"}; row=${row%%\}*}
has "$row" '/Volumes/Work"';            check "a relocated cache is attributed to the external disk" $? "$row"
row=${out#*\"a\":\"$SANDBOX/.npm/_cacache\"}; row=${row%%\}*}
has "$row" '"v":""';                    check "a cache on the internal disk is attributed to it" $? "$row"

out=$(run_vol --apply --no-report); rc=$?
[ "$rc" = 0 ];                          check "cleanup with an external disk succeeds" $? "$out"
[ ! -e "$VOL/.Trashes/$ME/old" ] && [ ! -e "$VOL/.pnpm-store/v3/pkg" ]; check "the disk's Trash and pnpm store are cleaned" $?
[ -f "$VOL/Projects/work.txt" ];        check "other files on the disk survive" $?
[ -f "$VOL/devcache/pip/wheel" ];       check "the --link caches are left alone when --link is not configured" $?

volume_fixture
mkdir -p "$SANDBOX/.config/macstorage"; echo "LINK_ROOT=$VOL" > "$SANDBOX/.config/macstorage/config"
run_vol --apply --no-report > /dev/null
[ ! -e "$VOL/devcache/pip/wheel" ];     check "caches --link pointed at the disk are cleaned" $?
[ -f "$VOL/Projects/work.txt" ];        check "other files on the --link disk survive" $?

volume_fixture
out=$(run_vol --only "$VOL/Projects" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$VOL/Projects/work.txt" ]; check "--only refuses a path on the disk that is not in the manifest" $?
out=$(run_vol --status --no-report)
has "$out" "external: Work";            check "--status shows the external disk" $?

section "uninstall an app on an external disk"
make_vol_app(){ # <dir> <name> <bundle id>
  mkdir -p "$1/$2.app/Contents"
  printf '<?xml version="1.0"?>\n<plist version="1.0"><dict>\n  <key>CFBundleIdentifier</key>\n  <string>%s</string>\n</dict></plist>\n' "$3" > "$1/$2.app/Contents/Info.plist"
  head -c 100000 /dev/urandom > "$1/$2.app/Contents/bin"
}
volume_fixture
make_vol_app "$VOL/Applications" Bar com.example.bar
mkdir -p "$SANDBOX/Library/Caches/com.example.bar"; echo c > "$SANDBOX/Library/Caches/com.example.bar/blob"
out=$(run_vol --apps)
has "$out" "$VOL/Applications/Bar.app"; check "--apps lists apps in the disk's Applications folder" $? "$out"
out=$(run_vol --uninstall "$VOL/Applications/Bar.app" --apply --no-report); rc=$?
[ "$rc" = 0 ] && [ ! -e "$VOL/Applications/Bar.app" ];   check "an app on the external disk is uninstalled" $? "$out"
[ -d "$VOL/.Trashes/$ME/Bar.app" ];                       check "it goes to that disk's Trash, not onto the internal disk" $?
[ ! -e "$SANDBOX/.Trash/Bar.app" ];                       check "nothing was copied into the home Trash" $?
[ -f "$SANDBOX/.Trash/com.example.bar/blob" ];            check "its ~/Library data goes to the home Trash" $?

# The same app installed twice shares one set of files in ~/Library.
volume_fixture
make_vol_app "$VOL/Applications" Bar com.example.bar
make_vol_app "$SANDBOX/Applications" Bar com.example.bar
mkdir -p "$SANDBOX/Library/Caches/com.example.bar"; echo c > "$SANDBOX/Library/Caches/com.example.bar/blob"
out=$(run_vol --uninstall "$VOL/Applications/Bar.app" --json)
has "$out" "\"twin\":\"$SANDBOX/Applications/Bar.app\""; check "the plan names the other installed copy" $? "$out"
app_bytes=${out#*\"s\":}; app_bytes=${app_bytes%%,*}
total=${out##*\"total\":}; total=${total%%,*}
[ "$total" = "$app_bytes" ];                              check "the plan's total leaves the shared data out" $? "total=$total app=$app_bytes"
run_vol --uninstall "$VOL/Applications/Bar.app" --apply --no-report > /dev/null
[ ! -e "$VOL/Applications/Bar.app" ] && [ -d "$SANDBOX/Applications/Bar.app" ]; check "only the chosen copy is removed" $?
[ -f "$SANDBOX/Library/Caches/com.example.bar/blob" ];    check "the data the other copy uses survives" $?

section "--drives"
out=$(run --drives --json)
[ "$out" = '{"drives":[]}' ];             check "--drives --json lists no drive when none is plugged in" $? "$out"
mkdir -p "$SANDBOX/Vol/Work"
out=$(VOLUMES="$SANDBOX/Vol/Work" run --drives --json)
has "$out" '"name":"Work"';           check "and lists one that is" $? "$out"
out=$(run --drives)
has "$out" "none plugged in";             check "--drives says when there is none" $? "$out"
