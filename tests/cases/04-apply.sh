# shellcheck shell=bash
section "apply"
fixture; run --junk --apply --no-report > /dev/null
[ ! -e "$SANDBOX/.Trash" ];      check "--apply removes level 1 targets" $?
[ -e "$SANDBOX/.npm/_cacache" ]; check "--apply leaves higher tiers alone" $?

fixture; run --deep --apply --no-report > /dev/null
[ -f "$SANDBOX/Documents/thesis.txt" ];  check "Documents survive --deep --apply" $?
[ -f "$SANDBOX/Desktop/notes.txt" ];     check "Desktop survives --deep --apply" $?
[ -f "$SANDBOX/Pictures/holiday.jpg" ];  check "Pictures survive --deep --apply" $?
[ ! -e "$SANDBOX/.npm/_cacache" ];       check "caches are actually removed" $?

# Runs straight after the --deep --apply above, on the same sandbox.
section "idempotency"
out=$(run --deep --apply --no-report)
has "$out" "Reclaimable at this level: 0 B"; check "second --apply finds nothing" $? "$(printf '%s\n' "$out" | grep -E '^ +[0-9.]+ [KMG]?B ')"
hasnt "$out" "No such file";                 check "second run produces no errors" $?
