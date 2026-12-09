# Changelog

All notable changes to this project are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versioning follows [SemVer](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.1] — 2026-12-09

A security release. Everyone on 1.0.0 or 1.1.0 should update: several of
these could delete files outside what macstorage meant to clean, or run code.
Each fix has a regression test.

### Security
- **Critical (1.1.0):** a file name containing a line break, in a folder
  macstorage cleans by age (app logs, caches, temporary files), could make
  `--apply` delete a folder next to where macstorage was started. Names are
  now read safely, names with a line break are skipped, and nothing is ever
  deleted outside the folder being cleaned
- **High:** the drive chosen with `--link` was saved in a way that ran its
  name as shell code on every later run, and the `~/.zshrc` block wrote it
  unquoted. A drive named with `$(…)` could run commands; a name with a
  space (`My Passport`) was forgotten, so `--unlink` refused. The setting is
  now read as plain text (old settings included) and `~/.zshrc` quotes it
- **High:** when a cache path was a link someone made by hand (to Documents,
  a project, another disk), `--apply` emptied whatever it pointed at. Only
  links into the drive folder `--link` made are emptied now; others are left
  alone and the run says so. `--unlink` leaves such links alone too
- `--find` suggested `rm "…"` commands that ran code from the file name when
  pasted. Suggestions now use single quotes, and control characters in names
  are printed as `?`
- The "in use" check read folder names as patterns, so a program running from
  a folder like `project (1)` was missed before a move or rebuild
- `--venvs --rebuild` passed package metadata to pip unchecked, so a package
  name could become a pip option (another package index). Values are checked
  and anything else is skipped with a warning
- Mac app: signed with the hardened runtime; the engine gets a minimal,
  fixed environment and starts in the home folder; `MACSTORAGE_BIN` works
  in debug builds only
- `~/.config/macstorage` (reports listing paths, apps and drives) is private
  to the account; report pruning no longer splits names with spaces; output
  can no longer add fake entries to the activity log; an app named `..app`
  is refused by `--uninstall`

### Changed
- Releases carry signed build attestations; `install.sh` verifies them when
  the GitHub CLI is signed in (`MACSTORAGE_SKIP_VERIFY=1` for older releases).
  `SHA256SUMS` lists only attached files, so `shasum -c` passes cleanly
- The release workflow pins every action to a commit, writes to the
  repository only in the publish job, publishes with `gh` as a draft first,
  and keeps no tokens on disk. Dependabot proposes action updates
- `SECURITY.md`, `--help` and the README now state the two exceptions:
  `--venvs --rebuild` downloads packages, and `--system --apply` acts as root
  through macOS's password dialog. The `--system` labels say what erasing the
  system log and Time Machine local snapshots removes
- The test suite no longer changes the real Chrome settings or simulators

## [1.1.0] — 2026-12-09

### Added
- The Mac app is released: a universal (Apple silicon and Intel) build is
  attached to each GitHub release and installs with
  `brew install --cask abinesh-t/tap/macstorage-app`. It has an icon now
- `--dev` lists the programming tools on the Mac by language — Python, Node.js,
  Java & Kotlin, Android, Flutter & Dart, Xcode & iOS, Ruby, Go, Rust, PHP:
  runtime versions from nvm, fnm, Volta, pyenv, uv, rbenv, rvm, jenv, SDKMAN,
  rustup and Homebrew, SDKs, emulators and caches, with sizes. Languages with
  nothing installed are left out. The Mac app's Python tab becomes a
  Programming tab with a sidebar of these languages; caches in the manifest
  can be deleted from it
- An activity log: every run that deletes, moves, rebuilds or uninstalls
  something is appended to `~/Library/Logs/macstorage/macstorage.log`, from
  the terminal or the Mac app, with its command, result and output. Scans
  and dry runs are not logged. `--log` prints the last entries, `--log --all`
  all of them; the app has an Activity Log window (⌘L) and a Show Log button
  on errors
- `--venvs` lists virtual environments (home and external disks) and conda
  environments with size, Python version and idle days, and marks a venv
  broken when its Python is gone. `--rebuild` recreates one with the same
  Python version and packages; `--remove` moves one to the Trash. The Mac app
  shows them under Programming › Python
- Conda's package downloads are cleaned at `--safe`, unused unpacked packages
  with `conda clean`, and the Poetry cache too. Conda, Poetry and Pipenv
  environments can be moved to an external drive
- The Mac app has an External Drive tab: each developer folder that can live
  on an external drive, where it is now, and Move to Drive / Move Back /
  Relink for one folder at a time. The tab is shown only while an external
  drive is plugged in, and appears or disappears as one is mounted or
  ejected. On the command line: `--links`, `--drives`, and `--only <folder>`
  with `--link`, `--unlink` or `--doctor`
- Android emulators, the pnpm store, the uv cache, Rust crates and Go modules
  can now be moved to the drive. Nothing is moved while the program using it
  runs or when the drive lacks room
- Backup copies outside `~/Library` (home, external disks, `/usr/local`,
  `/opt`, `/Library`, `/Users/Shared`) are listed one by one at a new review
  level: never ticked for you and never removed by any cleanup level. The
  search is cached for a day
- Old backup copies (`.bak`, `.old`, `.backup`, `.orig`) that apps left in
  `~/Library` are removed at `--deep`: after 90 days untouched, or 30 days
  when no installed app uses the folder
- Commands that are links to an app or tool that is gone are removed: at the
  junk level in folders the user owns, through `--system` in `/usr/local/bin`.
  `--find` lists them all. Links to an unplugged external disk are kept
- `--system` lists root-owned system files (log archive, rotated logs, crash
  reports, macOS update leftovers, Time Machine snapshots) with the exact
  command for each, and with `--apply` runs them after macOS asks for an
  administrator password. The Mac app has a System Files tab for it
- Cleanup now covers editors' `state.vscdb.backup` copies (junk) and a few of
  macOS's own caches in `~/Library/Caches` (deep)
- System data: a new category removes caches untouched for 30 days and temp
  files untouched for 7 days from `~/Library/Caches` and the per-user temp
  folders, and (at `--deep`) window and web state left by apps that are no
  longer installed
- `--find` reports removed apps' settings, background items whose program is
  missing, Time Machine local snapshots and admin-only system folders
- `--uninstall <app> --only <path>` keeps the app and moves only the named
  linked files (its cache, say) to the Trash. In the Mac app each row in
  Uninstall Apps opens to show the app's linked files with tick boxes
- Linked files are labelled safe or deep, and now include known apps' own
  folders (Android Studio, Chrome, VS Code, Docker) and commands that link
  into the app bundle
- External disks are included automatically: cleanup offers each plugged-in
  disk's Trash, its pnpm store and the caches `--link` pointed at it;
  `--apps` / `--uninstall` cover `<disk>/Applications`; `--find` lists old
  installers and large files per disk; `--status` and the Mac app show a bar
  per disk. `--json` gains `volumes` and a per-item `v` (the disk it is on)
- `--apps` lists installed apps; `--uninstall <App.app>` moves one app and the
  files it left in `~/Library` to the Trash (dry run without `--apply`). The
  Mac app has an Uninstall Apps tab for the same thing
- MacStorage, a native SwiftUI Mac app (`make app`): disk usage, a bar per
  category split by tier, per-item tick boxes, and a confirmed Clean. It runs
  the bundled script and holds no cleanup logic of its own
- `--json` prints the scan as JSON; `--only <path>` limits a run to chosen
  manifest paths and refuses any path outside the manifest
- Dry run ends with a bar per category; `--status` and the post-`--apply`
  summary show how full the disk is as a bar
- `--deep` removes data left behind by uninstalled AI agent CLIs (Claude Code,
  Codex, Gemini, Copilot, opencode, Auggie, Qwen Code) and AI IDEs (Cursor,
  VS Code, Windsurf, Antigravity, Kiro, Trae, Zed); also selectable in `--pick`
- `--find` reports AI agent CLIs and IDEs that are installed but idle for 90+
  days, with the uninstall command to copy, and old Claude Code builds
- "AI coding agents" manifest category: agent logs and caches (Codex, Copilot,
  Claude Code, opencode); editor caches for Windsurf, Kiro, Trae and Zed

### Safety
- `--system` is the only path that acts as an administrator: fixed literal
  commands, never part of a cleanup level, password asked by macOS itself
- Uninstalling one of two installed copies of an app keeps the shared data in
  `~/Library` instead of moving it to the Trash
- Uninstalling never deletes: the app and its data go to the Trash. Apple's
  apps, running apps and apps outside the Applications folders are refused,
  and no cleanup level uninstalls anything
- Leftover data is only listed when the tool is gone **and** its directory has
  been idle for 90 days; data of an installed tool is never deleted

### Changed
- A release tag now builds, tests and publishes the engine and the app, and
  updates the Homebrew formula and cask in the tap. The app is signed and
  notarized when Developer ID secrets are configured
- `~/Library/Logs` is cleared entry by entry instead of as a whole folder,
  so macstorage's own log survives the cleanup
- `--link` no longer points Homebrew's download cache at the drive: Homebrew
  installs run in a sandbox that cannot read external drives
- The app list, uninstall plans, `--system` and `--status` no longer run the
  cleanup searches first, so they start faster
- Sources are split into modules under `src/`, loaded by `bin/macstorage`.
  `scripts/build.sh` assembles the single self-contained file that ships;
  Homebrew builds it, and each release attaches it
- `install.sh` downloads the file attached to the latest release instead of a
  file from the `main` branch. `MACSTORAGE_VERSION` pins a release;
  `MACSTORAGE_BRANCH` is gone
- Tests are split into `tests/cases/` with a shared harness; `make check` runs
  them against both the sources and the built file

### Fixed
- A folder was marked in use when a file tool reading it had been started
  under a custom name; the check now reads the program's own name
- The Mac app could hide Move to Drive on a folder marked "in use" when the
  only process using it was another macstorage scan measuring its size
- Uninstalling an app that belongs to an administrator (App Store and `.pkg`
  installs) failed. The move is now handed to Finder, which asks for the
  password
- The uninstall confirmation showed an outlined icon that read as an empty
  tick box; it now shows each item's real icon
- A cache relocated with `--link` was counted as space to gain on the internal
  disk in the Mac app; it is now counted on its own disk
- Uninstall plan failed with a syntax error when an app's data contained a folder the user cannot read.
- Uninstall sizes no longer count the user's own folders that a sandboxed app's container links to.
- A failing command now exits non-zero when a report file is being written;
  the report pipeline used to hide the status
- `--level` with a value outside 1-4 is rejected instead of failing mid-run

## [1.0.0] — 2026-08-17

First public release.

### Added
- Tiered cleanup: `--junk`, `--safe` (default), `--deep`, `--max`
- `--pick` interactive checklist with per-item and per-category selection
- `--find` reports large personal files without deleting them
- `--docker` explains where Docker's disk image lives and whether pruning helps
- `--link` / `--doctor` / `--unlink` for relocating caches to an external drive
- `--status`, `--install`, `--version`
- Manifest covering developer tooling (npm, Yarn, pnpm, Gradle, Maven, Xcode,
  CocoaPods, pip, Homebrew) and general apps (Chrome, Firefox, Brave, Edge,
  Arc, Slack, Discord, Teams, Spotify, Zoom, Adobe, QuickLook, iOS firmware)
- Report files written to `~/.config/macstorage/`, last 10 retained

### Safety
- Dry run by default; deletion requires `--apply`
- `--max` additionally requires `--yes`
- Symlink-aware deletion preserves relocation links
- Refuses to touch symlinks when the target volume is unmounted
- No network access, no telemetry, no background agent
