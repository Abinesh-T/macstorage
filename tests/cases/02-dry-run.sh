# shellcheck shell=bash
section "dry run"
fixture
before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
run --deep --no-report > /dev/null
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ]; check "dry run deletes nothing ($before files, unchanged)" $?

out=$(run --no-report); has "$out" "dry run"; check "dry run is announced" $?

# Regression: snapshots were matched with `tmutil … | grep -q`, which under
# pipefail can read as "none" when grep stops early. A stand-in tmutil with
# a long list makes the early exit likely.
fake="$SANDBOX/fake-bin"; mkdir -p "$fake"
cat > "$fake/tmutil" <<'TM'
#!/bin/sh
echo "Snapshots for disk /:"
echo "com.apple.TimeMachine.2026-12-09-120000.local"
i=0; while [ $i -lt 5000 ]; do echo "com.apple.os.update-$i"; i=$((i+1)); done
TM
chmod +x "$fake/tmutil"
out=$(PATH="$fake:$PATH" run --junk --no-report)
has "$out" "com.apple.TimeMachine.2026-12-09-120000.local"; check "the audit lists local snapshots" $?
rm -rf "$fake"
