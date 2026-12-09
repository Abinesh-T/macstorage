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
# network calls beyond downloading the script and, when the GitHub CLI is
# signed in, checking where it was built.
#
# Provenance: each release since 1.1.1 carries a signed attestation that its
# files were built by the release workflow from the tagged source. With `gh`
# signed in, a file without one is refused. MACSTORAGE_SKIP_VERIFY=1 installs
# anyway, for releases older than 1.1.1.
# Uninstall:  rm ~/.local/bin/macstorage && rm -rf ~/.config/macstorage
#===============================================================================
set -euo pipefail

REPO="abinesh-t/macstorage"
# Spelled as GitHub records it in the signing certificate.
SIGNER="Abinesh-T/macstorage/.github/workflows/release.yml"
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

# The checks above catch a broken download; this one catches a file that was
# not built by this project's release workflow.
if [ -n "${MACSTORAGE_SKIP_VERIFY:-}" ]; then
  printf '  %snot verified%s (MACSTORAGE_SKIP_VERIFY is set)\n' "$Y" "$N"
elif command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  if gh attestation verify "$tmp" --repo "$REPO" --signer-workflow "$SIGNER" >/dev/null 2>&1; then
    printf '  %sverified%s  built by the release workflow of %s\n' "$G" "$N" "$REPO"
  else
    echo "  this file has no valid build attestation from $REPO — aborting"
    echo "  (releases before 1.1.1 have none: MACSTORAGE_SKIP_VERIFY=1 installs them anyway)"
    exit 1
  fi
else
  printf '  %snot verified%s: with the GitHub CLI signed in, check it with\n' "$Y" "$N"
  printf '    gh attestation verify %s --repo %s\n' "$BIN/macstorage" "$REPO"
fi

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
