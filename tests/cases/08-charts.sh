# shellcheck shell=bash
section "terminal charts"

fixture; out=$(run --deep --no-report)
has "$out" "by category";       check "dry run charts the total by category" $?
has "$out" "Node / JavaScript"; check "the chart names each category found" $?
has "$out" "█";                 check "the chart draws a bar per category" $?
hasnt "$out" "unbound variable"; check "drawing bars raises no shell error" $?
out=$(run --status)
hasnt "$out" "unbound variable"; check "--status draws its disk meter without error" $?

out=$(run --visual); rc=$?
[ "$rc" != 0 ]; check "the removed --visual flag is rejected, not silently ignored" $? "$out"

# The encoder is tested directly: --json is read by the Mac app, and a path
# with a quote or backslash in it must not break the document.
out=$(HOME="$SANDBOX" bash -c '. "$1/src/core.sh"; . "$1/src/scan.sh"; json_str "$2"' _ "$ROOT" 'a"b<c\d')
[ "$out" = '"a\"b\u003cc\\d"' ]; check "quotes, backslashes and < are escaped in JSON strings" $? "$out"
