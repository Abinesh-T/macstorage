# macstorage

**Reclaim disk space on macOS. One bash file. No app, no account, no telemetry.**

![The MacStorage app: disk usage, what is reclaimable per category, tick boxes and a Clean button](docs/app.png)

<sub>The optional Mac app, shown with sample sizes. The command line does everything it does.</sub>

macOS fills up with caches that no built-in tool will show you: Xcode build
artifacts, npm tarballs, Chrome's on-device AI model, Adobe media caches,
downloaded iPhone firmware. Apple's "Manage Storage" panel calls most of it
"Other" and offers nothing. The paid cleaner apps that do find it want a
subscription, run in the background, and ask for full disk access.

This is a single shell script. It shows you what it found, waits for you to
say yes, and deletes only things that regenerate.

```
$ macstorage --deep

== RECLAIM — L3 deep
   L1  pure garbage — zero cost
  2.6 GB     ~/Library/Application Support/com.docker.install/in_progress  # abandoned installer
  2.4 GB     ~/Library/.../Cursor/globalStorage/state.vscdb.backup         # disposable copy

   L2  rebuildable caches — re-download or rebuild on next use
  12.5 GB    ~/.npm/_cacache        # npm tarball cache, re-downloads on demand
  9.6 GB     ~/Library/Developer/Xcode/DerivedData   # rebuilt on next build
  3.6 GB     ~/Library/Caches/Yarn

   L3  bulky re-downloadables — automatic but slow to restore
  12.7 GB    ~/Library/Developer/Xcode/iOS DeviceSupport
  4.0 GB     ~/Library/.../Chrome/OptGuideOnDeviceModel  # on-device Gemini model

  Reclaimable at this level: 62.3 GB

Dry run. Nothing changed. To execute:
  macstorage --deep --apply
```

On the machine this was written for: **194 GB used → 84 GB used.** No data lost.

---

## Safety

This tool deletes files. Here is exactly how it avoids deleting the wrong ones.

**Dry run by default.** Every run prints what it would remove and stops.
Nothing is deleted without `--apply`. `--pick` requires you to type `yes`.

**An explicit manifest, not a glob.** Every path is listed literally in
[`src/manifest.sh`](src/manifest.sh). There is no `rm -rf ~/Library/Caches/*`,
no wildcard sweep, no heuristic guessing. Read the `PURGEABLE` array in that
one file and you have read the whole program's deletion surface.

**Risk tiers you opt into.**

| Level | Flag | What it removes | Cost if you're wrong |
|---|---|---|---|
| 1 | `--junk` | Trash, crash dumps, abandoned installers, stale logs | None |
| 2 | `--safe` *(default)* | Caches that re-download or rebuild | A slower next build or page load |
| 3 | `--deep` | Bulky re-downloadables (device support, AI models); data left by AI agent CLIs and IDEs you uninstalled | Minutes of re-downloading; old sessions and logins of a tool you removed |
| 4 | `--max` | Simulator app data. Needs `--yes` as well as `--apply` | Loses simulator state |

**No network. No telemetry. No background agent.** The script makes no
outbound connections and installs nothing that runs on a timer.
`grep -c curl "$(command -v macstorage)"` returns zero.

**Never touched, at any level:** Documents, Desktop, Downloads, Photos, Music,
Mail, Messages, app preferences, browser profiles, saved passwords, SSH keys,
iPhone backups, or anything in `/System`. Items that are large but personal —
iPhone backups, old installers, stale `node_modules`, AI agent CLIs and IDEs
that are installed but idle — are reported by
`--find`, which prints a delete command for you to run yourself and never acts.

**Idempotent.** Re-running is always safe. Already-deleted paths are skipped.

---

## Install

**Homebrew** (recommended — handles updates)

```bash
brew install abinesh-t/tap/macstorage
```

**One-line install**

```bash
curl -fsSL https://raw.githubusercontent.com/abinesh-t/macstorage/main/install.sh | bash
```

If piping to `bash` makes you uneasy — reasonable, given what this tool does —
download and read it first:

```bash
curl -fsSLO https://raw.githubusercontent.com/abinesh-t/macstorage/main/install.sh
less install.sh && bash install.sh
```

**Clone and run** — no install step

```bash
git clone https://github.com/abinesh-t/macstorage.git
cd macstorage && ./bin/macstorage
```

Requires macOS and the stock `/bin/bash` (3.2). No dependencies.

Homebrew and the installer both give you a single self-contained file, built
from the modules under `src/`. Each release attaches that file and its
checksum.

### Uninstall

Nothing is installed outside these paths, and no background agent is ever
registered:

```bash
rm -f ~/.local/bin/macstorage      # or: brew uninstall macstorage
rm -rf ~/.config/macstorage        # saved settings and past reports
```

If you used `--install` or `--link`, remove the marked blocks from `~/.zshrc`
(they're fenced with `# >>> macstorage`). If you relocated caches to an
external drive, run `macstorage --unlink` **first** to move them back.

---

## Usage

```
macstorage                  audit + dry run, changes nothing
macstorage --apply          delete the safe tiers
macstorage --deep --apply   include the bulky re-downloadables
macstorage --pick           interactive checklist, choose item by item
macstorage --uninstall APP  move an app and the files it left behind to the Trash
macstorage --find           report personal files and idle AI agent CLIs / IDEs, delete nothing
macstorage --docker         where Docker's disk image lives, and whether pruning helps
macstorage --status         free space and link health, one screen
macstorage --help           everything, with a "not sure what to run?" guide
```

### Interactive mode

`macstorage --pick` gives you a checklist grouped by application:

```
❯ [x] Node / JavaScript            18.2 GB
    [x] ~/.npm/_cacache                12.5 GB  npm tarball cache
    [x] ~/Library/Caches/Yarn           3.6 GB
  [-] Browsers                      5.8 GB
    [x] ~/Library/Caches/Google/Chrome  1.8 GB
    [ ] ...Chrome/OptGuideOnDeviceModel 4.0 GB  on-device Gemini model
────────────────────────────────────────────────────────────
 selected: 24.0 GB in 5 items
 ↑↓ move  space toggle  a all  n none  i invert  enter delete  q quit
```

`space` on a category header toggles everything under it. Low-risk tiers start
ticked; bulky ones start unticked. `enter` shows a summary and asks you to type
`yes`.

### Uninstall an app and what it left behind

Dragging an app to the Trash leaves its settings, caches and saved state in
`~/Library`. `--uninstall` removes both:

```bash
macstorage --apps                                    # installed apps, with sizes
macstorage --uninstall "/Applications/Foo.app"       # dry run: lists everything
macstorage --uninstall "/Applications/Foo.app" --apply
```

To keep the app and clear only some of what is linked to it — its cache, say —
name those files with `--only`:

```bash
macstorage --uninstall "/Applications/Foo.app" --only ~/Library/Caches/com.example.foo --apply
```

In the Mac app, click an app in the Uninstall Apps tab to open its linked
files, tick the ones to remove, and press Move to Trash; the app itself has no
tick box and only goes through Uninstall…, which takes everything with it.

Everything is **moved to the Trash, not deleted**, because an app's data does
not regenerate — you can drag it back until you empty the Trash. Linked files
are labelled **safe** (caches, logs, window state: rebuilt on next launch) or
**deep** (settings, logins, saved data). They come from three fixed sources in
`src/manifest.sh`: `APP_LEFTOVERS`, matched by exact bundle identifier or exact
app name; `APP_EXTRAS`, a short list for apps that use another folder name
(Android Studio, Chrome, VS Code, Docker); and commands on your PATH that are
links into the app bundle, such as `code` or `docker`. Apple's own apps, apps outside `/Applications` and
`~/Applications`, and apps that are running are refused. An app that needs an
administrator to remove (many App Store apps) is handed to Finder, which asks
for the password; if that is refused, the app and its data are left alone.

### Mac app

A native SwiftUI app for people who would rather not use a terminal. It shows
how full the disk is, a bar per category split by risk tier, and every item
behind it. Tick what you want gone — or pick Junk, Safe or Deep — press
**Clean…**, and confirm. A second tab, **Uninstall Apps**, lists your apps;
choosing one shows the app and every left-behind file before anything moves
to the Trash.

```bash
git clone https://github.com/abinesh-t/macstorage.git
cd macstorage && make app          # needs Xcode; builds dist/MacStorage.app
open dist/MacStorage.app
```

The app contains no cleanup logic of its own. It runs the same `macstorage`
script, bundled inside it: `--json` to scan, `--apply --only <path>` to
delete, and `--uninstall` for apps. `--only` refuses any path that is not in the manifest, so the app
cannot delete anything the command line couldn't. It makes no network
connections either.

It is built locally and ad-hoc signed, so it runs on the Mac that built it.
There is no downloadable, notarized build yet. If a category you expect is
missing, macOS may be hiding that folder: grant the app Full Disk Access in
System Settings > Privacy & Security.

### System data

macOS files a lot of what apps leave around under "System Data". Three things
target it:

- **Stale caches and temp files (Safe).** In `~/Library/Caches` and your
  per-user temp folders, entries nobody has written for 30 days (caches) or 7
  days (temp files) are removed. Anything newer, anything Apple's, and any
  folder with even one recently written file inside is left alone.
- **Leftover state of removed apps (Deep).** Window state and web storage named
  after an app that is no longer installed, idle for 90 days.
- **System files that belong to root (`--system`).** The system log archive,
  rotated logs, old crash reports, leftovers of macOS updates and Time Machine
  local snapshots. `macstorage --system` lists them with the exact command for
  each; `--system --apply` runs them after macOS asks for an administrator
  password. It is never part of a cleanup level, and in the Mac app it is its
  own tab with nothing ticked by default.
- **Commands that point at nothing.** A command in a folder on your PATH that
  is a link to an app or tool that is gone. In folders you own they are removed
  at the Junk level; in `/usr/local/bin`, which belongs to root, through
  `--system`. `/usr/bin`, `/bin` and the rest of the sealed system are never
  touched, and a link to an external disk that is not plugged in is kept.
- **Old backup copies (Deep).** `.bak`, `.old`, `.backup` and `.orig` files
  that apps left in `~/Library/Application Support` and `~/Library/Containers`,
  untouched for 90 days — or 30 days when no installed app uses that folder any
  more. One row per app folder, with a file count.
- **Backup copies everywhere else (Review).** The rest of your home folder,
  every external disk, `/usr/local`, `/opt`, `/Library` and `/Users/Shared`
  are searched for the same kinds of file, 1 MB or larger and untouched for 90
  days (skipping `node_modules`, `.git` and caches). These may be your own
  files, so each is listed on its own, unticked, in the Mac app and `--pick`,
  and no level — not even `--max` — removes them. Searching a large disk takes
  minutes the first time, so the result is reused for a day.
- **A report in `--find`** of what this tool will not delete for you: settings
  and documents of removed apps, large backup copies outside `~/Library`, and
  background items whose program is missing.

It is not a malware scanner and does not look for duplicate files.

### External disks

Any external disk that is plugged in is included automatically; nothing needs
configuring.

- **Cleanup** adds three things per disk: that disk's Trash, a pnpm store at
  its top level, and (if you use `--link`) the Homebrew, pip and Chrome caches
  that were pointed at it. Nothing else on an external disk is ever deleted.
- **Caches moved with `--link`** are cleaned as before, and are now counted
  against the external disk they live on rather than the internal one.
- **`--apps` / `--uninstall`** also cover `<disk>/Applications`. An app on an
  external disk goes to that disk's own Trash. If the same app is installed
  twice, only the copy you name is removed and its data in `~/Library` stays.
- **`--find`** lists old installers and files over 500 MB on each disk.
- **`--status`** and the Mac app show a usage bar per disk.

A disk counts as external when it is a writable volume under `/Volumes` that is
not part of the boot disk, so network shares and installer images are ignored.

### Python environments

```bash
macstorage --venvs                                           # every venv and conda env
macstorage --venvs --rebuild --only ~/code/shop/.venv --apply
macstorage --venvs --remove --only ~/code/old/.venv --apply  # to the Trash
```

`--venvs` finds virtual environments in your home folder and on external
disks, and conda environments. For each it shows the size, the Python version
and how long the project has been idle. A venv is **broken** when the Python
it was made with is gone, which happens after a Homebrew Python is removed or
Homebrew is reinstalled. Rebuild recreates it with the same Python version
and the packages it had, read from the venv itself (pinned versions, editable
installs kept). It uses `uv` when installed, else a matching `pythonX.Y`. The
Mac app's **Python** tab does the same.

Conda's package downloads are cleaned at `--safe`, and the unpacked packages
no environment uses with `conda clean`. Conda, Poetry and Pipenv environments
can be moved to a drive like the other folders below.

### Optional: move caches to an external drive

If your caches keep refilling the internal disk, `--link` relocates them and
symlinks them back:

```bash
macstorage --apply --link /Volumes/YourDrive
macstorage --doctor --apply     # repair links after unplugging the drive
macstorage --unlink             # move everything back
```

To move folders one at a time, use the Mac app's **External Drive** tab, or:

```bash
macstorage --links                                           # what can move, and where each is
macstorage --link /Volumes/YourDrive --only ~/.android/avd --apply
macstorage --unlink --only ~/.android/avd --apply            # bring it back
macstorage --doctor --only ~/.android/avd --apply            # relink a broken one
```

Folders that can move: Xcode build output, archives and device symbols, iOS
simulators, Android emulators, and the Gradle, Maven, Dart, npm, Yarn, pnpm,
uv, CocoaPods, Rust and Go download caches. A folder is not moved while the
program using it runs, or when the other disk has too little room; the copy
finishes before the original is deleted.

**Homebrew stays on the internal disk.** Homebrew runs its installs in a
macOS sandbox that cannot read external drives, so a Homebrew prefix or
download cache on one makes installs fail. `--link` no longer points
`HOMEBREW_CACHE` at the drive.

**This creates a dependency on that drive.** Xcode and Gradle builds fail while
it's unmounted. `--status` warns you when links are dangling. Some things are
deliberately *not* relocated because they corrupt if the drive disappears
mid-write — browser profiles, editor state databases, and anything under
`/Library/Developer` (signature-verified images mounted by a root daemon at
boot).

---

## What it deliberately does not do

- **No `/System` or SIP-protected paths.** Some caches are managed by macOS and
  cannot be removed even with `sudo`. The script doesn't try.
- **No uninstalling as part of a cleanup.** Removing an app is a separate,
  explicit command (`--uninstall`, below). No cleanup level ever does it.
- **No "speed up your Mac" claims.** Freeing disk space frees disk space.
- **No memory cleaning, no registry-equivalent, no startup optimisation.** Those
  are the features that make cleaner apps snake oil.
- **No `docker system prune --volumes`.** That deletes database volumes.
  `--docker` explains this rather than doing it.

---

## Project layout

```
bin/macstorage      entry point: loads the modules below, in order
src/
  manifest.sh       every path that may be deleted — the whole deletion surface
  core.sh           version, run state, terminal output
  fs.sh             sizes, disk usage, and purge(), the only function that deletes
  volumes.sh        external disks: which are plugged in, what on them is cleanable
  tools.sh          which AI tools are installed, and what uninstalled ones left
  system.sh         stale caches and temp files, state left by removed apps
  scan.sh           sizes the manifest once, for --pick and --json
  cli.sh            help text and flag parsing
  main.sh           dispatch and report capture
  commands/         one file per command: audit, reclaim, pick, admin,
                    uninstall, find, docker, link, status, selfinstall
scripts/build.sh    inlines the modules into dist/macstorage, the file that ships
app/                the SwiftUI Mac app (a Swift package)
  Sources/MacStorageKit/   models, engine service, dashboard state — no views
  Sources/MacStorage/      the views
scripts/build-app.sh       builds dist/MacStorage.app with the engine inside
tests/              run.sh, lib/ (harness), cases/ (one file per area)
Formula/            Homebrew formula
docs/               safety model, Homebrew and publishing notes
```

`make help` lists the developer tasks.

---

## Contributing

Path suggestions are the most useful contribution — different setups have
different caches. Open an issue with the path, its typical size, and what
regenerates it. See [CONTRIBUTING.md](CONTRIBUTING.md).

Anything that deletes user data will be rejected. See [docs/SAFETY.md](docs/SAFETY.md)
for the rules a new manifest entry has to satisfy.

Found a path that destroys data? That's the highest-priority issue in this
project — see [SECURITY.md](.github/SECURITY.md).

## License

GPL-3.0. You can use, modify and redistribute this freely. If you distribute a
modified version, you must publish your source under the same license — so it
can't be folded into a closed-source paid cleaner. See [LICENSE](LICENSE).
