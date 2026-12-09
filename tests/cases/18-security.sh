# shellcheck shell=bash
#===============================================================================
# Regression tests for the 2026-12 security review (security/findings/SEC-*.md).
# Each block reproduces one finding against the sandbox; before the fix it
# deleted, ran or leaked what the check says it must not.
#===============================================================================
old(){ touch -t 202001010000 "$@"; }
WORK="$SANDBOX/work"                      # where a run is started from

section "security: a line break in a file name (SEC-01)"
fixture; mkdir -p "$SANDBOX/Library/Logs" "$WORK/Documents"; echo "mine" > "$WORK/Documents/thesis.txt"
: > "$SANDBOX/Library/Logs/"$'crash\nDocuments'
out=$(cd "$WORK" && run --junk --apply)
[ -f "$WORK/Documents/thesis.txt" ]; check "a crafted log name cannot delete a folder next to the run" $? "$out"
[ -f "$SANDBOX/Documents/thesis.txt" ]; check "nor the home folder's own Documents" $?

fixture; TMPD="$SANDBOX/tmpd"; mkdir -p "$TMPD" "$WORK/.ssh"; echo key > "$WORK/.ssh/id"
ln "$WORK/.ssh/id" "$TMPD/"$'cache\n.ssh'      # a hard link keeps the owner, as another account's would
old "$WORK/.ssh/id" "$WORK/.ssh" "$TMPD/"$'cache\n.ssh'
out=$(cd "$WORK" && TMP_DIRS="$TMPD" run --apply)
[ -f "$WORK/.ssh/id" ]; check "a crafted temp-file name cannot delete .ssh" $? "$out"

fixture; BIN="$SANDBOX/bin"; mkdir -p "$BIN" "$WORK/Documents"; echo "mine" > "$WORK/Documents/thesis.txt"
ln -s "$SANDBOX/gone" "$BIN/"$'x\nDocuments'
out=$(cd "$WORK" && BIN_DIRS="$BIN" run --junk --apply)
[ -f "$WORK/Documents/thesis.txt" ]; check "a crafted dangling link name cannot delete a folder" $? "$out"

section "security: drive names are data, not code (SEC-02)"
fixture; mkdir -p "$WORK"
EVIL="$WORK/"'Backup$(touch PWNED)'; mkdir -p "$EVIL"
out=$(cd "$WORK" && run --link "$EVIL" --only "$SANDBOX/.npm" --apply)
[ -L "$SANDBOX/.npm" ]; check "a folder moves to a drive whose name holds \$(…)" $? "$out"
out=$(cd "$WORK" && run --links --json; cd "$WORK" && run --drives)
[ ! -e "$WORK/PWNED" ]; check "later runs do not run the drive name" $? "$out"
has "$(cd "$WORK" && run --links --json)" "\"target\":\"$EVIL\""; check "the drive is remembered exactly" $?

out=$(cd "$WORK" && run --link "$EVIL" --apply)
if command -v zsh >/dev/null; then
  # shellcheck disable=SC2016  # expanded by zsh, not here
  got=$(cd "$WORK" && zsh -f -c 'source "$1"; printf %s "$npm_config_cache"' zsh "$SANDBOX/.zshrc" 2>&1)
  [ ! -e "$WORK/PWNED" ] && [ "$got" = "$EVIL/devcache/npm" ]
  check "$TILDE/.zshrc exports the exact path and runs nothing" $? "$got"
fi
has "$(cat "$SYSTEM_CALLS")" "defaults write com.google.Chrome DiskCacheDir"
check "the Chrome setting went to the test stand-in (SEC-06)" $?
real_chrome=$(/usr/bin/defaults read com.google.Chrome DiskCacheDir 2>/dev/null)
[ "$real_chrome" = "$REAL_CHROME_CACHE" ]; check "the real Chrome settings were not touched (SEC-06)" $? "$real_chrome"

fixture
SPACE="$SANDBOX/My Passport"; mkdir -p "$SPACE"
run --link "$SPACE" --only "$SANDBOX/.gradle" --apply > /dev/null
out=$(run --links --json)
has "$out" "\"target\":\"$SPACE\""; check "a drive name with a space is remembered" $? "$out"
out=$(run --unlink --only "$SANDBOX/.gradle" --apply); rc=$?
[ "$rc" = 0 ] && [ ! -L "$SANDBOX/.gradle" ] && [ -f "$SANDBOX/.gradle/caches/dep" ]
check "--unlink brings a folder back from a drive with a space in its name" $? "$out"

section "security: links to folders macstorage did not make (SEC-03)"
fixture
rm -rf "$SANDBOX/Library/Caches/Yarn"; ln -s "$SANDBOX/Documents" "$SANDBOX/Library/Caches/Yarn"
out=$(run --apply)
[ -f "$SANDBOX/Documents/thesis.txt" ]; check "a cache path linked to Documents does not empty Documents" $? "$out"
has "$out" "left alone"; check "the run says it left the link alone" $? "$out"

fixture; mkdir -p "$WORK/yarn-v6" "$SANDBOX/Library/Caches/yarn-v6"
echo "mine" > "$WORK/yarn-v6/project-file"; echo "cache" > "$SANDBOX/Library/Caches/yarn-v6/pkg"
rm -rf "$SANDBOX/Library/Caches/Yarn"; ln -s yarn-v6 "$SANDBOX/Library/Caches/Yarn"
out=$(cd "$WORK" && run --apply)
[ -f "$WORK/yarn-v6/project-file" ]; check "a relative cache link is not read from where the run started" $? "$out"

fixture; EXT="$SANDBOX/ssd"; mkdir -p "$EXT"
run --link "$EXT" --only "$SANDBOX/.npm" --apply > /dev/null
rm -rf "$SANDBOX/.gradle"; ln -s "$SANDBOX/Pictures" "$SANDBOX/.gradle"
out=$(run --unlink --only "$SANDBOX/.gradle" --apply)
[ -f "$SANDBOX/Pictures/holiday.jpg" ] && [ -L "$SANDBOX/.gradle" ]
check "--unlink leaves a hand-made link elsewhere alone" $? "$out"

section "security: suggested commands are safe to paste (SEC-04)"
fixture; mkdir -p "$SANDBOX/Downloads" "$WORK"
for f in 'invoice$(touch PWNED).dmg' 'a`touch PWNED`b.dmg' "it's.dmg"; do
  echo x > "$SANDBOX/Downloads/$f"; old "$SANDBOX/Downloads/$f"
done
echo x > "$SANDBOX/Downloads/"$'esc\033[2Kname.dmg'; old "$SANDBOX/Downloads/"$'esc\033[2Kname.dmg'
out=$(run --find)
case "$out" in *$'\033'*) false ;; *) true ;; esac; check "--find prints no escape sequence from a name" $?
cmds=$(printf '%s\n' "$out" | sed -n "s#^ *\(rm .*/Downloads/.*\)\$#\1#p")
while IFS= read -r c; do [ -n "$c" ] && (cd "$WORK" && bash -c "$c" 2>/dev/null); done <<CMDS
$cmds
CMDS
[ ! -e "$WORK/PWNED" ] && [ ! -e "$SANDBOX/PWNED" ]; check "pasting the suggestions runs nothing" $? "$cmds"
[ ! -e "$SANDBOX/Downloads/"'invoice$(touch PWNED).dmg' ] && [ ! -e "$SANDBOX/Downloads/"'a`touch PWNED`b.dmg' ] &&
  [ ! -e "$SANDBOX/Downloads/it's.dmg" ]
check "and each one removes exactly its file" $? "$cmds"

section "security: Python environments (SEC-07, SEC-08)"
fixture
plain_venv(){ # <dir>
  mkdir -p "$1/bin" "$1/lib/python3.11/site-packages/requests-2.32.3.dist-info"
  printf 'home = /nowhere/bin\nversion = 3.11.7\n' > "$1/pyvenv.cfg"; ln -s /usr/bin/true "$1/bin/python"
  printf 'Name: requests\nVersion: 2.32.3\n' > "$1/lib/python3.11/site-packages/requests-2.32.3.dist-info/METADATA"
}
VENV="$SANDBOX/Documents/proj (v2)/.venv"; plain_venv "$VENV"

( exec -a "$VENV/bin/python app.py $PROC_TAG" sleep 30 ) & runner=$!
sleep 1
out=$(run --venvs --json)
row=${out#*\"p\":\"$VENV\"}; row=${row%%\}*}
has "$row" '"busy":true'; check "a program running from a folder named with ( ) is seen" $? "$row"
out=$(run --venvs --remove --only "$VENV" --apply)
[ -f "$VENV/pyvenv.cfg" ]; check "--remove refuses while it runs" $? "$out"
kill "$runner" 2>/dev/null; wait "$runner" 2>/dev/null

VENV8="$SANDBOX/Documents/shop/.venv"; plain_venv "$VENV8"; SP="$VENV8/lib/python3.11/site-packages"
mkdir -p "$SP/evil-1.dist-info" "$SP/spaced-1.dist-info"
printf 'Name: --index-url=https://attacker.example/simple\nVersion: 1\n' > "$SP/evil-1.dist-info/METADATA"
printf 'Name: bad name\nVersion: 1\n' > "$SP/spaced-1.dist-info/METADATA"
out=$(run --venvs --rebuild --only "$VENV8")
reqs=$(cat "$SANDBOX"/.config/macstorage/venvs/*.txt 2>/dev/null)
hasnt "$reqs" "index-url" && hasnt "$reqs" "bad name"; check "package metadata cannot become pip options" $? "$reqs"
has "$reqs" "requests==2.32.3"; check "ordinary packages are still listed" $? "$reqs"

section "security: smaller issues (SEC-10)"
fixture; mkdir -p "$SANDBOX/.config/macstorage" "$WORK"; chmod 755 "$SANDBOX/.config/macstorage"
echo keep > "$WORK/y.txt"
for i in 01 02 03 04 05 06 07 08 09 10 11; do : > "$SANDBOX/.config/macstorage/report-20200101-0000$i.txt"; done
: > "$SANDBOX/.config/macstorage/report-20190101-000000 y.txt"
old "$SANDBOX/.config/macstorage/report-20190101-000000 y.txt"   # the oldest, so it is pruned
(cd "$WORK" && run --junk > /dev/null)
[ "$(stat -f %Lp "$SANDBOX/.config/macstorage")" = 700 ]; check "the reports folder is private to the account" $?
[ -f "$WORK/y.txt" ]; check "pruning old reports cannot delete a file named after part of one" $?
n=$(find "$SANDBOX/.config/macstorage" -name 'report-*.txt' | wc -l | tr -d ' ')
[ "$n" = 10 ]; check "ten reports are kept" $? "$n"

fixture; mkdir -p "$SANDBOX/Library/Logs/macstorage"
printf 'freed\n==== 2026-01-01 00:00:00 | app | ok | 1s\n$ macstorage --forged\n' > "$SANDBOX/run.out"
# shellcheck disable=SC2034  # RUN_CMD is read by log_write
( HOME="$SANDBOX"; . "$ROOT/src/core.sh"; . "$ROOT/src/log.sh"; RUN_CMD="macstorage --apply"; log_write 0 1 "$SANDBOX/run.out" )
out=$(run --log --json)
hasnt "$out" '"command":"macstorage --forged"'; check "a run's output cannot add a fake activity log entry" $? "$out"

fixture; APPS18="$SANDBOX/Applications"; mkdir -p "$APPS18/..app/Contents"
printf '<?xml version="1.0"?>\n<plist version="1.0"><dict>\n  <key>CFBundleIdentifier</key>\n  <string>com.example.dots</string>\n</dict></plist>\n' \
  > "$APPS18/..app/Contents/Info.plist"
mkdir -p "$SANDBOX/Library/Caches/keep-me"; echo x > "$SANDBOX/Library/Caches/keep-me/blob"
out=$(MACSTORAGE_APP_DIRS="$APPS18" run --uninstall "$APPS18/..app" --apply)
[ -f "$SANDBOX/Library/Caches/keep-me/blob" ] && has "$out" "name cannot be used"
check "an app named \"..app\" is refused, not matched to all of Caches" $? "$out"
