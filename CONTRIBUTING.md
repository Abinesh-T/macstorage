# Contributing

Thanks for looking. This project stays deliberately small: it ships as one
file, has no dependencies, and is readable in an afternoon.

## The most useful contribution: paths

Everyone's Mac accumulates different junk. If you found a large cache that
`macstorage` misses, open an issue using the **Path suggestion** template with:

- the exact path
- its size on your machine
- which app creates it
- what happens when it's deleted (how it regenerates)
- your macOS and app version

Read [docs/SAFETY.md](docs/SAFETY.md) first — it lists the criteria a path has
to meet. Paths containing user data get routed to `--find` instead, which
reports without deleting.

## Code changes

```bash
git clone https://github.com/abinesh-t/macstorage.git
cd macstorage
make test       # runs against a fake HOME, touches nothing real
make check      # shellcheck + tests on the sources + tests on the built file
```

`make check` is what CI runs on every PR. It needs shellcheck
(`brew install shellcheck`).

### Layout

`bin/macstorage` is the entry point. It loads the modules under `src/` in
order; `scripts/build.sh` inlines them into `dist/macstorage`, the single file
that Homebrew and the installer ship. `dist/` is build output and is not
committed.

| Change | File |
|---|---|
| Add or re-tier a path | `src/manifest.sh` |
| A command's behaviour | `src/commands/<command>.sh` |
| A flag or the help text | `src/cli.sh` |
| A new module | add the file, then one line in `bin/macstorage` |
| A test | `tests/cases/` — files run in name order |
| The Mac app | `app/` — `make app` to build, `make test-app` to test |
| The Homebrew formula or cask | `Formula/`, `Casks/` — copied into the tap on release |

### House rules

- **Bash 3.2.** macOS ships bash 3.2 and always will (licensing). No
  associative arrays, no `mapfile`, no `${var^^}`. If it needs bash 4, it
  doesn't go in.
- **Ships as one file.** The sources are modules; the release is one
  self-contained file. Nothing may be loaded at run time that the build does
  not inline, and no vendored libraries.
- **No new dependencies.** Only tools present on a clean macOS install.
- **Dry run must stay the default.** Any new destructive action needs an
  explicit flag and must be a no-op without `--apply`.
- **Idempotent.** Running twice must be safe and produce no errors.
- **Every deletion goes through `purge()`.** Don't call `rm` directly — that
  function handles dry run, size accounting and symlink awareness.

### Testing a new path

Add it to `PURGEABLE` in `src/manifest.sh` with the right tier, then:

```bash
make test
./bin/macstorage --pick    # confirm it appears under the right category
```

## Commit messages

Plain and specific. `add Spotify PersistentCache to L2` beats `update`.

## What won't be merged

- Anything that deletes user data, however large
- "Speed up your Mac" features — memory cleaning, startup tweaks, RAM
  optimisation. They don't work, and they're what makes cleaner apps
  untrustworthy.
- Telemetry, analytics, update checks, or any network call
- Cleanup logic in the GUI. The Mac app under `app/` only calls the script
  (`--json`, `--apply --only <path>`), and `--only` refuses paths outside the
  manifest. Anything that decides what is deletable belongs in `src/`, where
  the command line gets it too.
- Bash 4+ syntax

## Releasing

Maintainer only: bump `VERSION` in `src/core.sh`, date the changelog, and push
a `vX.Y.Z` tag. CI publishes the release, the app and the Homebrew tap. The
details, and the secrets it needs, are in [docs/RELEASING.md](docs/RELEASING.md).
