#!/usr/bin/env bash
#===============================================================================
# macstorage installer
#
#   curl -fsSL https://raw.githubusercontent.com/abinesh-t/macstorage/main/install.sh | bash
#
# Installs a single file to ~/.local/bin/macstorage (or $PREFIX/bin): the
# macstorage attached to the latest GitHub release. Pin one with
# MACSTORAGE_VERSION=1.2.3.
# Adds nothing to your login items, installs no background agent, and makes no
# network calls beyond downloading the script itself.
#
# Uninstall:  rm ~/.local/bin/macstorage && rm -rf ~/.config/macstorage
#===============================================================================
set -euo pipefail

REPO="abinesh-t/macstorage"
WANTED="${MACSTORAGE_VERSION:-}"
PREFIX="${PREFIX:-$HOME/.local}"
BIN="$PREFIX/bin"
if [ -n "$WANTED" ]; then URL="https://github.com/$REPO/releases/download/v${WANTED#v}/macstorage"
else URL="https://github.com/$REPO/releases/latest/download/macstorage"; fi

if [ -t 1 ]; then B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; N=$'\033[0m'
else B=""; G=""; Y=""; N=""; fi

printf '%smacstorage installer%s\n\n' "$B" "$N"

case "$(uname -s)" in
  Darwin) ;;
  *) echo "This tool is macOS-only (it targets macOS cache layouts)."; exit 1 ;;
esac

command -v curl >/dev/null || { echo "curl is required"; exit 1; }

mkdir -p "$BIN"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

echo "  downloading $URL"
curl -fsSL "$URL" -o "$tmp" \
  || { echo "  download failed — is there a published release${WANTED:+ named v${WANTED#v}}?"; exit 1; }

# sanity-check what we downloaded before making it executable
case "$(head -1 "$tmp")" in
  '#!/usr/bin/env bash') ;;
  *) echo "  downloaded file is not the expected script — aborting"; exit 1 ;;
esac
bash -n "$tmp" || { echo "  downloaded script failed syntax check — aborting"; exit 1; }

install -m 0755 "$tmp" "$BIN/macstorage"
printf '  %sinstalled%s %s\n' "$G" "$N" "$BIN/macstorage"
printf '  version   %s\n\n' "$("$BIN/macstorage" --version | awk '{print $2}')"

case ":$PATH:" in
  *":$BIN:"*) ;;
  *)
    printf '  %s%s is not on your PATH.%s Add this to ~/.zshrc:\n\n' "$Y" "$BIN" "$N"
    printf '    export PATH="%s:$PATH"\n\n' "$BIN"
    ;;
esac

cat <<EOF
  Next:
    ${B}macstorage${N}          see what's reclaimable (changes nothing)
    ${B}macstorage --pick${N}   choose item by item
    ${B}macstorage --help${N}   all options

  Nothing is ever deleted without --apply.
EOF
