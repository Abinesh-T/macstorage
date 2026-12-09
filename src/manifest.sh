# shellcheck shell=bash
#===============================================================================
# manifest — every path macstorage may touch. This file is the whole deletion
# surface: a path that is not listed here is never deleted.
#===============================================================================

# "<level>|<category>|<path>|<why>"
PURGEABLE=(
# --- junk -----------------------------------------------------------------
"1|junk|$H/.Trash|emptied trash"
"1|junk|$H/erl_crash.dump|erlang crash dump"
"1|junk|$H/Library/Application Support/com.docker.install/in_progress|abandoned Docker installer"
"1|junk|$H/Library/Application Support/GoogleUpdater/crx_cache|dead updater cache"
# Entry by entry (age 0: any age) rather than the whole folder, so that
# macstorage's own log of what it changed (log.sh) survives the cleanup.
"1|junk|$H/Library/Logs|app logs|0"
# --- chat / meeting apps (general users) ----------------------------------
"2|apps|$H/Library/Application Support/Slack/Cache|"
"2|apps|$H/Library/Application Support/Slack/Code Cache|"
"2|apps|$H/Library/Application Support/Slack/Service Worker/CacheStorage|"
"2|apps|$H/Library/Application Support/discord/Cache|"
"2|apps|$H/Library/Application Support/discord/Code Cache|"
"2|apps|$H/Library/Application Support/Microsoft/Teams/Cache|"
"2|apps|$H/Library/Application Support/Microsoft/Teams/Code Cache|"
"2|apps|$H/Library/Application Support/Spotify/PersistentCache|streamed audio cache"
"2|apps|$H/Library/Caches/com.spotify.client|"
"1|apps|$H/Library/Application Support/zoom.us/AutoUpdater|downloaded Zoom installers"
"2|apps|$H/Library/Caches/us.zoom.xos|"
"2|apps|$H/Library/Caches/com.microsoft.VSCode|"
# --- creative tools -------------------------------------------------------
"2|creative|$H/Library/Application Support/Adobe/Common/Media Cache Files|regenerated on next preview"
"2|creative|$H/Library/Application Support/Adobe/Common/Media Cache|"
"2|creative|$H/Library/Application Support/Adobe/Common/Peak Files|audio waveform cache"
"2|creative|$H/Library/Caches/Adobe|"
"2|creative|$H/Library/Caches/com.apple.FinalCut|"
# --- media / system caches ------------------------------------------------
"2|media|$H/Library/iTunes/iPhone Software Updates|.ipsw firmware, 5-8 GB each, re-downloadable"
"2|media|$H/Library/Caches/com.apple.QuickLook.thumbnailcache|rebuilt on demand"
"2|media|$H/Library/Caches/com.apple.Safari/WebKitCache|"
"2|media|$H/Library/Caches/CloudKit|"
"1|media|$H/Library/Caches/com.apple.helpd|"
# --- node / js ------------------------------------------------------------
"2|node|$H/.npm/_npx|one-off npx installs, never reused"
"2|node|$H/.npm/_cacache|npm tarball cache, re-downloads on demand"
"2|node|$H/Library/Caches/Yarn|yarn cache"
"2|node|$H/Library/Caches/ms-playwright|browser test binaries"
"2|node|$H/.node-gyp|native build headers, re-downloaded"
"2|node|$H/Library/Caches/typescript|"
# --- xcode / ios ----------------------------------------------------------
"1|xcode|$H/Library/Developer/CoreSimulator/Caches|simulator scratch"
"1|xcode|$H/Library/Developer/XCTestDevices|test-runner scratch"
"1|xcode|$H/Library/Caches/com.apple.dt.Xcode|xcode scratch"
"2|xcode|$H/Library/Developer/Xcode/DerivedData|rebuilt on next build"
"2|xcode|$H/Library/Caches/CocoaPods|"
"3|xcode|$H/Library/Developer/Xcode/iOS DeviceSupport|recreated when a device reconnects"
"3|xcode|$H/Library/Developer/Xcode/watchOS DeviceSupport|recreated when a device reconnects"
# --- android / jvm --------------------------------------------------------
"1|android|$H/.gradle/daemon|gradle daemon logs"
"2|android|$H/.gradle/caches|re-downloads on next build"
"2|android|$H/.gradle/wrapper/dists|old gradle distributions"
"2|android|$H/.m2/repository|maven, full re-download"
# --- editors --------------------------------------------------------------
"1|editors|$H/Library/Application Support/Cursor/User/globalStorage/state.vscdb.backup|disposable copy of the state DB"
# name rule (see aged_entries): only the backup copy inside each workspace folder
"1|editors|$H/Library/Application Support/Code/User/workspaceStorage|backup copies of workspace state (state.vscdb.backup)|name:state.vscdb.backup"
"1|editors|$H/Library/Application Support/Cursor/User/workspaceStorage|backup copies of workspace state (state.vscdb.backup)|name:state.vscdb.backup"
"1|editors|$H/Library/Application Support/Windsurf/User/workspaceStorage|backup copies of workspace state (state.vscdb.backup)|name:state.vscdb.backup"
"1|editors|$H/Library/Application Support/Antigravity/User/workspaceStorage|backup copies of workspace state (state.vscdb.backup)|name:state.vscdb.backup"
"1|editors|$H/Library/Application Support/Kiro/User/workspaceStorage|backup copies of workspace state (state.vscdb.backup)|name:state.vscdb.backup"
"1|editors|$H/Library/Application Support/Trae/User/workspaceStorage|backup copies of workspace state (state.vscdb.backup)|name:state.vscdb.backup"
"2|editors|$H/Library/Application Support/Cursor/Cache|"
"2|editors|$H/Library/Application Support/Cursor/CachedData|"
"2|editors|$H/Library/Application Support/Cursor/CachedExtensionVSIXs|"
"2|editors|$H/Library/Application Support/Cursor/Code Cache|"
"2|editors|$H/Library/Application Support/Code/Cache|"
"2|editors|$H/Library/Application Support/Code/CachedData|"
"2|editors|$H/Library/Application Support/Code/CachedExtensionVSIXs|"
"2|editors|$H/Library/Application Support/Code/Code Cache|"
"2|editors|$H/Library/Application Support/Antigravity/Cache|"
"2|editors|$H/Library/Application Support/Antigravity/CachedData|"
"2|editors|$H/Library/Application Support/Antigravity/CachedExtensionVSIXs|"
"2|editors|$H/Library/Application Support/Windsurf/Cache|"
"2|editors|$H/Library/Application Support/Windsurf/CachedData|"
"2|editors|$H/Library/Application Support/Windsurf/CachedExtensionVSIXs|"
"2|editors|$H/Library/Application Support/Kiro/Cache|"
"2|editors|$H/Library/Application Support/Kiro/CachedData|"
"2|editors|$H/Library/Application Support/Kiro/CachedExtensionVSIXs|"
"2|editors|$H/Library/Application Support/Trae/Cache|"
"2|editors|$H/Library/Application Support/Trae/CachedData|"
"2|editors|$H/Library/Application Support/Trae/CachedExtensionVSIXs|"
"2|editors|$H/Library/Caches/Zed|"
"2|editors|$H/Library/Caches/JetBrains|"
# --- ai coding agents -----------------------------------------------------
# Caches and logs only. Sessions, settings and logins live in the state dirs
# listed in AI_TOOLS below; those are only removed once the tool itself is gone.
"1|agents|$H/.codex/log|Codex CLI debug log"
"1|agents|$H/.copilot/logs|Copilot CLI process logs"
"2|agents|$H/Library/Caches/claude-cli-nodejs|Claude Code MCP logs"
"2|agents|$H/.cache/opencode|opencode plugin cache, re-installed on launch"
# --- browsers -------------------------------------------------------------
"2|browsers|$H/Library/Caches/Google/Chrome|"
"2|browsers|$H/Library/Caches/Firefox|"
"2|browsers|$H/Library/Caches/com.brave.Browser|"
"2|browsers|$H/Library/Caches/com.microsoft.edgemac|"
"2|browsers|$H/Library/Caches/company.thebrowser.Browser|Arc"
"3|browsers|$H/Library/Application Support/Google/Chrome/OptGuideOnDeviceModel|on-device Gemini model; disable in chrome://settings or it returns"
# --- python / php ---------------------------------------------------------
"2|python|$H/Library/Caches/pip|"
"2|python|$H/.cache/pip|"
"2|python|$H/Library/Caches/composer|"
"2|python|$H/Library/Caches/pypoetry/cache|Poetry package cache"
"2|python|$H/Library/Caches/pypoetry/artifacts|Poetry downloads"
# --- macOS's own caches in the user's Library -------------------------------
# Named one by one: the age rule on ~/Library/Caches skips com.apple.* so that
# nothing of macOS's goes without having been looked at.
"3|system|$H/Library/Caches/com.apple.python|Python bytecode cache, rebuilt on next run"
"3|system|$H/Library/Caches/com.apple.tipsd|Tips app content, re-downloaded"
"3|system|$H/Library/Caches/com.apple.parsecd|Siri suggestions cache"
"3|system|$H/Library/Caches/com.apple.e5rt.e5bundlecache|compiled on-device models, rebuilt on demand"
"1|system|$H/Library/Application Support/CrashReporter|crash reporter records"
# --- other ----------------------------------------------------------------
"1|misc|$H/Library/Application Support/Claude/vm_bundles/warm|half-finished VM download"
"2|misc|$H/Library/Application Support/Claude/vm_bundles/claudevm.bundle/rootfs.img.zst|compressed copy; extracted .img already present"
"2|misc|$H/Library/Caches/Homebrew|"
"2|misc|$H/.dartServer|dart analysis server cache, rebuilds"
"2|misc|$H/Library/Caches/Google/AndroidStudio|"
)

# Split a PURGEABLE row into E_LEVEL, E_CAT, E_PATH, E_WHY and E_DAYS.
# E_DAYS is empty for an ordinary row (the whole path goes). When set, the row
# is an age rule: only what is inside E_PATH and untouched that long goes.
entry_fields(){
  local rest
  E_LEVEL="${1%%|*}"; rest="${1#*|}"
  E_CAT="${rest%%|*}";  rest="${rest#*|}"
  E_PATH="${rest%%|*}"; E_WHY="${rest#*|}"; E_DAYS=""
  [ "$E_WHY" = "$E_PATH" ] && E_WHY=""
  case "$E_WHY" in *"|"*) E_DAYS="${E_WHY##*|}"; E_WHY="${E_WHY%|*}" ;; esac
  return 0
}

# Age rules (see src/system.sh). A cache nobody has written for a month is not
# being used; a temp file idle for a week is what macOS itself clears.
CACHE_STALE_DAYS=30
TMP_STALE_DAYS=7
# "<level>|<folder under $HOME>|<suffix>": where apps keep state that rebuilds
# itself, named after their bundle identifier. An entry whose app is no longer
# installed, idle for ORPHAN_STALE_DAYS, becomes a level 3 row.
ORPHAN_STALE_DAYS=90
ORPHAN_DIRS=(
  "3|Library/Saved Application State|.savedState"
  "3|Library/HTTPStorages|"
  "3|Library/WebKit|"
)
# Backup copies apps leave beside their data (BAK_NAMES, in src/system.sh).
# One level 3 row per app folder under these roots. A copy must have sat
# untouched for BAK_STALE_DAYS, or only BAK_ORPHAN_DAYS when no installed app
# uses the folder any more. Documents, Desktop and project folders are never
# searched: a .bak there is a person's own file.
BAK_ROOTS=("Library/Application Support" "Library/Containers")
BAK_STALE_DAYS=90
BAK_ORPHAN_DAYS=30
# Everywhere else — the rest of the home folder, external disks, /usr/local,
# /opt, /Library, /Users/Shared — a backup copy may be a person's own file, so
# each one becomes its own row at level 4: listed by --pick and the Mac app,
# never ticked for you, and never removed by --apply at any level. Only copies
# of at least BAK_WIDE_MIN_KB that have sat untouched for BAK_STALE_DAYS, the
# largest BAK_WIDE_MAX of them.
BAK_WIDE_MIN_KB=1024
BAK_WIDE_MAX=200

# The same search over folders that hold settings, logins and documents.
# Never deleted: --find lists them so a person can decide.
ORPHAN_REPORT=(
  "0|Library/Application Support|"
  "0|Library/Containers|"
  "0|Library/Preferences|.plist"
)

# Rows added for every external disk that is plugged in (see add_volumes).
# @VOL@ is the disk's mount point, @UID@ the user's numeric id. Only these
# literal locations: nothing else on an external disk is ever deleted.
VOLUME_PURGEABLE=(
  "1|external|@VOL@/.Trashes/@UID@|this disk's Trash"
  "2|external|@VOL@/.pnpm-store|pnpm store, re-downloads on demand"
)
# Caches that --link points at the external disk through settings rather than
# links, so no path under $HOME leads to them. @DEVCACHE@ is the --link target.
DEVCACHE_PURGEABLE=(
  "2|external|@DEVCACHE@/homebrew|Homebrew downloads and logs"
  "2|external|@DEVCACHE@/pip|pip cache"
  "2|external|@DEVCACHE@/chrome-cache|Chrome disk cache"
)

CAT_ORDER=(junk apps browsers creative media node xcode android editors agents python misc system backups external leftovers)
cat_label(){ case "$1" in
  junk)     echo "Junk — zero cost to delete" ;;
  apps)     echo "Chat & meeting apps" ;;
  creative) echo "Adobe / creative tools" ;;
  media)    echo "Photos, iOS updates, thumbnails" ;;
  node)     echo "Node / JavaScript" ;;
  xcode)    echo "Xcode / iOS" ;;
  android)  echo "Android / JVM" ;;
  editors)  echo "Editors" ;;
  agents)   echo "AI coding agents" ;;
  browsers) echo "Browsers" ;;
  python)   echo "Python / PHP" ;;
  misc)     echo "Other" ;;
  external) echo "External disks" ;;
  backups)  echo "Old backup copies (.bak .old .backup .orig)" ;;
  system)   echo "System data — stale caches and temp files" ;;
  leftovers) echo "Uninstalled apps and AI tools — leftover data" ;;
esac; }

# Folders --link may move to the external drive and symlink back.
# "<path>|<name under devcache>|<label>|<busy pattern>"
# The busy pattern (pgrep -f) names the program that writes the folder; a
# folder is never moved while it runs, as the copy would miss its writes.
# Each holds downloads or build output the tool can fetch or rebuild, so a
# drive that disappears costs a re-download, never lost work.
RELOCATABLE=(
  "$H/Library/Developer/Xcode/DerivedData|DerivedData|Xcode build output|Xcode.app/Contents/MacOS/Xcode"
  "$H/Library/Developer/Xcode/Archives|Xcode-Archives|Xcode archives|Xcode.app/Contents/MacOS/Xcode"
  "$H/Library/Developer/Xcode/iOS DeviceSupport|iOS-DeviceSupport|iOS device symbols|Xcode.app/Contents/MacOS/Xcode"
  "$H/Library/Developer/CoreSimulator/Devices|CoreSimulator-Devices|iOS simulators|Simulator.app/Contents/MacOS/Simulator"
  "$H/.android/avd|android-avd|Android emulators|qemu-system"
  "$H/.gradle|gradle|Gradle caches|GradleDaemon"
  "$H/.m2|m2|Maven repository|"
  "$H/.pub-cache|pub-cache|Dart / Flutter packages|"
  "$H/.npm|npm|npm cache|"
  "$H/Library/Caches/Yarn|yarn|Yarn cache|"
  "$H/Library/pnpm/store|pnpm-store|pnpm store|"
  "$H/.cache/uv|uv|uv cache|"
  "$H/Library/Caches/CocoaPods|CocoaPods|CocoaPods cache|"
  "$H/.cargo/registry|cargo-registry|Rust crates|"
  "$H/go/pkg/mod|go-modules|Go modules|"
)

# "<name>|<probes>|<state dir>"   one row per state dir
# probes: comma-separated cli:<binary> / app:<bundle>; the tool counts as
# installed if any one resolves. State dirs hold sessions, settings and logins,
# so a row is only ever deletable once the tool is gone AND the dir has sat
# idle for AI_TOOL_STALE_DAYS (see add_leftovers).
AS="$H/Library/Application Support"
AI_TOOLS=(
  # --- agent CLIs
  "Claude Code|cli:claude|$H/.claude"
  "Codex CLI|cli:codex|$H/.codex"
  "Gemini CLI|cli:gemini,cli:agy,app:Antigravity.app|$H/.gemini"   # shared with Antigravity
  "GitHub Copilot CLI|cli:copilot|$H/.copilot"
  "opencode|cli:opencode|$H/.local/share/opencode"
  "Auggie|cli:auggie|$H/.augment"
  "Qwen Code|cli:qwen|$H/.qwen"
  # --- AI IDEs
  "Cursor|app:Cursor.app|$AS/Cursor"
  "Cursor|app:Cursor.app,cli:cursor-agent|$H/.cursor"
  "VS Code|app:Visual Studio Code.app|$AS/Code"
  "VS Code|app:Visual Studio Code.app,cli:code|$H/.vscode"
  "Windsurf|app:Windsurf.app|$AS/Windsurf"
  "Windsurf|app:Windsurf.app|$H/.codeium/windsurf"
  "Windsurf|app:Windsurf.app|$H/.windsurf"
  "Antigravity|app:Antigravity.app,cli:agy|$AS/Antigravity"
  "Antigravity|app:Antigravity.app,cli:agy|$H/.antigravity"
  "Kiro|app:Kiro.app|$AS/Kiro"
  "Kiro|app:Kiro.app,cli:kiro-cli|$H/.kiro"
  "Trae|app:Trae.app|$AS/Trae"
  "Trae|app:Trae.app|$H/.trae"
  "Zed|app:Zed.app|$AS/Zed"
)
AI_TOOL_STALE_DAYS=90
# Where app bundles are looked up. MACSTORAGE_APP_DIRS is the test seam: it
# replaces the list and turns off the Spotlight fallback, so the suite never
# sees the host's real apps.
APP_DIRS=("/Applications" "$H/Applications")
[ -n "${MACSTORAGE_APP_DIRS:-}" ] && APP_DIRS=("$MACSTORAGE_APP_DIRS")

# "<level>|<path relative to $HOME>": where an app leaves files. @ID@ is its
# bundle identifier, @NAME@ its name without ".app". Matches are exact: no
# wildcards, no "starts with". Level 2 regenerates on next launch (caches,
# logs, window state); level 3 is settings, logins and saved data, which do not.
APP_LEFTOVERS=(
  "3|Library/Application Support/@ID@"
  "3|Library/Application Support/@NAME@"
  "2|Library/Caches/@ID@"
  "2|Library/Caches/@ID@.ShipIt"
  "2|Library/Caches/@NAME@"
  "3|Library/Preferences/@ID@.plist"
  "2|Library/Saved Application State/@ID@.savedState"
  "3|Library/Containers/@ID@"
  "3|Library/Application Scripts/@ID@"
  "2|Library/HTTPStorages/@ID@"
  "3|Library/HTTPStorages/@ID@.binarycookies"
  "2|Library/WebKit/@ID@"
  "3|Library/Cookies/@ID@.binarycookies"
  "2|Library/Logs/@ID@"
  "2|Library/Logs/@NAME@"
  "3|Library/LaunchAgents/@ID@.plist"
)

# "<bundle id>|<level>|<path relative to $HOME>": apps that keep their files
# under a name the table above cannot derive. A trailing * matches a version
# suffix only (AndroidStudio2024.3); everything else is literal. Folders shared
# with other tools (~/.android, the Android SDK, ~/.gradle) are left out.
APP_EXTRAS=(
  "com.google.android.studio|3|Library/Application Support/Google/AndroidStudio20*"
  "com.google.android.studio|2|Library/Caches/Google/AndroidStudio20*"
  "com.google.android.studio|2|Library/Logs/Google/AndroidStudio20*"
  "com.google.Chrome|3|Library/Application Support/Google/Chrome"
  "com.google.Chrome|2|Library/Caches/Google/Chrome"
  "com.microsoft.VSCode|3|Library/Application Support/Code"
  "com.microsoft.VSCode|3|.vscode"
  "com.docker.docker|3|Library/Group Containers/group.com.docker"
  "com.docker.docker|3|.docker"
)
