# shellcheck shell=bash
section "tiers"
fixture; out=$(run --junk --no-report)
hasnt "$out" "_cacache";        check "--junk excludes level 2 items" $?
has   "$out" ".Trash";          check "--junk includes level 1 items" $?

fixture; out=$(run --no-report)
has   "$out" "_cacache";        check "--safe includes level 2 items" $?
hasnt "$out" "Xcode/iOS DeviceSupport"; check "--safe excludes level 3 items" $?

fixture; out=$(run --deep --no-report)
has   "$out" "Xcode/iOS DeviceSupport"; check "--deep includes level 3 items" $?

fixture; out=$(run --max --no-report)
has   "$out" "requires --yes";  check "--max refuses without --yes" $?
