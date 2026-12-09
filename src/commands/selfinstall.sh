# shellcheck shell=bash
#===============================================================================
# selfinstall — add a 'macstorage' shell function to ~/.zshrc
#===============================================================================

do_install(){
  local rc="$H/.zshrc" m="# >>> macstorage >>>" e="# <<< macstorage <<<" tmp
  hdr "INSTALL"
  echo "  script: $SELF"
  tmp=$(mktemp)
  [ -f "$rc" ] && awk -v m="$m" -v e="$e" '$0==m{s=1} !s{print} $0==e{s=0}' "$rc" > "$tmp"
  { echo "$m"; printf 'macstorage(){ bash %q "$@"; }\n' "$SELF"; echo "$e"; } >> "$tmp"
  mv "$tmp" "$rc" && ok "added to ~/.zshrc"
  printf '\n  Run once:  %ssource ~/.zshrc%s\n  Then:      %smacstorage --help%s\n' "$B" "$N" "$C" "$N"
}
