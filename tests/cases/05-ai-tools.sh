# shellcheck shell=bash
section "ai agent CLIs and IDEs"
# PATH and the app dir are pinned so the host's real tools can't leak in.
#   codex   uninstalled, idle   -> leftover, removed at --deep
#   Cursor  uninstalled, idle   -> leftover, removed at --deep
#   qwen    uninstalled, recent -> kept (may just be off PATH)
#   gemini  installed,   idle   -> kept, reported by --find
#   Windsurf installed,  idle   -> kept, reported by --find
#   claude  installed,   recent -> kept
AS="$SANDBOX/Library/Application Support"
agent_fixture(){
  fixture
  mkdir -p "$SANDBOX"/.codex/log "$SANDBOX"/.claude/projects/demo "$SANDBOX"/.qwen "$SANDBOX"/.gemini \
           "$SANDBOX"/Library/Caches/claude-cli-nodejs \
           "$AS"/Cursor/User "$AS"/Cursor/Cache "$AS"/Windsurf/User "$SANDBOX"/Applications/Windsurf.app \
           "$SANDBOX"/.local/bin "$SANDBOX"/.local/share/claude/versions \
           "$SANDBOX"/npm/bin "$SANDBOX"/npm/lib/node_modules/@google/gemini-cli
  head -c 1000000 /dev/urandom > "$SANDBOX"/.codex/log/codex-tui.log
  head -c 1000000 /dev/urandom > "$SANDBOX"/Library/Caches/claude-cli-nodejs/mcp.log
  head -c 1000000 /dev/urandom > "$AS"/Cursor/Cache/blob
  echo "session" > "$SANDBOX"/.codex/state.sqlite
  echo "session" > "$SANDBOX"/.claude/projects/demo/session.jsonl
  echo "session" > "$SANDBOX"/.qwen/settings.json
  echo "session" > "$SANDBOX"/.gemini/settings.json
  echo "state"   > "$AS"/Cursor/User/state.vscdb
  echo "state"   > "$AS"/Windsurf/User/state.vscdb
  find "$SANDBOX"/.codex "$SANDBOX"/.gemini "$AS"/Cursor "$AS"/Windsurf -exec touch -t 202001010000 {} +
  echo "#!/bin/sh" > "$SANDBOX"/.local/share/claude/versions/2.0.0
  echo "#!/bin/sh" > "$SANDBOX"/.local/share/claude/versions/1.0.0
  ln -s "$SANDBOX"/.local/share/claude/versions/2.0.0 "$SANDBOX"/.local/bin/claude
  echo "#!/bin/sh" > "$SANDBOX"/npm/lib/node_modules/@google/gemini-cli/cli.js
  ln -s ../lib/node_modules/@google/gemini-cli/cli.js "$SANDBOX"/npm/bin/gemini
  chmod +x "$SANDBOX"/.local/share/claude/versions/* "$SANDBOX"/npm/lib/node_modules/@google/gemini-cli/cli.js
}
run_agents(){ PATH="$SANDBOX/.local/bin:$SANDBOX/npm/bin:/usr/bin:/bin" \
              MACSTORAGE_APP_DIRS="$SANDBOX/Applications" run "$@"; }

agent_fixture; out=$(run_agents --junk --no-report)
has   "$out" ".codex/log";        check "--junk lists agent logs" $?
hasnt "$out" "claude-cli-nodejs"; check "--junk excludes agent caches" $?

agent_fixture; out=$(run_agents --apply --no-report)
[ ! -e "$SANDBOX/.codex/log" ];                        check "--safe removes agent logs" $?
[ ! -e "$SANDBOX/Library/Caches/claude-cli-nodejs" ];  check "--safe removes agent caches" $?
[ ! -e "$AS/Cursor/Cache" ];                           check "--safe removes IDE caches" $?
[ -f "$SANDBOX/.codex/state.sqlite" ];                 check "--safe keeps leftover CLI data" $?
[ -f "$AS/Cursor/User/state.vscdb" ];                  check "--safe keeps leftover IDE data" $?
hasnt "$out" "is uninstalled";                         check "--safe does not list leftovers" $?

agent_fixture; out=$(run_agents --deep --no-report)
has "$out" "Codex CLI is uninstalled"; check "--deep dry run lists leftover CLI data" $?
has "$out" "Cursor is uninstalled";    check "--deep dry run lists leftover IDE data" $?
[ -f "$SANDBOX/.codex/state.sqlite" ]; check "--deep dry run deletes no leftovers" $?

agent_fixture; run_agents --deep --apply --no-report > /dev/null
[ ! -e "$SANDBOX/.codex" ];                            check "--deep removes data of an uninstalled CLI" $?
[ ! -e "$AS/Cursor" ];                                 check "--deep removes data of an uninstalled IDE" $?
[ -f "$SANDBOX/.qwen/settings.json" ];                 check "recently written data survives even if the CLI is missing" $?
[ -f "$SANDBOX/.gemini/settings.json" ];               check "idle data of an installed CLI survives" $?
[ -f "$AS/Windsurf/User/state.vscdb" ];                check "idle data of an installed IDE survives" $?
[ -f "$SANDBOX/.claude/projects/demo/session.jsonl" ]; check "data of a CLI in use survives" $?
[ -e "$SANDBOX/.local/share/claude/versions/2.0.0" ];  check "installed CLI builds survive" $?

agent_fixture
before=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
out=$(run_agents --find)
after=$(find "$SANDBOX" -type f | wc -l | tr -d ' ')
[ "$before" = "$after" ];                             check "--find deletes nothing" $?
has   "$out" "Codex CLI is uninstalled";              check "--find flags leftover CLI data" $?
has   "$out" "Cursor is uninstalled";                 check "--find flags leftover IDE data" $?
has   "$out" "Gemini CLI is installed but idle";      check "--find flags an idle installed CLI" $?
has   "$out" "npm uninstall -g @google/gemini-cli";   check "--find derives the npm uninstall command" $?
has   "$out" "Windsurf is installed but idle";        check "--find flags an idle installed IDE" $?
has   "$out" "rm -rf \"$SANDBOX/Applications/Windsurf.app\""; check "--find prints the app removal command" $?
hasnt "$out" "rm -rf \"$SANDBOX/.claude\"";           check "--find offers no command for a tool in use" $?
has   "$out" "versions/1.0.0";                        check "--find lists an old Claude Code build" $?
hasnt "$out" "rm -rf \"$SANDBOX/.local/share/claude/versions/2.0.0\""; check "--find never offers the live Claude Code build" $?
