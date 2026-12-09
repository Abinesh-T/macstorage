# shellcheck shell=bash
section "reports"
fixture
run --deep > /dev/null
n=$(ls "$SANDBOX"/.config/macstorage/report-*.txt 2>/dev/null | wc -l | tr -d ' ')
[ "$n" -ge 1 ]; check "writes a report by default" $?
run --deep --no-report > /dev/null
n2=$(ls "$SANDBOX"/.config/macstorage/report-*.txt 2>/dev/null | wc -l | tr -d ' ')
[ "$n" = "$n2" ]; check "--no-report writes nothing" $?
