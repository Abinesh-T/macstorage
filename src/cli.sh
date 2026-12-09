# shellcheck shell=bash
#===============================================================================
# cli — help text, flag parsing, saved config
#===============================================================================

usage(){ cat <<EOF
${B}macstorage $VERSION${N}  —  reclaim disk space on macOS, safely.

${B}THE SHORT VERSION${N}
  ${C}macstorage${N}                  look, change nothing
  ${C}macstorage --apply${N}          delete the safe stuff   ${D}<- what most people want${N}
  ${C}macstorage --pick${N}           ${B}pick exactly what to delete, item by item${N}
  ${C}macstorage --find${N}           list junk files it won't touch automatically

  Linking to an external drive is ${B}entirely optional${N}. If you just want space
  back, use --apply and ignore every --link flag below.

${B}CLEANUP LEVELS${N}  ${D}(pick one; default is --safe)${N}
  ${C}--junk${N}    ${B}L1${N}  Pure garbage. Zero cost, nothing notices it's gone.
                Trash, crash dumps, abandoned installers, stale logs,
                half-finished downloads, dead update caches.
  ${C}--safe${N}    ${B}L2${N}  L1 + rebuildable caches. ${G}Recommended.${N}
                App caches (Slack, Spotify, Chrome, Adobe), developer
                caches (npm, Gradle, Xcode), thumbnails, iOS firmware.
                Everything re-downloads or rebuilds on next use.
  ${C}--deep${N}    ${B}L3${N}  L2 + bulky re-downloadables. Restoring these is slow
                but automatic: Xcode device support, Chrome's on-device
                AI model, unused simulators, and data left behind by AI
                agent CLIs and IDEs you uninstalled (sessions, settings,
                logins — only if idle 90+ days). ${D}Usually the biggest win.${N}
  ${C}--max${N}     ${B}L4${N}  L3 + things that lose state. Requires ${C}--yes${N}.
                Wipes iOS simulator app data (test logins, seeded DBs).
                ${D}Docker images are only pruned if Docker's disk image sits on
                the internal disk — and never with --volumes, which would
                destroy database volumes. See --docker for that.${N}

${B}INTERACTIVE${N}
  ${C}--pick${N}, ${C}-i${N}     Scrollable checklist of everything deletable, grouped by
                  tool (Node, Xcode, Android, Editors, AI agents...). Move with
                  ${B}arrows${N}, toggle one item with ${B}space${N}, toggle a whole category by
                  pressing ${B}space${N} on its header. Running total updates live.
                  ${B}enter${N} shows a summary and asks you to type 'yes'.
                  Safe tiers start ticked; bulky ones start unticked.

${B}SYSTEM DATA${N}
  The safe level also clears caches untouched for 30 days and temp files
  untouched for 7 days; --deep adds window and web state left by apps that
  are gone. --find reports what needs your judgement or an administrator.

${B}BACKUP COPIES${N}
  .bak .old .backup .orig files apps left in ~/Library go with --deep once
  they are 90 days old. The same files anywhere else (home, external disks,
  /usr/local, /opt) may be yours, so no level removes them: ${C}--pick${N} and the
  Mac app list each one, unticked, for you to choose.

${B}SYSTEM FILES${N}  ${D}(need an administrator)${N}
  ${C}--system${N}        List system files that belong to root: the system log
                  archive, rotated logs, old crash reports, leftovers of
                  macOS updates, Time Machine local snapshots. With ${C}--apply${N},
                  macOS asks for an administrator password and the listed
                  commands run. Never part of a cleanup level.
                  ${C}--only <id>${N} limits it to one task.

${B}EXTERNAL DISKS${N}
  Plugged-in external disks are included automatically: their Trash, a pnpm
  store at the top level, caches moved there with --link, and apps in
  <disk>/Applications. Nothing else on them is deleted. --find and --status
  cover them too.

${B}UNINSTALL AN APP${N}
  ${C}--apps${N}          List installed apps with their size. Changes nothing.
  ${C}--uninstall <App.app>${N}
                  Show the app and the files it left in ~/Library (settings,
                  caches, saved state). With ${C}--apply${N}, move all of it to the
                  ${B}Trash${N} — not deleted, so you can put it back. One app at a
                  time, never part of a cleanup level. Apple's own apps and
                  anything outside /Applications are refused.
  ${C}--uninstall <App.app> --only <path>${N}
                  Keep the app and move only that linked file (its cache,
                  say) to the Trash. Repeat --only for more. A path that is
                  not in the app's own list is refused.

${B}FOR OTHER PROGRAMS${N}  ${D}(what the Mac app uses)${N}
  ${C}--json${N}          Print the scan as JSON and exit. Changes nothing.
                  With --apps or --uninstall, print that as JSON instead.
  ${C}--only <path>${N}   Limit the run to this manifest path; repeat for more.
                  A dry run without --apply, like everything else. A path
                  that is not in the manifest is refused and nothing is
                  deleted.

${B}DISCOVERY${N}
  ${C}--docker${N}        Report Docker disk usage, show where its disk image lives
                  and whether pruning would help. Prints commands, runs none.
  ${C}--find${N}          Scan for deletable-but-personal items and print a
                  copy-paste delete command for each. Never deletes anything:
                  old .dmg/.pkg installers, iPhone backups, *.bak / *.old,
                  Xcode archives, stale node_modules, unused Node versions,
                  AI agent CLIs and IDEs gone idle, every file over 500 MB.

${B}OPTIONAL — RELOCATION${N}
  ${C}--link <path>${N}   Move caches to <path>/devcache and symlink them back, so
                  they stop refilling the internal disk. Remembered for later
                  runs. Skip this entirely if you have no external drive.
  ${C}--doctor${N}       Repair symlinks after the drive was unplugged.
  ${C}--unlink${N}       Move everything back to the internal disk.
  ${C}--links${N}        List the folders that can move and where each one is now.
  ${C}--drives${N}       List the external drives plugged in, with free space. Quick:
                  sizes no folders.
  ${C}--only <path>${N}  With --link, --doctor or --unlink: act on that folder only,
                  e.g. --link /Volumes/SSD --only ~/.gradle --apply
                  Nothing is moved while the program using it runs, or when
                  the other disk has too little room. Homebrew is never moved:
                  its installs cannot read an external drive.

${B}PROGRAMMING TOOLS${N}
  ${C}--dev${N}          The programming tools on this Mac, by language: runtime
                  versions (nvm, pyenv, rbenv, jenv, SDKMAN, rustup, Homebrew),
                  SDKs and emulators, and caches, each with its size. Changes
                  nothing; languages with nothing installed are left out.

${B}PYTHON ENVIRONMENTS${N}
  ${C}--venvs${N}        List virtual environments (in your home folder and on
                  external disks) and conda environments: size, Python
                  version, days idle, and "broken" when the Python a venv
                  was made with is gone (e.g. after reinstalling Homebrew).
  ${C}--venvs --rebuild --only <venv> --apply${N}
                  Recreate it with the same Python version and the packages
                  it had (needs the network). The old one comes back if it fails.
  ${C}--venvs --remove --only <env> --apply${N}
                  Move an environment to the Trash.
  Conda's package downloads are cleaned at --safe; conda, Poetry and Pipenv
  environments can be moved to a drive with --link.

${B}OTHER${N}
  ${C}--apply${N}        Actually do it. Without this, everything is a dry run.
  ${C}--yes${N}          Confirm level 4 destructive operations.
  ${C}--status${N}       Free space + link health, one screen.
  ${C}--log${N}          What macstorage changed, newest last: every run that deleted,
                  moved, rebuilt or uninstalled something, from the terminal
                  or the Mac app, with its output. ${C}--log --all${N} prints it all.
                  Scans and dry runs are not logged.
  ${C}--install${N}      Add a 'macstorage' command to ~/.zshrc.
  ${C}--no-report${N}    Skip writing a report file.
  ${C}-h, --help${N}     This text.
  ${C}-V, --version${N}  Print version and exit.

${B}NOT SURE WHAT TO RUN?${N}
  ${B}Disk is full, just fix it${N}
      macstorage --deep              ${D}# review${N}
      macstorage --deep --apply      ${D}# do it${N}

  ${B}Nervous, want the reversible stuff only${N}
      macstorage --junk --apply

  ${B}You want to see and approve every single item${N}
      macstorage --pick

  ${B}It filled up again a month later${N}
      macstorage --apply             ${D}# caches always come back${N}
      macstorage --find              ${D}# then look for one-off junk${N}

  ${B}You have an external SSD and want this to stop happening${N}
      macstorage --deep --apply
      macstorage --apply --link /Volumes/YourDrive

  ${B}Something broke after unplugging the drive${N}
      macstorage --doctor --apply

${B}BEFORE RUNNING --apply${N}
  Quit the apps you're cleaning (browsers, editors, Slack, Adobe). Open apps
  hold their caches open and will silently rewrite them.

${B}WHAT THIS WILL NEVER DELETE${N}
  Documents, Photos, Music, Downloads, Desktop, app settings, browser profiles,
  saved passwords, iPhone backups, or anything outside the manifest printed by
  --pick. It collects no data, and makes no network connections except
  --venvs --rebuild, which downloads the packages an environment had.

${B}FILES${N}
  ~/.config/macstorage/config          remembered --link target
  ~/.config/macstorage/report-*.txt    last 10 reports
  ~/Library/Logs/macstorage/macstorage.log
                                       what was changed (also in Console.app)
EOF
}

#--- args ----------------------------------------------------------------------
parse_args(){
while [ $# -gt 0 ]; do
  case "$1" in
    --apply)      APPLY=1 ;;
    --junk)       LEVEL=1; LEVEL_SET=1 ;;
    --safe)       LEVEL=2; LEVEL_SET=1 ;;
    --deep)       LEVEL=3; LEVEL_SET=1 ;;
    --max)        LEVEL=4; LEVEL_SET=1 ;;
    --level)      LEVEL="${2:-2}"; LEVEL_SET=1; shift ;;
    --yes)        CONFIRM=1 ;;
    --pick|-i)    PICK=1; WRITE_REPORT=0 ;;
    --find)       FIND=1; WRITE_REPORT=0 ;;
    --docker)     DOCKER_INFO=1; WRITE_REPORT=0 ;;
    --json)       JSON=1; WRITE_REPORT=0 ;;
    --apps)       APPS=1; WRITE_REPORT=0 ;;
    --system)     SYSTEM=1 ;;
    --uninstall)  [ -n "${2:-}" ] || { printf '%s--uninstall needs the path of an app%s\n' "$R" "$N"; exit 2; }
                  UNINSTALL="$2"; shift ;;
    --only)       [ -n "${2:-}" ] || { printf '%s--only needs a path%s\n' "$R" "$N"; exit 2; }
                  ONLY[ONLY_COUNT]="$2"; ONLY_COUNT=$((ONLY_COUNT+1)); shift ;;
    --link)       DO_LINK=1; LINK_ROOT="${2:-}"; shift ;;
    --link=*)     DO_LINK=1; LINK_ROOT="${1#*=}" ;;
    --doctor)     DOCTOR=1; DO_LINK=1 ;;
    --unlink)     UNLINK=1 ;;
    --links)      LINKS=1; WRITE_REPORT=0 ;;
    --venvs)      VENVS=1; WRITE_REPORT=0 ;;
    --dev)        DEV=1; WRITE_REPORT=0 ;;
    --drives)     DRIVES=1; WRITE_REPORT=0 ;;
    --rebuild)    VENV_ACTION=rebuild ;;
    --remove)     VENV_ACTION=remove ;;
    --status)     STATUS=1; WRITE_REPORT=0 ;;
    --log)        SHOW_LOG=1; WRITE_REPORT=0 ;;
    --all)        LOG_ALL=1 ;;
    --install)    INSTALL=1; WRITE_REPORT=0 ;;
    --erase-sims) ERASE_SIMS=1 ;;
    --no-report)  WRITE_REPORT=0 ;;
    -V|--version) echo "macstorage $VERSION"; exit 0 ;;
    -h|--help)    usage; exit 0 ;;
    *) printf '%sunknown flag:%s %s\n\n' "$R" "$N" "$1"; echo "Run: macstorage --help"; exit 2 ;;
  esac
  shift
done
case "$LEVEL" in
  1|2|3) ;;
  4) ERASE_SIMS=1 ;;
  *) printf '%sinvalid level:%s %s  (use 1-4, or --junk / --safe / --deep / --max)\n' "$R" "$N" "$LEVEL"; exit 2 ;;
esac
}

#--- saved config ----------------------------------------------------------------
# A --link target given on the command line is remembered; otherwise the last
# remembered one is used.
load_config(){
  # Reports list every path, app and drive: for this account only (see umask
  # in macstorage()); chmod repairs a folder an older version made 755.
  mkdir -p "$CFG_DIR" && chmod 700 "$CFG_DIR" 2>/dev/null
  if [ -n "$LINK_ROOT" ]; then
    case "$LINK_ROOT" in *$'\n'*) printf '%s--link: a drive path cannot contain a line break%s\n' "$R" "$N"; exit 2 ;; esac
    case "$LINK_ROOT" in /*) ;; *) LINK_ROOT="$PWD/$LINK_ROOT" ;; esac
    LINK_ROOT="${LINK_ROOT%/}"; printf 'LINK_ROOT=%s\n' "$LINK_ROOT" > "$CFG_FILE"
  elif [ -f "$CFG_FILE" ]; then
    # Read as data, never run: a drive name is free text, and one called
    # "Backup$(…)" or just "My Passport" broke the old `. config`. This also
    # reads the unquoted line 1.0 and 1.1 wrote. Absolute paths only.
    LINK_ROOT=$(sed -n '/^LINK_ROOT=/{s///;p;q;}' "$CFG_FILE")
    case "$LINK_ROOT" in \"*\") LINK_ROOT="${LINK_ROOT#\"}"; LINK_ROOT="${LINK_ROOT%\"}" ;; esac
    case "$LINK_ROOT" in /*) ;; *) LINK_ROOT="" ;; esac
  fi
  DEVCACHE="${LINK_ROOT:+$LINK_ROOT/devcache}"
}
