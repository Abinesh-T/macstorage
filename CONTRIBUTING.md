# Contributing

Thanks for looking. This project stays deliberately small: one file, no
dependencies, readable in an afternoon.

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
bash tests/test.sh          # runs against a fake HOME, touches nothing real
shellcheck macstorage       # brew install shellcheck
```

Both run in CI on every PR.

### House rules

- **Bash 3.2.** macOS ships bash 3.2 and always will (licensing). No
  associative arrays, no `mapfile`, no `${var^^}`. If it needs bash 4, it
  doesn't go in.
- **One file.** `macstorage` stays self-contained. No sourcing helper scripts,
  no vendored libraries.
- **No new dependencies.** Only tools present on a clean macOS install.
- **Dry run must stay the default.** Any new destructive action needs an
  explicit flag and must be a no-op without `--apply`.
- **Idempotent.** Running twice must be safe and produce no errors.
- **Every deletion goes through `purge()`.** Don't call `rm` directly — that
  function handles dry run, size accounting and symlink awareness.

### Testing a new path

Add it to `PURGEABLE` with the right tier, then:

```bash
bash tests/test.sh
./macstorage --pick        # confirm it appears under the right category
```

## Commit messages

Plain and specific. `add Spotify PersistentCache to L2` beats `update`.

## What won't be merged

- Anything that deletes user data, however large
- "Speed up your Mac" features — memory cleaning, startup tweaks, RAM
  optimisation. They don't work, and they're what makes cleaner apps
  untrustworthy.
- Telemetry, analytics, update checks, or any network call
- A GUI. If you want one, build it in a separate repo against this script.
- Bash 4+ syntax

## Releasing

Maintainer only:

1. Bump `VERSION` in `macstorage`
2. Update `CHANGELOG.md`
3. Tag: `git tag -a v1.2.3 -m "v1.2.3" && git push --tags`
4. Update the Homebrew formula's `url` and `sha256`
