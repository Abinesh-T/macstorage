# Releasing

Maintainer notes. One tag publishes everything; this file is what to do
before the tag and what to check after it.

## What ships, and where from

| What | Built by | Users get it with |
|---|---|---|
| `macstorage`, the single-file engine | `scripts/build.sh` | `brew install abinesh-t/tap/macstorage`, or `install.sh` |
| `MacStorage-<version>.zip`, the app | `scripts/build-app.sh --universal --zip` | `brew install --cask abinesh-t/tap/macstorage-app`, or the release page |
| `SHA256SUMS` | the release workflow | `shasum -a 256 -c SHA256SUMS` |

Two repositories are involved:

- **`abinesh-t/macstorage`**: the code and the source copies of
  `Formula/macstorage.rb` and `Casks/macstorage-app.rb`. Edit them here.
- **`abinesh-t/homebrew-tap`**: what Homebrew reads. `brew install
  abinesh-t/tap/<name>` means the repo `abinesh-t/homebrew-tap` (the
  `homebrew-` prefix is required and hidden), and `<name>` is
  `Formula/<name>.rb` or `Casks/<name>.rb` in it. The release workflow
  overwrites both files there on every release, so edits made in the tap are
  lost.

## Cutting a release

1. Merge everything for the release into `main`; CI must be green.
2. On `main`, in one commit: set `VERSION` in `src/core.sh`, and in
   `CHANGELOG.md` rename `[Unreleased]` to `[X.Y.Z] — YYYY-MM-DD`. Push.
3. Tag and push the tag:

   ```bash
   git tag -a vX.Y.Z -m "vX.Y.Z" && git push origin vX.Y.Z
   ```

That is the whole procedure. `.github/workflows/release.yml` then runs three
jobs:

| Job | Does |
|---|---|
| **build** (macOS) | Refuses a tag that does not match `VERSION`; runs the engine tests under `/bin/bash` 3.2 and the app tests; builds the universal app; signs and notarizes it when the secrets below exist, ad-hoc signs it when they don't |
| **publish** | Creates the GitHub release with `macstorage`, the app zip and `SHA256SUMS` |
| **tap** | Runs `scripts/update-tap.sh`, which writes the formula with the new tarball's checksum and the cask with the zip's checksum into `homebrew-tap`, checks both with `brew style`, and pushes. Skipped, with a warning, when `TAP_TOKEN` is not set |

Users then get the release with `brew update && brew upgrade`. Homebrew has
no push: it notices a new version when `brew update` pulls the tap, which
`brew install` and `brew upgrade` also do on their own once a day.

## Secrets

Settings › Secrets and variables › Actions in `abinesh-t/macstorage`.

| Secret | Unlocks | Without it |
|---|---|---|
| `TAP_TOKEN` | The **tap** job | Run `scripts/update-tap.sh` by hand (below) |
| `MACOS_CERT_P12`, `MACOS_CERT_PASSWORD`, `MACOS_SIGN_IDENTITY` | Developer ID signing | Ad-hoc signed: users click Open Anyway once |
| `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD` | Notarization (needs the signing secrets too) | Signed but not notarized: macOS still warns |

**`TAP_TOKEN`**: a fine-grained personal access token (GitHub › Settings ›
Developer settings › Fine-grained tokens) with *Repository access: only
`abinesh-t/homebrew-tap`* and *Repository permissions › Contents: Read and
write*. Give it an expiry and put a reminder in your calendar: when it
expires the tap job warns and stops updating.

**Developer ID** (needs the Apple Developer Program, USD 99 a year):

1. In Xcode › Settings › Accounts › Manage Certificates, add a *Developer ID
   Application* certificate. In Keychain Access, export it with its private
   key as a `.p12` with a password.
2. `MACOS_CERT_P12` is `base64 -i cert.p12 | pbcopy`; `MACOS_CERT_PASSWORD`
   is that password; `MACOS_SIGN_IDENTITY` is the name `security
   find-identity -v -p codesigning` prints, such as
   `Developer ID Application: Your Name (TEAMID1234)`.
3. `APPLE_ID` is your Apple Account email, `APPLE_TEAM_ID` the ten
   characters in brackets above, and `APPLE_APP_PASSWORD` an app-specific
   password from account.apple.com › Sign-In and Security.
4. Once releases are notarized, delete the Open Anyway paragraph from the
   cask's `caveats` and from the README.

## Updating the tap by hand

When the tap job was skipped or failed:

```bash
git checkout vX.Y.Z
gh repo clone abinesh-t/homebrew-tap ../homebrew-tap   # once
scripts/update-tap.sh X.Y.Z ../homebrew-tap            # downloads the release's files
cd ../homebrew-tap && git diff
git add Formula Casks && git commit -m "macstorage X.Y.Z" && git push
```

## Checking a release

```bash
brew update
brew upgrade macstorage && macstorage --version
brew upgrade --cask macstorage-app        # or: brew install --cask abinesh-t/tap/macstorage-app
brew test macstorage
brew audit --strict --online abinesh-t/tap/macstorage
brew audit --cask --online abinesh-t/tap/macstorage-app
```

To try a formula or cask change before releasing it:
`brew style Formula/macstorage.rb Casks/macstorage-app.rb` (CI runs this),
and `make app` to build the app locally.

## When something goes wrong

**The build job fails on the tag check.** The tag and `VERSION` differ. Delete
the tag (`git push --delete origin vX.Y.Z && git tag -d vX.Y.Z`), fix
`VERSION`, tag again.

**`SHA256 mismatch` on `brew install`.** The tag was moved after the tap was
written, so GitHub serves a different tarball. Never move a published tag;
release a new patch version instead.

**`brew upgrade` does not see the new version.** The tap job did not run
(check the release workflow's warnings), or `brew update` has not run yet.

**Formula changes seem ignored.** Homebrew caches downloads:
`brew cleanup --prune=all`, then `brew untap abinesh-t/tap` and install again.

**"MacStorage is damaged and can't be opened".** The zip was made with a tool
that drops the signature. Releases use `ditto`, which keeps it; a zip made
with Finder or `zip` does not.

**Should this go into homebrew-core?** Core requires notability (an
established user base) and, for casks, notarized apps. The tap is the normal
place to start, and costs users one extra name in the install command.
