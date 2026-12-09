# shellcheck shell=bash
section "relocation"
fixture                                  # fixture first: it wipes the sandbox
EXT="$SANDBOX/ext"; mkdir -p "$EXT"      # then create the fake external drive
run --doctor --link "$EXT" --apply --no-report > /dev/null
[ -L "$SANDBOX/.gradle" ];                check "--link creates a symlink" $?
[ -f "$EXT/devcache/gradle/caches/dep" ]; check "--link preserves file contents" $?

out=$(run --doctor --apply --no-report)
has "$out" "ok"; check "re-linking is a no-op" $?

rm -rf "$EXT/devcache/gradle"
out=$(run --doctor --apply --no-report)
has "$out" "recreating"; check "broken link target is repaired" $?
[ -d "$EXT/devcache/gradle" ]; check "repair recreates the target directory" $?

# cleaning a relocated dir must empty its contents, never remove the link
mkdir -p "$EXT/devcache/npm/_cacache"
head -c 1000000 /dev/urandom > "$EXT/devcache/npm/_cacache/pkg"
run --apply --no-report > /dev/null
[ -L "$SANDBOX/.npm" ]; check "cleaning a relocated dir preserves the symlink" $?
[ ! -e "$EXT/devcache/npm/_cacache/pkg" ]; check "cleaning a relocated dir empties it" $?

# Continues from the relocation above: the links exist, the drive goes away.
section "unmounted drive"
rm -rf "$EXT"
out=$(run --doctor --apply --no-report)
has "$out" "not mounted"; check "refuses to touch links when target is gone" $?
[ -L "$SANDBOX/.gradle" ]; check "dangling links are left intact, not deleted" $?
out=$(run --status)
has "$out" "dangling"; check "--status reports dangling links" $?
