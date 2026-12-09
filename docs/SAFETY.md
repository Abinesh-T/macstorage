# Safety model

This document is the contract. If a change to `macstorage` would violate
anything here, it doesn't get merged.

## The one rule

**Never delete anything the user cannot get back automatically.**

"Automatically" means the software recreates it without the user doing
anything beyond normal use — a rebuild, a re-download, a cache warm-up. If
restoring a file requires the user to remember something, find something, or
re-enter something, it is not eligible for automatic deletion.

## Admitting a new path to the manifest

A path may be added to `PURGEABLE` (in `src/manifest.sh`) only if **all** of these hold:

1. **It regenerates.** The owning application recreates it on next use, with no
   user intervention.
2. **It contains no user-authored content.** No documents, no configuration the
   user wrote, no credentials, no history the user might want.
3. **It is addressed literally.** No wildcards that could expand into unknown
   territory. `~/Library/Caches/Yarn` is fine; `~/Library/Caches/*` is not.
4. **It is inside `$HOME`.** System paths are off limits (see below).
5. **You know what owns it.** "It's big and I don't recognise it" is not a
   reason. If nobody can name the producing application, it goes in `--find`.

If a path is large and disposable but fails (2) — iPhone backups, old
installers, stale `node_modules` — it belongs in `--find`, which reports it and
prints a command for the user to run themselves.

## Tier assignment

| Tier | Test |
|---|---|
| **1** `--junk` | Deleting it has no observable effect at all. Trash, crash dumps, abandoned installers, logs. |
| **2** `--safe` | Worst case is a slower next operation. Package caches, build artifacts, browser caches. |
| **3** `--deep` | Restoring is automatic but slow or requires a large download. Device support, on-device models. |
| **4** `--max` | State is lost. Requires `--yes` in addition to `--apply`. |

When in doubt, assign the higher tier. A user annoyed that something wasn't
deleted is a much better outcome than a user who lost something.

## Hard exclusions

These are never touched at any level, and no PR will change that:

- `Documents`, `Desktop`, `Downloads`, `Movies`, `Music`, `Pictures`
- Photos and Music libraries
- `~/Library/Preferences` and application settings
- Browser **profiles** — history, cookies, passwords, extensions
  (browser *caches* are fine; the distinction is load-bearing)
- Editor state databases (`state.vscdb` and equivalents)
- `~/.ssh`, `~/.gnupg`, keychains, any credential store
- State directories of AI agent CLIs and IDEs that are **installed or recently
  used** (`~/.claude`, `~/.codex`, `~/Library/Application Support/Cursor`, ...)
  — see the one exception below
- `~/Library/Application Support/MobileSync` (iPhone backups)
- Anything under `/System`, or protected by SIP
- Anything under `/Library/Developer` — signature-verified disk images mounted
  by a root daemon at boot

## The one exception: leftovers of uninstalled AI tools

AI agent CLIs and IDEs leave their state directory behind when uninstalled —
sessions, settings, logins, often gigabytes of extensions. That data does not
regenerate, so it breaks the one rule; it is admitted at tier 3 anyway because
nothing is left to read it. Both guards must hold before a directory is listed:

1. **The tool is gone.** No binary on `PATH`, no app bundle in `/Applications`,
   `~/Applications`, or anywhere Spotlight knows about.
2. **The directory is idle.** No file in it written for 90 days. This covers a
   tool that is merely off `PATH` in the current shell (a different nvm
   version, say).

The tools and directories are a literal table (`AI_TOOLS`), not a scan. A tool
that is installed but idle is never touched; `--find` reports it.

## System data: age rules

Most manifest rows name one path that is deleted whole. A few rows are rules
instead: "inside this folder, only what has sat untouched for N days". They
exist because `~/Library/Caches` and the temp folders hold hundreds of entries
that cannot be listed one by one. Each rule is still a manifest row, so
`--only` and the Mac app validate it like any other, and a path *inside* the
folder is refused.

An entry is taken by an age rule only if all of these hold:

- it sits directly inside the rule's folder and belongs to the current user
- it is not a symlink and its name does not start with `com.apple.`
- no other manifest row covers it (that row's own tier decides)
- nothing inside it, at any depth, was written in the last N days

The rules: `~/Library/Caches` and the per-user cache folder at 30 days; the
per-user temp folder and `/private/tmp` at 7 days. The folders themselves are
never removed. Nothing here needs or asks for an administrator.

**Leftover state of removed apps** (`ORPHAN_DIRS`) covers only state that
rebuilds itself — saved window state, HTTP storage, WebKit data — at level 3.
An entry qualifies when its name is a bundle identifier, no installed app
shares its vendor prefix (`com.google` keeps everything from Google while any
Google app is installed), Spotlight knows no app by that identifier, and it
has been idle for 90 days. A removed app's settings, containers and
preferences (`ORPHAN_REPORT`) are only listed by `--find`: the same test gives
false positives there, and those files do not come back.

**Not attempted:** detecting malware or duplicate files. `--find` does flag
background items in `~/Library/LaunchAgents` whose program no longer exists,
which is what many removed apps and unwanted installers leave behind; it
reports them and deletes nothing.

## System files that belong to root

`--system` is the only code path that acts as an administrator. It is held to
its own rules:

1. **A fixed list of literal commands** (`ADMIN_TASKS` in
   `src/commands/admin.sh`): erase the system log archive, delete rotated logs
   in `/private/var/log`, delete system crash reports older than 7 days,
   delete downloaded macOS update folders and macOS installer apps, delete
   Time Machine local snapshots. Nothing found on disk is ever pasted into a
   command that runs as root.
2. **Never part of a cleanup level.** `--apply`, `--deep` and `--max` do not
   run it. It needs `--system --apply`, or a tick and a confirmation in the
   Mac app, where nothing is ticked by default.
3. **The exact command is shown first**, in the dry run and in the app.
4. **macOS asks for the password** in its own dialog. Cancelling it removes
   nothing.
5. **`--only` accepts task names, not paths.** Anything else is refused.
6. **Not recoverable.** Unlike `--uninstall`, these files are deleted, not
   moved to the Trash. They are logs and re-downloadable installers; losing
   the log archive means losing past diagnostic history.

The list also removes dangling command links from `/usr/local/bin`. That
command reads the folder itself while running as root, deletes only symlinks
whose target is missing, and skips a link whose target is on an external disk
that is not mounted. The same check, as the user, is a level 1 `dangling` rule
on command folders the user owns.

`/Library/Caches`, `/System` and anything protected by System Integrity
Protection are not on the list.

Two more things come from this area without needing an administrator: a few
of macOS's own caches in `~/Library/Caches`, named one by one at level 3, and
the `state.vscdb.backup` copies editors leave in each workspace folder, at
level 1.

**Backup copies** (`*.bak`, `*.old`, `*.backup`, `*.orig`) are a level 3 rule,
one row per app folder, under `BAK_ROOTS` only: `~/Library/Application Support`
and `~/Library/Containers`. A copy qualifies after 90 days untouched, or 30
days when no installed app appears to use the folder. That "no installed app"
test compares free-text folder names with app names, so it is only allowed to
shorten the wait, never to delete by itself. Folders starting `com.apple.` are
skipped. Nothing outside `BAK_ROOTS` is searched for deletion: a `.bak` in
Documents or a project is a person's own file, and `--find` only lists it.
These copies can be real work — an office suite keeps a `.bak` of each
document you edit — which is why the rule is opt-in at level 3 and waits
three months.

**Backup copies anywhere else** — the rest of `$HOME`, external disks,
`/usr/local`, `/opt`, `/Library`, `/Users/Shared` — get a fourth level,
*review*. Each file is its own row (largest 200, at least 1 MB, untouched 90
days, owned by the user; `node_modules`, `.git`, caches and Trash are not
searched). Review rows are never ticked by default, are in no preset, and the
tier loop in `reclaim` only runs levels 1–3, so `--apply` at any level,
`--max` included, never removes them. They go only when a person ticks one in
the Mac app or `--pick`, or names it with `--only`. A database dump called
`backup.bak` in a project is exactly the file this protects.

The search result is cached for a day in `~/.config/macstorage/backup-scan.tsv`
(`MACSTORAGE_BAK_CACHE_MIN`, 0 turns it off). `--only` checks a path against
that list and the file on disk before removing it.

## External disks

A plugged-in external disk widens the manifest by a fixed, literal set of
paths and nothing more:

- `<disk>/.Trashes/<uid>` — that disk's Trash, level 1
- `<disk>/.pnpm-store` — pnpm's store, level 2
- `<--link target>/homebrew`, `/pip`, `/chrome-cache` — level 2, and only when
  `--link` is configured and its target is on that disk

The rows are in `VOLUME_PURGEABLE` and `DEVCACHE_PURGEABLE` in
`src/manifest.sh`. They join the manifest at start-up, so `--only`, `--pick`
and the Mac app validate them exactly like any other entry: a path on an
external disk that is not one of these is refused. Projects, documents,
`.Spotlight-V100`, `.fseventsd` and `.DocumentRevisions-V100` are never touched.

A disk is treated as external only if it is a writable directory under
`/Volumes`, is not a symlink, is backed by a local `/dev/disk*` device, and is
not a slice of the boot disk. Discovery (`--find`) on these disks is read-only.

## Uninstalling apps

`--uninstall` is the one feature that removes things which do not regenerate:
an app and its settings, logins and saved data. It is held to different rules
from the cleanup tiers:

- An app owned by an administrator cannot be moved by this tool. It asks
  Finder to move it instead, and Finder asks for the password. macstorage never
  runs `sudo` and never sees the password. If Finder is refused, nothing is
  removed.
- An app in `<external disk>/Applications` can be uninstalled too. It is moved
  to that disk's own Trash, so nothing is copied onto the internal disk.
- If another copy of the same app (same bundle identifier) is installed, only
  the named copy is moved; the files in `~/Library` are kept for the other one.

1. **Trash, never delete.** The app and its files are moved to `~/.Trash`.
   Nothing is unrecoverable until the user empties it. (`--junk` empties the
   Trash, so run that only when you are sure.)
2. **One named app, on request.** No cleanup level uninstalls anything, and
   there is no "remove unused apps" sweep.
3. **Dry run by default**, like everything else: the full list is shown first.
4. **Exact matches from fixed tables.** Linked files come from
   `APP_LEFTOVERS`: literal `~/Library` locations keyed by the app's exact
   bundle identifier or exact name, so a neighbour called `Foobar` is not
   touched when removing `Foo`. `APP_EXTRAS` adds literal paths for a few
   named apps; its only wildcard is a trailing version suffix
   (`AndroidStudio20*`). Folders shared with other tools (`~/.android`, the
   Android SDK, `~/.gradle`) are deliberately not listed. Command links are
   included only when the link's target is inside the app bundle.
5. **Refused outright:** Apple's own apps (`com.apple.*`), anything not
   directly inside `/Applications` or `~/Applications`, anything without a
   well-formed bundle identifier, and any app that is running.
6. **App first.** If the app itself cannot be moved (it needs an
   administrator), its data is left in place.
7. **Linked files on their own.** `--uninstall <app> --only <path>` keeps the
   app and moves only the named files. Each path must be in that app's own
   list; one that is not — the bundle itself, another app's data, any other
   path — stops the run before anything moves. Refused while the app runs.

## Structural guarantees

**Dry run is the default.** Deletion requires `--apply`. `--pick` additionally
requires typing `yes`. `--max` additionally requires `--yes`.

**Symlink-aware deletion.** If a path has been relocated with `--link`, the
cleanup empties the target's *contents* and preserves the symlink. It never
deletes the link itself, and never follows a link outside the intended target.

**Moving folders to a drive copies first.** `--link` copies a folder to the
drive with `rsync` and deletes the original only after the copy succeeds; a
failed copy leaves it untouched. Nothing moves while the program writing the
folder runs (Xcode, Simulator, the Android emulator, the Gradle daemon), or
when the drive lacks room. With `--only`, only folders on the relocation list
are accepted, and no cleanup runs. Moving back works the same way in reverse;
if the copy back fails, the link to the drive is restored. Links made by hand,
or to another drive, are never changed.

**Administrator rights only on request, and only for a fixed list.** Every
cleanup level, `--pick`, `--only` and `--uninstall` delete as the user. The
one exception is `--system`, described below; the script never runs `sudo`
itself and never sees a password.

**No network, with one asked-for exception.** The script makes no outbound
connections, except `--venvs --rebuild`: rebuilding a virtual environment runs
`uv` or `pip`, which download the packages it had. The old environment is set
aside until the new one is complete, and is put back if anything fails.
Verify the rest:

```bash
grep -nE 'curl|wget|nc |ftp|http://|https://' "$(command -v macstorage)"
```

The only matches are URLs in comments and help text.

**The Mac app adds no deletion path.** It deletes by running
`macstorage --apply --only <path>` for each ticked item. `--only` checks every
path against the manifest before touching any of them, and refuses the whole
run if one is not listed. The app asks for confirmation first and makes no
network connections.

**No background execution.** Nothing is installed to `launchd`, no login item,
no timer. It runs when you run it.

## Reporting a problem

If `macstorage` deleted something it shouldn't have, that is the highest
priority issue in the project. Open an issue with the path and the exact
command you ran, and it will be treated as a bug in the manifest, not user
error.
