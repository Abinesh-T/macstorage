# shellcheck shell=bash
section "programming tools (--dev)"
fixture
blob(){ mkdir -p "$1"; head -c "${2:-200000}" /dev/urandom > "$1/blob"; }
blob "$SANDBOX/.nvm/versions/node/v18.20.8"
blob "$SANDBOX/.nvm/versions/node/v22.21.1"
mkdir -p "$SANDBOX/.nvm/alias"; echo 22 > "$SANDBOX/.nvm/alias/default"
blob "$SANDBOX/.pyenv/versions/3.12.4"
blob "$SANDBOX/jdks/zulu-17.jdk/Contents/Home"
mkdir -p "$SANDBOX/.jenv/versions"
ln -s "$SANDBOX/jdks/zulu-17.jdk/Contents/Home" "$SANDBOX/.jenv/versions/17"
ln -s "$SANDBOX/jdks/zulu-17.jdk/Contents/Home" "$SANDBOX/.jenv/versions/17.0.15"
echo 17 > "$SANDBOX/.jenv/version"
blob "$SANDBOX/brew/Cellar/python@3.13/3.13.5"
blob "$SANDBOX/.android/avd/Pixel_8.avd"
mkdir -p "$SANDBOX/Library/Caches/Yarn"           # empty: must not be listed
rm -f "$SANDBOX/Library/Caches/Yarn/pkg"
blob "$SANDBOX/Library/pnpm/store"

out=$(BREW_PREFIXES="$SANDBOX/brew" run --dev --json)
if command -v python3 >/dev/null; then
  msg=$(printf '%s' "$out" | python3 -c '
import json, sys
tools = {t["id"]: t for t in json.load(sys.stdin)["tools"]}
items = lambda t: {i["n"]: i for i in tools[t]["items"]}
assert list(tools) == ["python", "node", "java", "android", "xcode"], list(tools)   # in order, only those found
node = items("node")
assert node["v22.21.1"]["note"] == "nvm · default", node["v22.21.1"]
assert node["v18.20.8"]["note"] == "nvm", node["v18.20.8"]
assert node["npm cache"]["free"] > 0, node["npm cache"]           # a manifest row: deletable
assert node["pnpm store"]["free"] == 0, node["pnpm store"]        # not a manifest row
assert "Yarn cache" not in node, "an empty cache is listed"
py = items("python")
assert py["3.12.4"]["note"] == "pyenv" and py["python@3.13 3.13.5"]["note"] == "Homebrew", py
java = [i for i in tools["java"]["items"] if i["k"] == "runtime"]
assert [j["n"] for j in java] == ["zulu-17"], java                # one JDK, named once
assert java[0]["note"].startswith("jenv · default"), java[0]
assert items("android")["Pixel_8"]["k"] == "device", tools["android"]
' 2>&1)
  check "--dev lists runtimes, SDKs and caches by language" $? "$msg"
fi
hasnt "$out" '"ruby"';                    check "a language with nothing installed is left out" $? "$out"

out=$(run --dev --json)
hasnt "$out" 'python@3.13';               check "Homebrew runtimes come from the brew prefixes only" $? "$out"

# The first run made ~/.config/macstorage; count from here.
before=$(find "$SANDBOX" | wc -l)
out=$(BREW_PREFIXES="$SANDBOX/brew" run --dev)
has "$out" "v22.21.1";                    check "--dev also prints a listing" $? "$out"
has "$out" "Node.js";                     check "grouped by language" $? "$out"
[ "$(find "$SANDBOX" | wc -l)" = "$before" ]; check "--dev changes nothing" $?
[ ! -e "$SANDBOX/Library/Logs/macstorage/macstorage.log" ]; check "--dev is not logged" $?
