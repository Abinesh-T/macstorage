# shellcheck shell=bash
#===============================================================================
# dev — --dev: the programming tools on this Mac, grouped by language
#
# For each language: the runtime versions installed (nvm, pyenv, rbenv, jenv,
# Homebrew…), its SDKs and emulators, and its caches and package stores, each
# with its size. A language with nothing found is left out. Changes nothing:
# a cache that is also a manifest row is marked deletable, and the app deletes
# it through `--apply --only`, so this adds no new way to delete anything.
#
# Python's virtual environments are listed by --venvs; the app shows both.
#===============================================================================

# id|label, in the order they are shown.
DEV_TOOLS=(
  "python|Python"
  "node|Node.js"
  "java|Java & Kotlin"
  "android|Android"
  "flutter|Flutter & Dart"
  "xcode|Xcode & iOS"
  "ruby|Ruby"
  "go|Go"
  "rust|Rust"
  "php|PHP"
)

# Caches and package stores: tool|path|label. Paths that do not exist or are
# empty are skipped; a relocated folder is listed through its link. A whole
# folder (~/.gradle) comes before the parts of it that can be deleted, and a
# total counts each byte once (the app sums only items not inside another).
dev_caches(){
  local cs="$H/Library/Developer"
  cat <<EOF
python|$H/Library/Caches/pip|pip cache
python|$H/.cache/pip|pip cache
python|$H/.cache/uv|uv cache
python|$H/Library/Caches/pypoetry/cache|Poetry cache
python|$H/Library/Caches/pypoetry/artifacts|Poetry downloads
python|$H/Library/Caches/pypoetry/virtualenvs|Poetry environments
python|$H/.local/share/virtualenvs|Pipenv environments
${CONDA_BASE:+python|$CONDA_BASE/pkgs|Conda package cache}
node|$H/.npm|npm folder
node|$H/.npm/_cacache|npm cache
node|$H/.npm/_npx|npx installs
node|$H/Library/Caches/Yarn|Yarn cache
node|$H/Library/pnpm/store|pnpm store
node|$H/.node-gyp|node-gyp headers
node|$H/Library/Caches/typescript|TypeScript cache
node|$H/Library/Caches/ms-playwright|Playwright browsers
java|$H/.gradle|Gradle home
java|$H/.gradle/caches|Gradle caches
java|$H/.gradle/wrapper/dists|Gradle versions
java|$H/.gradle/daemon|Gradle daemon logs
java|$H/.m2|Maven folder
java|$H/.m2/repository|Maven repository
android|$H/Library/Caches/Google/AndroidStudio|Android Studio cache
flutter|$H/.pub-cache|Pub packages
flutter|$H/.dartServer|Dart analysis cache
xcode|$cs/Xcode/DerivedData|Build data (DerivedData)
xcode|$cs/Xcode/Archives|App archives
xcode|$cs/Xcode/iOS DeviceSupport|iOS device support
xcode|$cs/Xcode/watchOS DeviceSupport|watchOS device support
xcode|$cs/CoreSimulator/Devices|Simulators
xcode|$cs/CoreSimulator/Caches|Simulator caches
xcode|$cs/XCTestDevices|Test devices
xcode|$H/Library/Caches/com.apple.dt.Xcode|Xcode cache
xcode|$H/Library/Caches/CocoaPods|CocoaPods cache
ruby|$H/.gem|Gems
go|$H/go/pkg/mod|Go modules
go|$H/Library/Caches/go-build|Go build cache
rust|$H/.cargo/registry|Cargo registry
php|$H/Library/Caches/composer|Composer cache
EOF
}

# Homebrew formulae that are runtimes: tool|formula glob.
DEV_BREW=(
  "python|python@*" "node|node" "node|node@*" "java|openjdk" "java|openjdk@*" "java|kotlin"
  "ruby|ruby" "ruby|ruby@*" "go|go" "rust|rust" "php|php" "php|php@*" "flutter|dart"
)

# Where Homebrew and system-wide JDKs live. The MACSTORAGE_ seams replace them
# in tests, which must not list the machine's own runtimes.
brew_prefixes(){
  if [ -n "${MACSTORAGE_BREW_PREFIXES+x}" ]; then printf '%s\n' "$MACSTORAGE_BREW_PREFIXES" | tr ':' '\n' | sed '/^$/d'; return; fi
  printf '%s\n' /opt/homebrew /usr/local
}
system_jvms(){
  if [ -n "${MACSTORAGE_SYSTEM_JVMS+x}" ]; then printf '%s' "$MACSTORAGE_SYSTEM_JVMS"; return; fi
  printf '%s' /Library/Java/JavaVirtualMachines
}

# The home folder and each external disk: version managers sometimes live on
# a disk (NVM_DIR=/Volumes/SSD/.nvm), and the app does not see shell settings.
dev_roots(){
  printf '%s\n' "$H"
  local i; for ((i=0;i<EXT_COUNT;i++)); do printf '%s\n' "${EXT_VOLUMES[i]}"; done
}

#--- collecting ------------------------------------------------------------------

# Parallel arrays, one row per item found: tool, kind, name, path, note.
DV_T=(); DV_K=(); DV_N=(); DV_P=(); DV_O=(); DV_COUNT=0
DV_SEEN=$'\n'

# <tool> <kind> <path> <name> [note] -> records it, once per real folder (jenv
# lists one JDK under several names; a link and its target are one folder).
dev_add(){
  local real
  [ -e "$3" ] || return 0
  real=$(cd -P "$3" 2>/dev/null && pwd) || real="$3"
  case "$DV_SEEN" in *$'\n'"$real"$'\n'*) return 0 ;; esac
  DV_SEEN="$DV_SEEN$real"$'\n'
  DV_T[DV_COUNT]="$1"; DV_K[DV_COUNT]="$2"; DV_P[DV_COUNT]="$3"; DV_N[DV_COUNT]="$4"; DV_O[DV_COUNT]="${5:-}"
  DV_COUNT=$((DV_COUNT+1))
}

# <tool> <dir holding one folder per version> <manager> [default version]
dev_versions(){
  local d v note
  for d in "$2"/*; do
    [ -d "$d" ] || continue
    v=$(basename "$d"); note="$3"
    [ -n "${4:-}" ] && case "${v#v}" in "${4#v}"|"${4#v}".*) note="$3 · default" ;; esac
    dev_add "$1" runtime "$d" "$v" "$note"
  done
}

# First line of a file, or nothing.
first_line(){ [ -f "$1" ] && head -1 "$1" 2>/dev/null | tr -d '[:space:]'; }

dev_collect(){
  local root b f t g d v sdk
  # Runtimes from version managers, per root.
  while IFS= read -r root; do
    for d in "$root/.nvm" "$root/nvm"; do
      dev_versions node "$d/versions/node" nvm "$(first_line "$d/alias/default")"
    done
    dev_versions python "$root/.pyenv/versions" pyenv "$(first_line "$root/.pyenv/version")"
    dev_versions ruby "$root/.rbenv/versions" rbenv "$(first_line "$root/.rbenv/version")"
    dev_versions ruby "$root/.rvm/rubies" rvm
    dev_versions java "$root/.sdkman/candidates/java" SDKMAN
    dev_versions rust "$root/.rustup/toolchains" rustup
    for d in "$root/flutter" "$root/development/flutter" "$root/fvm/versions"/*; do
      [ -x "$d/bin/flutter" ] && dev_add flutter sdk "$d" "Flutter SDK $(first_line "$d/version")"
    done
    for d in "$root/Library/Android/sdk" "$root/Android/sdk" "$root/Documents/Android/sdk"; do
      [ -d "$d/platform-tools" ] || [ -d "$d/platforms" ] || continue
      for sdk in system-images ndk platforms build-tools emulator sources; do
        dev_add android sdk "$d/$sdk" "SDK $sdk"
      done
    done
  done <<ROOTS
$(dev_roots)
ROOTS
  dev_versions node "$H/.volta/tools/image/node" Volta
  dev_versions node "$H/.local/share/fnm/node-versions" fnm
  dev_versions node "$H/Library/Application Support/fnm/node-versions" fnm
  dev_versions python "$H/.local/share/uv/python" uv
  # jenv names JDKs that live elsewhere; list each JDK it points at, once.
  v=$(first_line "$H/.jenv/version")
  for d in "$H/.jenv/versions"/*; do
    [ -L "$d" ] || continue
    t=$(readlink "$d"); f=$(printf '%s' "$t" | sed -n 's#.*/\([^/]*\)\.jdk/.*#\1#p')
    dev_add java runtime "$d" "${f:-$(basename "$d")}" "jenv$([ "$(basename "$d")" = "$v" ] && echo ' · default')"
  done
  for d in "$(system_jvms)"/*.jdk "$H/Library/Java/JavaVirtualMachines"/*; do
    dev_add java runtime "$d" "$(basename "$d" .jdk)" "JDK"
  done
  # Homebrew runtimes: Cellar/<formula>/<version>.
  while IFS= read -r b; do
    for f in "${DEV_BREW[@]}"; do
      t=${f%%|*}; g=${f#*|}
      for d in "$b/Cellar"/$g/*; do
        [ -d "$d" ] && dev_add "$t" runtime "$d" "$(basename "$(dirname "$d")") $(basename "$d")" Homebrew
      done
    done
  done <<PREFIXES
$(brew_prefixes)
PREFIXES
  # Android emulators, one each.
  for d in "$H/.android/avd"/*.avd; do
    dev_add android device "$d" "$(basename "$d" .avd)" "emulator"
  done
  # Caches and package stores.
  while IFS='|' read -r t d v; do
    [ -n "$t" ] && dev_add "$t" cache "$d" "$v"
  done <<CACHES
$(dev_caches)
CACHES
}

#--- output ----------------------------------------------------------------------

# Where an item is, for its note: on a drive through a link.
dev_where(){ [ -L "$1" ] && printf 'on %s' "$(readlink "$1")"; }

# {"tools":[{"id","label","items":[{"k","n","p","s","note","free"}]}]}
# free: bytes `--apply --only <p>` would free; 0 when the path is not a
# manifest row and so cannot be deleted from here.
dev_json(){
  local i e id label sep tsep="" where note bytes free
  dev_collect
  printf '{"tools":['
  for e in "${DEV_TOOLS[@]}"; do
    id=${e%%|*}; label=${e#*|}; sep=""
    for ((i=0;i<DV_COUNT;i++)); do
      [ "${DV_T[i]}" = "$id" ] || continue
      bytes=$(size_of "${DV_P[i]}")
      [ "$bytes" -gt 0 ] || continue
      if [ -z "$sep" ]; then
        printf '%s{"id":%s,"label":%s,"items":[' "$tsep" "$(json_str "$id")" "$(json_str "$label")"; tsep=","
      fi
      note="${DV_O[i]}"; where=$(dev_where "${DV_P[i]}")
      [ -n "$where" ] && note="${note:+$note · }$where"
      # A manifest row may free less than the folder holds (an age or
      # file rule), so what deleting frees is given on its own.
      free=0; manifest_entry "${DV_P[i]}" && free=$(row_size "$E_PATH" "$E_DAYS")
      printf '%s{"k":%s,"n":%s,"p":%s,"s":%s,"note":%s,"free":%s}' "$sep" "$(json_str "${DV_K[i]}")" \
        "$(json_str "${DV_N[i]}")" "$(json_str "${DV_P[i]}")" "$bytes" "$(json_str "$note")" "${free:-0}"
      sep=","
    done
    [ -n "$sep" ] && printf ']}'
  done
  printf ']}\n'
}

dev_list(){
  local i e id label any bytes
  dev_collect
  hdr "PROGRAMMING TOOLS"
  for e in "${DEV_TOOLS[@]}"; do
    id=${e%%|*}; label=${e#*|}; any=0
    for ((i=0;i<DV_COUNT;i++)); do
      [ "${DV_T[i]}" = "$id" ] || continue
      bytes=$(size_of "${DV_P[i]}")
      [ "$bytes" -gt 0 ] || continue
      [ "$any" = 1 ] || { sub "$label"; any=1; }
      printf '  %-10s %-8s %-28s %s%s%s\n' "$(human "$bytes")" "${DV_K[i]}" "${DV_N[i]}" \
        "$D" "$(tilde "${DV_P[i]}")${DV_O[i]:+  # ${DV_O[i]}}" "$N"
    done
  done
  printf '\n  %sDelete a cache with: macstorage --apply --only <path>   (manifest paths only)%s\n' "$D" "$N"
}

do_dev(){ if [ "$JSON" = 1 ]; then dev_json; else dev_list; fi; }
