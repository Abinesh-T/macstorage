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

A path may be added to `PURGEABLE` only if **all** of these hold:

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
- `~/Library/Application Support/MobileSync` (iPhone backups)
- Anything under `/System`, or protected by SIP
- Anything under `/Library/Developer` — signature-verified disk images mounted
  by a root daemon at boot

## Structural guarantees

**Dry run is the default.** Deletion requires `--apply`. `--pick` additionally
requires typing `yes`. `--max` additionally requires `--yes`.

**Symlink-aware deletion.** If a path has been relocated with `--link`, the
cleanup empties the target's *contents* and preserves the symlink. It never
deletes the link itself, and never follows a link outside the intended target.

**No `sudo` for destructive work.** The script reads system paths with `sudo`
during audit if credentials are already cached, but every deletion happens as
the user, inside `$HOME`. If something needs root to delete, macOS is
protecting it and we leave it alone.

**No network.** The script makes no outbound connections. Verify:

```bash
grep -nE 'curl|wget|nc |ftp|http://|https://' macstorage
```

The only matches are URLs in comments and help text.

**No background execution.** Nothing is installed to `launchd`, no login item,
no timer. It runs when you run it.

## Reporting a problem

If `macstorage` deleted something it shouldn't have, that is the highest
priority issue in the project. Open an issue with the path and the exact
command you ran, and it will be treated as a bug in the manifest, not user
error.
