# shellcheck shell=bash
section "dry run"
fixture
before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
run --deep --no-report > /dev/null
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ]; check "dry run deletes nothing ($before files, unchanged)" $?

out=$(run --no-report); has "$out" "dry run"; check "dry run is announced" $?
