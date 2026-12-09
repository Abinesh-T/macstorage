# shellcheck shell=bash
section "build"
BUILT="$SANDBOX/built-macstorage"
out=$(bash "$ROOT/scripts/build.sh" "$BUILT" 2>&1); check "scripts/build.sh succeeds" $? "$out"
bash -n "$BUILT" 2>/dev/null;                       check "the built file parses" $?
left=$(grep -n '\$SRC' "$BUILT" || true)
[ -z "$left" ];                                     check "the built file sources nothing from the repo" $? "$left"
[ "$(HOME="$SANDBOX" bash "$BUILT" --version)" = "$(run --version)" ]
check "the built file reports the same version as the sources" $?

# It must work with no repository around it — that is the whole point of it.
mkdir -p "$SANDBOX/elsewhere"; cp "$BUILT" "$SANDBOX/elsewhere/macstorage"
out=$(cd "$SANDBOX/elsewhere" && HOME="$SANDBOX" bash ./macstorage --junk --no-report 2>&1)
has "$out" "dry run"; check "the built file runs on its own, outside the repo" $?
