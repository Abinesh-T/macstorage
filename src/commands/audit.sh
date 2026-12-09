# shellcheck shell=bash
#===============================================================================
# audit — where the space went. Read-only.
#===============================================================================

audit(){
hdr "VOLUMES"
df -h /System/Volumes/Data /Volumes/* 2>/dev/null | awk 'NR==1||!seen[$1]++'

hdr "APFS SNAPSHOTS  ${D}(the 'purgeable' number in Disk Utility)${N}"
# Read once and match in the shell: `| grep -q` stops at the first match, and
# under pipefail tmutil's SIGPIPE would then read as "no snapshots".
local snapshots
snapshots=$(tmutil listlocalsnapshots / 2>/dev/null || true)
case "$snapshots" in
  *com.apple*)
    printf '%s\n' "$snapshots" | sed 's/^/  /'
    echo "  ${D}remove: sudo tmutil deletelocalsnapshots <date>${N}" ;;
  *) echo "  none" ;;
esac

hdr "HOME  ${D}(dotfiles included — these are what a plain 'du ~/*' misses)${N}"
{ du -sh "$H"/* "$H"/.[!.]* 2>/dev/null; } | sort -hr | head -20

# shellcheck disable=SC2088  # a heading for people to read, not a path
hdr "~/Library"
du -sh "$H"/Library/* 2>/dev/null | sort -hr | head -12

hdr "SYSTEM-LEVEL  ${D}(outside your home folder)${N}"
if sudo -n true 2>/dev/null; then
  # -x = stay on one filesystem. Without it, mounted simulator runtime images
  # are walked into and counted again, inflating /Library by tens of GB.
  sudo du -shx /Library /usr/local /opt /private/var/db /private/var/folders 2>/dev/null | sort -hr
  if [ -d /Library/Developer/CoreSimulator ]; then
    echo "  ${D}--- simulator runtimes (real on-disk size, mounts excluded) ---${N}"
    sudo du -shx /Library/Developer/CoreSimulator/* 2>/dev/null | sort -hr
    command -v xcrun >/dev/null && xcrun simctl runtime list 2>/dev/null | sed 's/^/  /'
    echo "  ${D}delete with: xcrun simctl runtime delete <id>   (never rm -rf)${N}"
    echo "  ${D}Volumes/ and Cryptex/ mounts are the SAME bytes as the images —${N}"
    echo "  ${D}du without -x double-counts them. Caches/ is SIP-protected.${N}"
  fi
else
  warn "needs sudo — this is often the biggest remaining item:"
  echo "      ${C}sudo du -shx /Library/Developer/CoreSimulator/*${N}"
  echo "      ${C}sudo du -shx /Library /usr/local /opt /private/var/db${N}"
  echo "      ${D}note the -x: without it, mounted runtime images are counted twice${N}"
fi

if [ -n "$DEVCACHE" ]; then
  hdr "RELOCATION TARGET"
  if mounted; then ok "$LINK_ROOT mounted"; [ -d "$DEVCACHE" ] && du -sh "$DEVCACHE"/* 2>/dev/null | sort -hr
  else err "$LINK_ROOT NOT mounted — relocated caches unavailable"; fi
fi
}
