# macstorage

**Reclaim disk space on macOS. One bash file. No app, no account, no telemetry.**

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

**An explicit manifest, not a glob.** Every path is listed literally in the
script. There is no `rm -rf ~/Library/Caches/*`, no wildcard sweep, no
heuristic guessing. Read the `PURGEABLE` array and you have read the whole
program's deletion surface. It is about 70 lines.

**Risk tiers you opt into.**

| Level | Flag | What it removes | Cost if you're wrong |
|---|---|---|---|
| 1 | `--junk` | Trash, crash dumps, abandoned installers, stale logs | None |
| 2 | `--safe` *(default)* | Caches that re-download or rebuild | A slower next build or page load |
| 3 | `--deep` | Bulky re-downloadables (device support, AI models) | Minutes of re-downloading |
| 4 | `--max` | Simulator app data. Needs `--yes` as well as `--apply` | Loses simulator state |

**No network. No telemetry. No background agent.** The script makes no
outbound connections and installs nothing that runs on a timer. `grep -c curl
macstorage` returns zero.

**Never touched, at any level:** Documents, Desktop, Downloads, Photos, Music,
Mail, Messages, app preferences, browser profiles, saved passwords, SSH keys,
iPhone backups, or anything in `/System`. Items that are large but personal —
iPhone backups, old installers, stale `node_modules` — are reported by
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

**Clone and run** — no install step, it's one file

```bash
git clone https://github.com/abinesh-t/macstorage.git
cd macstorage && ./macstorage
```

Requires macOS and the stock `/bin/bash` (3.2). No dependencies.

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
macstorage --find           report large personal files, delete nothing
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

### Optional: move caches to an external drive

If your caches keep refilling the internal disk, `--link` relocates them and
symlinks them back:

```bash
macstorage --apply --link /Volumes/YourDrive
macstorage --doctor --apply     # repair links after unplugging the drive
macstorage --unlink             # move everything back
```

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
- **No deleting apps.** Use Finder.
- **No "speed up your Mac" claims.** Freeing disk space frees disk space.
- **No memory cleaning, no registry-equivalent, no startup optimisation.** Those
  are the features that make cleaner apps snake oil.
- **No `docker system prune --volumes`.** That deletes database volumes.
  `--docker` explains this rather than doing it.

---

## Contributing

Path suggestions are the most useful contribution — different setups have
different caches. Open an issue with the path, its typical size, and what
regenerates it. See [CONTRIBUTING.md](CONTRIBUTING.md).

Anything that deletes user data will be rejected. See [docs/SAFETY.md](docs/SAFETY.md)
for the rules a new manifest entry has to satisfy.

Found a path that destroys data? That's the highest-priority issue in this
project — see [SECURITY.md](SECURITY.md).

## License

GPL-3.0. You can use, modify and redistribute this freely. If you distribute a
modified version, you must publish your source under the same license — so it
can't be folded into a closed-source paid cleaner. See [LICENSE](LICENSE).
