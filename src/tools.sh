# shellcheck shell=bash
#===============================================================================
# tools — which AI tools are installed, and what uninstalled ones left behind
#===============================================================================

# true if anything in a tool's state dir was written recently. Depth 3
# reaches ~/.claude/projects/<project>/<session> without walking whole trees.
tool_recent(){
  [ -n "$(find "$1" -maxdepth 3 -type f -mtime -"$AI_TOOL_STALE_DAYS" 2>/dev/null | head -1)" ]
}

# path of the first probe that resolves; non-zero if the tool is not installed
tool_path(){ # <probes>
  local rest="$1," probe d p
  while [ -n "$rest" ]; do
    probe="${rest%%,*}"; rest="${rest#*,}"
    case "$probe" in
      cli:*) p=$(command -v "${probe#cli:}" 2>/dev/null); [ -n "$p" ] && { printf '%s' "$p"; return 0; } ;;
      app:*)
        for d in "${APP_DIRS[@]}"; do
          [ -d "$d/${probe#app:}" ] && { printf '%s' "$d/${probe#app:}"; return 0; }
        done
        # Apps kept outside /Applications (an external drive, say) must not
        # read as uninstalled — that would mark their data as a leftover.
        if [ -z "${MACSTORAGE_APP_DIRS:-}" ] && command -v mdfind >/dev/null; then
          p=$(mdfind "kMDItemContentType == 'com.apple.application-bundle' && kMDItemFSName == '${probe#app:}'" 2>/dev/null | head -1)
          [ -n "$p" ] && { printf '%s' "$p"; return 0; }
        fi ;;
    esac
  done
  return 1
}

# the command that removes a tool, derived from where it really lives
tool_uninstall_cmd(){ # <binary or app path>
  local bin="$1" real pkg
  real=$(readlink "$bin" 2>/dev/null) || real="$bin"
  case "$real" in
    *.app) printf 'rm -rf %s' "$(shq "$bin")" ;;
    */node_modules/*)
      pkg="${real#*/node_modules/}"
      case "$pkg" in @*) pkg=$(printf '%s' "$pkg" | cut -d/ -f1-2) ;; *) pkg="${pkg%%/*}" ;; esac
      printf 'npm uninstall -g %s' "$(shq "$pkg")" ;;
    */Cellar/*)   pkg="${real#*/Cellar/}";   printf 'brew uninstall %s' "$(shq "${pkg%%/*}")" ;;
    */Caskroom/*) pkg="${real#*/Caskroom/}"; printf 'brew uninstall --cask %s' "$(shq "${pkg%%/*}")" ;;
    # Claude Code's native installer: the launcher is a link into versions/
    */share/claude/versions/*) printf 'rm -rf %s %s' "$(shq "$bin")" "$(shq "${real%/versions/*}")" ;;
    *) printf 'rm %s' "$(shq "$bin")" ;;
  esac
}

# Data left behind by an AI tool that has been uninstalled joins the manifest
# at level 3, so reclaim and --pick treat it like any other entry. Both guards
# must hold: the tool is gone, and nothing in the dir was written recently —
# the second one covers a tool that is merely off PATH in this shell.
add_leftovers(){
  local entry name probes dir
  for entry in "${AI_TOOLS[@]}"; do
    name="${entry%%|*}"; dir="${entry##*|}"; probes="${entry#*|}"; probes="${probes%%|*}"
    [ -d "$dir" ] || continue
    tool_path "$probes" >/dev/null && continue
    tool_recent "$dir" && continue
    PURGEABLE+=("3|leftovers|$dir|$name is uninstalled — its sessions, settings, logins")
  done
}
