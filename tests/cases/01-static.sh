# shellcheck shell=bash
section "static"
parse_errors=""
for f in "${CODE[@]}"; do bash -n "$f" 2>/dev/null || parse_errors="$parse_errors $f"; done
[ -z "$parse_errors" ]; check "every source file parses" $? "$parse_errors"

net=$(grep -nE '^[^#]*\b(curl|wget|nc)\b' "${CODE[@]}" | grep -v 'echo\|printf' || true)
[ -z "$net" ]; check "makes no network calls" $? "$net"

glob=$(grep -n 'rm -rf .*Caches/\*' "${CODE[@]}" || true)
[ -z "$glob" ]; check "no blind wildcard deletion" $? "$glob"

out=$(run --version);  has "$out" "macstorage 1"; check "--version prints a version" $?
out=$(run --help);     has "$out" "THE SHORT VERSION"; check "--help renders" $?
out=$(run --badflag);  has "$out" "unknown flag"; check "rejects unknown flags" $?
out=$(run --level 9 --no-report); has "$out" "invalid level"; check "rejects a level outside 1-4" $?
