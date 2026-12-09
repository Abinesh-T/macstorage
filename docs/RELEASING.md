# Release guide

Maintainer notes. Part 1 is done once; part 2 is every release. Commands run
from the root of the `macstorage` checkout. `X.Y.Z` is the new version, such
as `1.2.0`.

## How a release works

| What | Built by | Users get it with |
|---|---|---|
| `macstorage`, the single-file engine | `scripts/build.sh` | `brew install abinesh-t/tap/macstorage`, or `install.sh` |
| `MacStorage-X.Y.Z.zip`, the app | `scripts/build-app.sh --universal --zip` | `brew install --cask abinesh-t/tap/macstorage-app`, or the release page |
| `SHA256SUMS` | the release workflow | `shasum -a 256 -c SHA256SUMS` |

Two repositories are involved:

- **`abinesh-t/macstorage`**: the code, and the source copies of
  `Formula/macstorage.rb` and `Casks/macstorage-app.rb`. Edit them here.
- **`abinesh-t/homebrew-tap`**: what Homebrew reads. `brew install
  abinesh-t/tap/<name>` means the repo `abinesh-t/homebrew-tap` (the
  `homebrew-` prefix is required and hidden), and `<name>` is
  `Formula/<name>.rb` or `Casks/<name>.rb` in it. Every release overwrites
  both files there, so edits made in the tap are lost.

Pushing a `vX.Y.Z` tag runs `.github/workflows/release.yml`:

| Job | Does |
|---|---|
| **build** (macOS) | Refuses a tag that does not match `VERSION`; runs the engine tests under `/bin/bash` 3.2 and the app tests; builds the universal app with its icon; signs and notarizes it when the Developer ID secrets exist, ad-hoc signs it when they don't |
| **publish** | Creates the GitHub release with `macstorage`, the app zip and `SHA256SUMS` (with `gh`, as a draft first, published once every file is attached) |
| **tap** | Runs `scripts/update-tap.sh`, which writes the formula (new tarball checksum) and the cask (new zip checksum) into `homebrew-tap`, checks both with `brew style`, and pushes. Skipped, with a warning, when `TAP_TOKEN` is not set |

Homebrew has no push. Users get the release when `brew update` pulls the
tap, which `brew upgrade` and `brew install` also do on their own about once
a day.

---

## Part 1 — one-time setup

### 1.1 The tap token (`TAP_TOKEN`) — required for automatic tap updates

The release workflow pushes to `homebrew-tap`, a different repository, so it
needs a token of its own.

1. Open <https://github.com/settings/personal-access-tokens/new>
   (GitHub › Settings › Developer settings › Fine-grained tokens).
2. **Token name**: `macstorage tap`. **Expiration**: 1 year.
3. **Repository access**: *Only select repositories* › `homebrew-tap`.
4. **Permissions › Repository permissions › Contents**: *Read and write*.
   Leave everything else as it is.
5. **Generate token** and copy it. GitHub shows it only once.
6. Store it as a secret on the code repository (paste when asked):

   ```bash
   gh secret set TAP_TOKEN -R abinesh-t/macstorage
   gh secret list -R abinesh-t/macstorage      # TAP_TOKEN should be listed
   ```

7. Put a reminder in your calendar a week before it expires. When it expires,
   the tap job warns and stops updating; repeat steps 1–6 (the same name is
   fine) to replace it.

The token never goes in a file or a commit. If it leaks, delete it on the
same GitHub page and make a new one.

### 1.2 Developer ID signing and notarization — optional

Without it, the app is ad-hoc signed, and everyone (you included) clicks
**Open Anyway** in System Settings › Privacy & Security the first time they
open it. With it, the app opens like any other. Needs the Apple Developer
Program (USD 99 a year).

1. In Xcode › Settings › Accounts › Manage Certificates, add a
   **Developer ID Application** certificate.
2. In Keychain Access, find it under *My Certificates*, export it with its
   private key as `cert.p12`, and set a password.
3. Add six secrets:

   ```bash
   base64 -i cert.p12 | gh secret set MACOS_CERT_P12 -R abinesh-t/macstorage
   gh secret set MACOS_CERT_PASSWORD -R abinesh-t/macstorage   # the .p12 password
   gh secret set MACOS_SIGN_IDENTITY -R abinesh-t/macstorage   # see below
   gh secret set APPLE_ID -R abinesh-t/macstorage              # your Apple Account email
   gh secret set APPLE_TEAM_ID -R abinesh-t/macstorage         # the 10 characters in brackets
   gh secret set APPLE_APP_PASSWORD -R abinesh-t/macstorage    # see below
   rm cert.p12
   ```

   - `MACOS_SIGN_IDENTITY` is the full name printed by
     `security find-identity -v -p codesigning`, such as
     `Developer ID Application: Your Name (TEAMID1234)`.
   - `APPLE_APP_PASSWORD` is an app-specific password from
     account.apple.com › Sign-In and Security › App-Specific Passwords.

4. Remove the *Open Anyway* paragraph from the `caveats` in
   `Casks/macstorage-app.rb` and from the README's install section.

| Secrets present | Result |
|---|---|
| none | Ad-hoc signed; users click Open Anyway once |
| the three `MACOS_*` | Signed, not notarized; macOS still warns |
| all six | Signed and notarized; no warning |

---

## Part 2 — every release

### Step 1. Prepare the version

1. Set `VERSION="X.Y.Z"` in `src/core.sh`.
2. In `CHANGELOG.md`, move the entries under `[Unreleased]` into a new
   `## [X.Y.Z] — YYYY-MM-DD` section, and leave `[Unreleased]` empty above it.
3. Commit the version bump on its own:

   ```bash
   git add src/core.sh CHANGELOG.md
   git commit -m "release X.Y.Z"
   ```

### Step 2. Test the release build locally

This is the same build CI makes:

```bash
make check            # shellcheck + engine tests on the sources and the built file
make test-app         # the app's unit tests
make app-release      # universal dist/MacStorage.app and dist/MacStorage-X.Y.Z.zip
open dist/MacStorage.app
```

Check: the Dock shows the icon, About MacStorage shows `X.Y.Z`, every tab
loads, ⌘L opens the Activity Log. Quit the app.

If the Dock shows a blank or old icon, quit the app and run `killall Dock`:
macOS caches icons.

### Step 3. Push to `main` and wait for CI

```bash
git push origin HEAD:main
gh run watch -R abinesh-t/macstorage
```

Do not tag until CI is green.

### Step 4. Tag the release

```bash
git tag -a vX.Y.Z -m "vX.Y.Z"
git push origin vX.Y.Z
gh run watch -R abinesh-t/macstorage
```

About 10 minutes. Until Part 1.2 is done, a yellow "ad-hoc signed" warning
is expected.

### Step 5. Check what was published

```bash
gh release view vX.Y.Z -R abinesh-t/macstorage
# assets: macstorage, MacStorage-X.Y.Z.zip, SHA256SUMS
gh api repos/abinesh-t/homebrew-tap/commits --jq '.[0].commit.message'
# macstorage X.Y.Z
```

If the second line is still the previous version, the tap job was skipped
(no `TAP_TOKEN`, or it expired): see *Updating the tap by hand* below.

### Step 6. Test the command line from Homebrew

```bash
brew update
brew upgrade macstorage          # first time: brew install abinesh-t/tap/macstorage
macstorage --version             # macstorage X.Y.Z
brew test macstorage
brew audit --strict --online abinesh-t/tap/macstorage
```

### Step 7. Test the app from Homebrew

Remove local builds first, so you test what users download:

```bash
rm -rf dist/MacStorage.app
brew upgrade --cask macstorage-app   # first time: brew install --cask abinesh-t/tap/macstorage-app
open /Applications/MacStorage.app
```

Unless releases are notarized, macOS refuses the first open: System Settings
› Privacy & Security › **Open Anyway**. Then check the icon, the version in
About MacStorage, and that the tabs work.

If `brew install --cask` says an app already exists, a copy was put in
`/Applications` by hand: move it to the Trash and run the command again.

### Step 8. Optional — test the plain download

What someone without Homebrew does:

```bash
mkdir -p /tmp/ms-release && cd /tmp/ms-release
gh release download vX.Y.Z -R abinesh-t/macstorage
shasum -a 256 -c SHA256SUMS          # every line: OK
# built by the release workflow from the tag (1.1.1 onwards); install.sh runs this too
gh attestation verify macstorage --repo abinesh-t/macstorage \
  --signer-workflow Abinesh-T/macstorage/.github/workflows/release.yml
unzip -q MacStorage-X.Y.Z.zip
open MacStorage.app
```

---

## Updating the tap by hand

When the tap job was skipped or failed:

```bash
git checkout vX.Y.Z
gh repo clone abinesh-t/homebrew-tap ../homebrew-tap   # once; later: git -C ../homebrew-tap pull
scripts/update-tap.sh X.Y.Z ../homebrew-tap            # downloads the release's files
git -C ../homebrew-tap diff
git -C ../homebrew-tap add Formula Casks
git -C ../homebrew-tap commit -m "macstorage X.Y.Z"
git -C ../homebrew-tap push
git checkout -                                         # back to your branch
```

## When something goes wrong

**The build job fails on the tag check, or the tests fail.** Nothing was
published. Delete the tag, fix the problem, tag again:

```bash
git push --delete origin vX.Y.Z && git tag -d vX.Y.Z
```

**Never move a tag after the release is published.** Homebrew's checksum is
of that tag's tarball; moving it causes `SHA256 mismatch` for everyone.
Release `X.Y.Z+1` instead.

**`brew upgrade` does not see the new version.** The tap job did not run
(check the release run's warnings), or run `brew update` first.

**Formula changes seem ignored.** Homebrew caches downloads:
`brew cleanup --prune=all`, then `brew untap abinesh-t/tap` and install again.

**"MacStorage is damaged and can't be opened".** The zip was made with a tool
that drops the signature. Releases use `ditto`, which keeps it; a zip made
with Finder or `zip` does not.

**The tap job fails with a 403.** `TAP_TOKEN` expired or lacks *Contents:
Read and write* on `homebrew-tap`: redo Part 1.1.

**Should this go into homebrew-core?** Core requires notability (an
established user base) and, for casks, notarized apps. The tap is the normal
place to start.
