# shellcheck shell=bash
section "uninstall an app"
APPS="$SANDBOX/Applications"
LIB="$SANDBOX/Library"
make_app(){ # <name> <bundle id>
  mkdir -p "$APPS/$1.app/Contents/MacOS"
  printf '<?xml version="1.0"?>\n<plist version="1.0"><dict>\n  <key>CFBundleName</key>\n  <string>%s</string>\n  <key>CFBundleIdentifier</key>\n  <string>%s</string>\n</dict></plist>\n' "$1" "$2" \
    > "$APPS/$1.app/Contents/Info.plist"
  head -c 200000 /dev/urandom > "$APPS/$1.app/Contents/MacOS/$1"
}
uninstall_fixture(){
  fixture
  make_app Foo com.example.foo
  make_app Notes com.apple.Notes
  mkdir -p "$LIB/Application Support/Foo" "$LIB/Caches/com.example.foo" "$LIB/Preferences" \
           "$LIB/Application Support/Foobar" "$SANDBOX/Elsewhere/Bar.app/Contents"
  echo data  > "$LIB/Application Support/Foo/settings.json"
  echo cache > "$LIB/Caches/com.example.foo/blob"
  echo prefs > "$LIB/Preferences/com.example.foo.plist"
  echo other > "$LIB/Application Support/Foobar/keep"          # a different app with a similar name
  echo other > "$LIB/Preferences/com.example.foobar.plist"     # and a similar identifier
}
run_apps(){ MACSTORAGE_APP_DIRS="$APPS" run "$@"; }

uninstall_fixture
out=$(run_apps --apps)
has   "$out" "Foo.app";   check "--apps lists an installed app" $?
hasnt "$out" "Notes.app"; check "--apps leaves out Apple's own apps" $?
out=$(run_apps --apps --json)
has "$out" '"id":"com.example.foo"'; check "--apps --json carries the bundle identifier" $?

before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
out=$(run_apps --uninstall "$APPS/Foo.app" --no-report)
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ];                       check "--uninstall without --apply removes nothing" $?
has "$out" "Application Support/Foo";           check "the dry run lists data found by app name" $?
has "$out" "Preferences/com.example.foo.plist"; check "the dry run lists data found by bundle identifier" $?
hasnt "$out" "Foobar";                          check "a similarly named app's data is not listed" $?
out=$(run_apps --uninstall "$APPS/Foo.app" --json)
has "$out" '"kind":"app"'; check "--uninstall --json prints the plan" $?
[ -d "$APPS/Foo.app" ];    check "--uninstall --json never acts" $?

out=$(run_apps --uninstall "$APPS/Foo.app" --apply --no-report); rc=$?
[ "$rc" = 0 ];                                           check "--uninstall --apply succeeds" $? "$out"
[ ! -e "$APPS/Foo.app" ];                                check "the app is gone from Applications" $?
[ ! -e "$LIB/Application Support/Foo" ] && [ ! -e "$LIB/Caches/com.example.foo" ] && [ ! -e "$LIB/Preferences/com.example.foo.plist" ]
check "its left-behind files are gone from ~/Library" $?
[ -d "$SANDBOX/.Trash/Foo.app" ];                        check "the app is in the Trash, not deleted" $?
[ -f "$SANDBOX/.Trash/Foo/settings.json" ];              check "its data is in the Trash, not deleted" $?
[ -f "$LIB/Application Support/Foobar/keep" ];           check "a similarly named app's data survives" $?
[ -f "$LIB/Preferences/com.example.foobar.plist" ];      check "a similar bundle identifier's data survives" $?
[ -f "$SANDBOX/Documents/thesis.txt" ];                  check "Documents survive an uninstall" $?

uninstall_fixture
out=$(run_apps --uninstall "$APPS/Notes.app" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -d "$APPS/Notes.app" ];  check "an Apple app is refused" $? "$out"
out=$(run_apps --uninstall "$SANDBOX/Elsewhere/Bar.app" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -d "$SANDBOX/Elsewhere/Bar.app" ]; check "an app outside the Applications folders is refused" $?
out=$(run_apps --uninstall "$SANDBOX/Documents" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$SANDBOX/Documents/thesis.txt" ]; check "a folder that is not an app is refused" $?

# A running app must be left completely alone.
printf '#!/bin/sh\nsleep 30\n' > "$APPS/Foo.app/Contents/MacOS/Foo"; chmod +x "$APPS/Foo.app/Contents/MacOS/Foo"
"$APPS/Foo.app/Contents/MacOS/Foo" & foo_pid=$!
out=$(run_apps --uninstall "$APPS/Foo.app" --apply --no-report); rc=$?
kill "$foo_pid" 2>/dev/null; wait "$foo_pid" 2>/dev/null
[ "$rc" != 0 ] && has "$out" "is running";      check "a running app is refused" $? "$out"
[ -d "$APPS/Foo.app" ] && [ -f "$LIB/Application Support/Foo/settings.json" ]
check "a running app and its data are untouched" $?

# The cleanup levels must never uninstall anything.
uninstall_fixture; run_apps --deep --apply --no-report > /dev/null
[ -d "$APPS/Foo.app" ] && [ -f "$LIB/Application Support/Foo/settings.json" ]
check "--deep --apply uninstalls nothing" $?

# Regression: du exits non-zero on an unreadable folder yet still prints a
# total, and size_of used to answer with two lines ("<bytes>\n0").
uninstall_fixture
mkdir -p "$LIB/Caches/com.example.foo/locked"; chmod 000 "$LIB/Caches/com.example.foo/locked"
out=$(run_apps --uninstall "$APPS/Foo.app" --json); rc=$?
chmod 700 "$LIB/Caches/com.example.foo/locked"
[ "$rc" = 0 ];                  check "an unreadable folder in the app's data does not break the plan" $? "$out"
hasnt "$out" "syntax error";    check "sizes stay a single number when du reports an error" $?
has "$out" '"total":';          check "the plan still carries a total" $?

# Regression: a sandboxed app's container links to the user's own folders. The
# plan must not count them, and the uninstall must leave them where they are.
uninstall_fixture
mkdir -p "$LIB/Containers/com.example.foo/Data"
ln -s "$SANDBOX/Library/Developer/Xcode/DerivedData" "$LIB/Containers/com.example.foo/Data/Desktop"
out=$(run_apps --uninstall "$APPS/Foo.app" --json)
total=${out##*\"total\":}; total=${total%%[,\}]*}
[ "$total" -lt 1000000 ]; check "linked folders are not counted in the plan's size" $? "total=$total"
run_apps --uninstall "$APPS/Foo.app" --apply --no-report >/dev/null
[ -f "$SANDBOX/Library/Developer/Xcode/DerivedData/build" ]; check "a folder the container links to survives the uninstall" $?

# Regression: an app the user cannot move (root-owned in real life) must fail
# cleanly, say so, and leave its data where it is.
uninstall_fixture
chmod 555 "$APPS"
out=$(run_apps --uninstall "$APPS/Foo.app" --apply --no-report); rc=$?
chmod 755 "$APPS"
[ "$rc" != 0 ] && [ -d "$APPS/Foo.app" ];        check "an app that cannot be moved is reported as a failure" $? "$out"
has "$out" "administrator";                       check "the failure says an administrator is needed" $?
[ -f "$LIB/Application Support/Foo/settings.json" ]; check "its data is left alone when the app could not be moved" $?

section "clean an app's linked files, keep the app"
BIN="$SANDBOX/bin"
linked_fixture(){
  uninstall_fixture
  make_app Studio com.google.android.studio
  mkdir -p "$LIB/Caches/Google/AndroidStudio2024.3" "$LIB/Application Support/Google/AndroidStudio2024.3" \
           "$LIB/Caches/Google/AndroidStudioOther" "$BIN"
  echo c > "$LIB/Caches/Google/AndroidStudio2024.3/idx"
  echo s > "$LIB/Application Support/Google/AndroidStudio2024.3/options"
  echo o > "$LIB/Caches/Google/AndroidStudioOther/keep"
  ln -s "$APPS/Foo.app/Contents/MacOS/Foo" "$BIN/foo"
  ln -s "$SANDBOX/Documents/thesis.txt" "$BIN/unrelated"
}
run_linked(){ BIN_DIRS="$BIN" run_apps "$@"; }

linked_fixture
out=$(run_linked --uninstall "$APPS/Foo.app" --json)
has "$out" "\"a\":\"$LIB/Caches/com.example.foo\",\"p\":\"~/Library/Caches/com.example.foo\"";  check "the plan lists the cache" $?
row=${out#*\"a\":\"$LIB/Caches/com.example.foo\"}; row=${row%%\}*}
has "$row" '"l":2';                        check "a cache is labelled safe" $? "$row"
row=${out#*\"a\":\"$LIB/Application Support/Foo\"}; row=${row%%\}*}
has "$row" '"l":3';                        check "settings are labelled deep" $? "$row"
has "$out" "\"a\":\"$BIN/foo\"";           check "a command that links into the app is listed" $?
hasnt "$out" "$BIN/unrelated";             check "a link that points elsewhere is not listed" $?
out=$(run_linked --uninstall "$APPS/Studio.app" --json)
has "$out" "Caches/Google/AndroidStudio2024.3";  check "a known app's versioned folder is found" $?
hasnt "$out" "AndroidStudioOther";               check "the version wildcard does not match other names" $?

linked_fixture
out=$(run_linked --uninstall "$APPS/Foo.app" --only "$LIB/Caches/com.example.foo" --no-report)
[ -e "$LIB/Caches/com.example.foo" ];      check "--uninstall --only without --apply removes nothing" $?
out=$(run_linked --uninstall "$APPS/Foo.app" --only "$LIB/Caches/com.example.foo" --apply --no-report); rc=$?
[ "$rc" = 0 ] && [ ! -e "$LIB/Caches/com.example.foo" ];  check "--uninstall --only --apply moves the chosen file" $? "$out"
[ -d "$APPS/Foo.app" ];                                   check "the app itself stays installed" $?
[ -f "$LIB/Application Support/Foo/settings.json" ];      check "linked files that were not chosen stay" $?
[ -f "$SANDBOX/.Trash/com.example.foo/blob" ];            check "the chosen file is in the Trash" $?

# The safety property: --only can reach nothing but this app's own list.
linked_fixture
out=$(run_linked --uninstall "$APPS/Foo.app" --only "$LIB/Caches/com.example.foo" --only "$SANDBOX/Documents" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$SANDBOX/Documents/thesis.txt" ]; check "a path that is not linked to the app is refused" $? "$out"
[ -e "$LIB/Caches/com.example.foo" ];                     check "one refused path stops the whole run" $?
out=$(run_linked --uninstall "$APPS/Foo.app" --only "$APPS/Foo.app" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -d "$APPS/Foo.app" ];                 check "the app bundle is not accepted as a linked file" $?
out=$(run_linked --uninstall "$APPS/Foo.app" --only "$LIB/Application Support/Foobar" --apply --no-report); rc=$?
[ "$rc" != 0 ] && [ -f "$LIB/Application Support/Foobar/keep" ]; check "another app's data is refused" $?

linked_fixture
run_linked --uninstall "$APPS/Foo.app" --apply --no-report > /dev/null
[ ! -e "$BIN/foo" ] && [ ! -L "$BIN/foo" ];  check "a full uninstall removes the command link too" $?
[ -L "$BIN/unrelated" ];                     check "an unrelated command link survives" $?
