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

Appears in: README.md, install.sh, Formula/macstorage.rb, macstorage (header).

## 3. Run the checks

```bash
bash tests/test.sh
shellcheck --severity=warning macstorage install.sh tests/test.sh   # brew install shellcheck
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

Create a second repo named exactly `homebrew-tap`, then:

```bash
mkdir -p homebrew-tap/Formula
cp Formula/macstorage.rb homebrew-tap/Formula/
# fill in the sha256 of the v1.0.0 release tarball:
curl -fsSL https://github.com/abinesh-t/macstorage/archive/refs/tags/v1.0.0.tar.gz | shasum -a 256
```

Then `brew install abinesh-t/tap/macstorage` works for everyone.

## 6. Things worth doing before you promote it

- Test on a Mac that isn't yours. Your manifest was derived from your machine;
  someone with no Xcode, no Android SDK and a Photos library will exercise
  completely different paths.
- Record a short asciinema of `--pick`. It's the feature that makes the
  "this isn't a scam cleaner" argument for you.
- Decide how you'll handle "it deleted my X" reports. `docs/SAFETY.md` commits
  you to treating those as top-priority bugs.
