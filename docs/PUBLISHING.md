# Before you push this public

A short checklist. Delete this file once it's done.

## 1. Get the real licence text  ← required

```bash
curl -fsSL https://www.gnu.org/licenses/gpl-3.0.txt -o LICENSE
```

The current `LICENSE` is a placeholder. A repo without the full GPL text is
effectively unlicensed and nobody may legally reuse it.

## 2. Confirm the GitHub username

Everything assumes `abinesh-t`. If that's wrong:

```bash
grep -rl 'abinesh-t' . --exclude-dir=.git | xargs sed -i '' 's/abinesh-t/YOURNAME/g'
```

Appears in: README.md, install.sh, Formula/macstorage.rb, bin/macstorage (header).

## 3. Run the checks

```bash
make check      # needs shellcheck: brew install shellcheck
```

## 4. Create the repo

```bash
git remote add origin git@github.com:abinesh-t/macstorage.git
git push -u origin main
git tag -a v1.0.0 -m "v1.0.0" && git push --tags
```

Suggested repo description:

> Reclaim disk space on macOS. One auditable bash script, dry run by default,
> no telemetry, no background agent.

Topics: `macos` `cleaner` `disk-space` `cli` `bash` `developer-tools`

## 5. Set up the Homebrew tap

Full walkthrough: **[docs/HOMEBREW.md](docs/HOMEBREW.md)**. Short version —
tag and release *first*, because the formula needs the tarball's checksum:

```bash
git tag -a v1.0.0 -m "v1.0.0" && git push --tags   # release workflow runs
scripts/bump-formula.sh 1.0.0                      # fills in url + sha256
```

Then create a second repo named exactly `homebrew-tap` (the `homebrew-`
prefix is mandatory), copy `Formula/macstorage.rb` into its `Formula/`
directory, and push. Verify before announcing:

```bash
brew install abinesh-t/tap/macstorage
brew audit --strict --online macstorage
```

The one-line installer downloads the `macstorage` file attached to the latest
GitHub release, so it also only works once the first release is published.

Until that repo exists, the `brew install` line in your README doesn't work —
so either finish this step or remove that section.

## 6. Things worth doing before you promote it

- Test on a Mac that isn't yours. Your manifest was derived from your machine;
  someone with no Xcode, no Android SDK and a Photos library will exercise
  completely different paths.
- Record a short asciinema of `--pick`. It's the feature that makes the
  "this isn't a scam cleaner" argument for you.
- Decide how you'll handle "it deleted my X" reports. `docs/SAFETY.md` commits
  you to treating those as top-priority bugs.
