# shellcheck shell=bash
section "machine interface (--json, --only)"
fixture
before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
out=$(run --json)
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ];                       check "--json changes nothing" $?
case "$out" in '{"version":'*'}') true ;; *) false ;; esac
check "--json prints one JSON document and nothing else" $? "$out"
has "$out" "\"a\":\"$SANDBOX/.npm/_cacache\"";  check "--json gives each item's absolute path" $?
if command -v python3 >/dev/null; then
  printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null
  check "--json output parses as JSON" $?
fi

fixture; out=$(run --only "$SANDBOX/.npm/_cacache" --no-report)
[ -e "$SANDBOX/.npm/_cacache" ];                check "--only without --apply deletes nothing" $?
has "$out" "dry run";                           check "--only announces the dry run" $?

run --only "$SANDBOX/.npm/_cacache" --only "$SANDBOX/.Trash" --apply --no-report > /dev/null
[ ! -e "$SANDBOX/.npm/_cacache" ] && [ ! -e "$SANDBOX/.Trash" ]; check "--only --apply removes the chosen paths" $?
[ -e "$SANDBOX/.gradle/caches" ];               check "--only leaves every other manifest path alone" $?

# The safety property: --only can never reach outside the manifest.
fixture
out=$(run --only "$SANDBOX/.Trash" --only "$SANDBOX/Documents" --apply --no-report); rc=$?
[ "$rc" != 0 ];                                 check "--only exits non-zero for a path outside the manifest" $?
has "$out" "not in the manifest";               check "--only says which path it refused" $?
[ -f "$SANDBOX/Documents/thesis.txt" ];         check "a path outside the manifest is not deleted" $?
[ -e "$SANDBOX/.Trash" ];                       check "one refused path stops the whole run" $?
run --only "$SANDBOX/.Trash" --only "$SANDBOX/Documents" --apply > /dev/null; rc=$?
[ "$rc" != 0 ];                                 check "the failure status survives report capture" $?
