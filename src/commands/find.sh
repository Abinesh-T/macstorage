# shellcheck shell=bash
#===============================================================================
# find — discovery only, never deletes
#===============================================================================

find_junk(){
hdr "DISCOVERY — nothing here is deleted automatically"
echo "${D}These need your judgement. Copy a command to remove one.${N}"
local n=0
# Names from disk reach the screen through safe_name, and commands quote them
# with shq (core.sh), so neither the output nor a pasted suggestion runs them.
show(){ printf '  %-10s %s\n' "$1" "$(safe_name "$2")"; [ -n "${3:-}" ] && printf '             %s%s%s\n' "$C" "$(safe_name "$3")" "$N"; n=$((n+1)); }

sub "iPhone / iPad backups  ${R}(your data — check before deleting)${N}"
local mb="$H/Library/Application Support/MobileSync/Backup"
if [ -d "$mb" ] && [ -n "$(ls -A "$mb" 2>/dev/null)" ]; then
  du -sh "$mb"/* 2>/dev/null | while read -r s p; do
    printf '  %-10s %s\n             %sFinder > iPhone > Manage Backups%s\n' "$s" "$(safe_name "$(tilde "$p")")" "$C" "$N"; done
else echo "  ${D}none${N}"; fi

sub "Installers left in Downloads  (.dmg .pkg .zip, older than 30 days)"
find "$H/Downloads" -maxdepth 2 -type f \( -name '*.dmg' -o -name '*.pkg' -o -name '*.zip' -o -name '*.xip' \) -mtime +30 -print0 2>/dev/null \
  | nul_lines | while IFS= read -r f; do show "$(du -h "$f" 2>/dev/null|cut -f1)" "$(tilde "$f")" "rm $(shq "$f")"; done
[ -z "$(find "$H/Downloads" -maxdepth 2 -type f \( -name '*.dmg' -o -name '*.pkg' \) -mtime +30 2>/dev/null)" ] && echo "  ${D}none${N}"

sub "Backup / temp copies  (*.bak *.old *.backup *.orig *.tmp, >50 MB)  ${D}those in ~/Library are covered by --deep${N}"
find "$H" -type f \( -name '*.bak' -o -name '*.old' -o -name '*.backup' -o -name '*.orig' -o -name '*.tmp' \) \
     -size +50M -not -path '*/.Trash/*' -print0 2>/dev/null | nul_lines | head -20 \
  | while IFS= read -r f; do show "$(du -h "$f" 2>/dev/null|cut -f1)" "$(tilde "$f")" "rm $(shq "$f")"; done

sub "Xcode archives  (shipped builds — keep if you still need to symbolicate)"
local ar="$H/Library/Developer/Xcode/Archives"
[ -d "$ar" ] && du -sh "$ar"/* 2>/dev/null | sort -hr | head -10 | while read -r s p; do
  show "$s" "$(tilde "$p")" "rm -rf $(shq "$p")"; done || echo "  ${D}none${N}"

sub "Unused Node versions"
if [ -d "$H/.nvm/versions/node" ]; then
  local cur; cur=$(node -v 2>/dev/null)
  du -sh "$H/.nvm/versions/node"/* 2>/dev/null | while read -r s p; do
    local v; v=$(basename "$p")
    [ "$v" = "$cur" ] && printf '  %-10s %s %s(in use)%s\n' "$s" "$v" "$G" "$N" \
                      || printf '  %-10s %s\n             %snvm uninstall %s%s\n' "$s" "$v" "$C" "${v#v}" "$N"
  done
else echo "  ${D}nvm not installed${N}"; fi

sub "AI agent CLIs and IDEs  (idle ${AI_TOOL_STALE_DAYS}+ days)  ${R}(these folders hold sessions and logins)${N}"
local entry name probes dir where any=0
for entry in "${AI_TOOLS[@]}"; do
  name="${entry%%|*}"; dir="${entry##*|}"; probes="${entry#*|}"; probes="${probes%%|*}"
  [ -d "$dir" ] || continue
  any=1
  if tool_recent "$dir"; then
    printf '  %-10s %s  %s(in use)%s\n' "$(du -sh "$dir" 2>/dev/null | cut -f1)" "$(tilde "$dir")" "$G" "$N"
  elif where=$(tool_path "$probes"); then
    show "$(du -sh "$dir" 2>/dev/null | cut -f1)" "$(tilde "$dir")  — $name is installed but idle" "$(tool_uninstall_cmd "$where")"
    printf '             %srm -rf %s%s\n' "$C" "$(safe_name "$(shq "$dir")")" "$N"
  else
    show "$(du -sh "$dir" 2>/dev/null | cut -f1)" "$(tilde "$dir")  — $name is uninstalled" "macstorage --deep --apply"
  fi
done
[ "$any" = 0 ] && echo "  ${D}none found${N}"

sub "Old Claude Code builds  (the updater normally prunes these itself)"
local vdir="$H/.local/share/claude/versions" live v stale=0
live=$(readlink "$H/.local/bin/claude" 2>/dev/null)
# Without a readable launcher link we can't tell which build is live, so list none.
if [ -d "$vdir" ] && [ -n "$live" ]; then
  for v in "$vdir"/*; do
    [ -e "$v" ] && [ "$v" != "$live" ] || continue
    show "$(du -sh "$v" 2>/dev/null | cut -f1)" "$(tilde "$v")" "rm -rf $(shq "$v")"; stale=1
  done
fi
[ "$stale" = 0 ] && echo "  ${D}none${N}"

sub "Stale node_modules  (project untouched 90+ days)"
find "$H" -maxdepth 5 -type d -name node_modules -not -path '*/node_modules/*' \
     -not -path "$H/Library/*" -not -path "$H/.npm/*" -not -path "$H/.nvm/*" \
     -not -path "$H/.vscode/*" -not -path "$H/.cursor/*" -mtime +90 -prune -print0 2>/dev/null | nul_lines | head -15 \
  | while IFS= read -r d; do show "$(du -sh "$d" 2>/dev/null|cut -f1)" "$(tilde "$d")" "rm -rf $(shq "$d")"; done

sub "Every file over 500 MB"
find "$H" -type f -size +500M -not -path '*/.Trash/*' -print0 2>/dev/null | nul_lines \
  | while IFS= read -r f; do printf '%s\t%s\n' "$(du -h "$f" 2>/dev/null|cut -f1)" "$f"; done \
  | sort -hr | head -20 | while IFS=$'\t' read -r s f; do
      printf '  %-10s %s\n' "$s" "$(safe_name "$(tilde "$f")")"; done

sub "Data of apps that are no longer installed  ${R}(settings, logins, documents — check before deleting)${N}"
local line rest any_orphan=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  rest="${line#*|}"; any_orphan=1
  show "$(du -sh "${rest#*|}" 2>/dev/null | cut -f1)" "$(tilde "${rest#*|}")  — ${rest%%|*}" "rm -rf $(shq "${rest#*|}")"
done <<ROWS
$(orphans "${ORPHAN_REPORT[@]}")
ROWS
[ "$any_orphan" = 0 ] && echo "  ${D}none found${N}"

sub "Background items that point at a missing program  (~/Library/LaunchAgents)"
local plist prog any_agent=0
for plist in "$H/Library/LaunchAgents"/*.plist; do
  [ -f "$plist" ] || continue
  prog=$(plist_value "$plist" Program); [ -n "$prog" ] || prog=$(plist_value "$plist" ProgramArguments:0)
  case "$prog" in /*) ;; *) continue ;; esac
  [ -e "$prog" ] && continue
  any_agent=1
  show "broken" "$(tilde "$plist")  — runs $prog, which does not exist" "rm $(shq "$plist")"
done
[ "$any_agent" = 0 ] && echo "  ${D}none${N}"
[ "$any_agent" = 1 ] && [ "$EXT_COUNT" = 0 ] && echo "  ${D}if the program lives on an external disk that is unplugged, it is not broken${N}"

sub "Commands that point at nothing  (the app or tool they belonged to is gone)"
local bindir link any_link=0
while IFS= read -r bindir; do
  [ -n "$bindir" ] || continue
  while IFS= read -r link; do
    [ -n "$link" ] || continue
    any_link=1
    if [ -w "$bindir" ]; then show "link" "$(tilde "$link") -> $(readlink "$link")" "macstorage --junk --apply"
    elif [ "$bindir" = /usr/local/bin ]; then show "link" "$link -> $(readlink "$link")" "macstorage --system --only links --apply"
    else show "link" "$link -> $(readlink "$link")" "sudo rm $(shq "$link")"; fi
  done <<LINKS
$(dangling_in "$bindir")
LINKS
done <<BINS
$(bin_dirs)
BINS
[ "$any_link" = 0 ] && echo "  ${D}none${N}"

sub "System files that need an administrator"
echo "  ${C}macstorage --system${N}   ${D}logs, crash reports, macOS update leftovers, Time Machine snapshots${N}"

local i vol
for ((i=0;i<EXT_COUNT;i++)); do
  vol="${EXT_VOLUMES[i]}"
  sub "External disk $(basename "$vol") — installers  (.dmg .pkg .zip .xip, older than 30 days)"
  find -x "$vol" -maxdepth 3 -type f \( -name '*.dmg' -o -name '*.pkg' -o -name '*.zip' -o -name '*.xip' \) -mtime +30 \
       -not -path "$vol/.*" -print0 2>/dev/null | nul_lines | head -30 \
    | while IFS= read -r f; do show "$(du -h "$f" 2>/dev/null|cut -f1)" "$f" "rm $(shq "$f")"; done
  sub "External disk $(basename "$vol") — every file over 500 MB"
  find -x "$vol" -type f -size +500M -not -path "$vol/.*" -print0 2>/dev/null | nul_lines \
    | while IFS= read -r f; do printf '%s\t%s\n' "$(du -h "$f" 2>/dev/null|cut -f1)" "$f"; done \
    | sort -hr | head -20 | while IFS=$'\t' read -r s f; do printf '  %-10s %s\n' "$s" "$(safe_name "$f")"; done
done

printf '\n  %sNothing above was deleted.%s Run %smacstorage --apply%s for the automatic tiers.\n' "$B" "$N" "$C" "$N"
}
