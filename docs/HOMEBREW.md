# Setting up the Homebrew tap

Goal: `brew install abinesh-t/tap/macstorage` works for anyone.

**Order matters.** The formula points at a release tarball and its checksum, so
the GitHub release has to exist *before* you can finish the formula. Doing it
the other way round is the usual source of confusion.

---

## How the naming works

Homebrew expands `abinesh-t/tap/macstorage` into:

| part | meaning |
|---|---|
| `abinesh-t` | your GitHub user |
| `tap` | a repo literally named **`homebrew-tap`** |
| `macstorage` | `Formula/macstorage.rb` inside that repo |

The `homebrew-` prefix is mandatory and invisible to users. A repo named `tap`
will not work; it must be `homebrew-tap`.

You need **two repos**: `macstorage` (the code) and `homebrew-tap` (the
formula). They stay separate — the tap is just a pointer.

---

## Step 1 — release macstorage first

From the `macstorage` repo, once everything is pushed:

```bash
git tag -a v1.0.0 -m "v1.0.0"
git push --tags
```

The release workflow runs the tests, checks the tag matches `VERSION` in the
script, and publishes a GitHub release. Confirm it exists:

```
https://github.com/abinesh-t/macstorage/releases/tag/v1.0.0
```

## Step 2 — get the tarball checksum

```bash
curl -fsSL https://github.com/abinesh-t/macstorage/archive/refs/tags/v1.0.0.tar.gz \
  | shasum -a 256
```

The release workflow also prints this into `SHA256SUMS`. Either source is fine.

**This is the hash of the source tarball**, not of the built `macstorage`
file. The formula builds that file from the tarball with `scripts/build.sh`.
Mixing those two up produces a `SHA256 mismatch` error at install time.

## Step 3 — create the tap repo

```bash
mkdir -p ~/code/homebrew-tap/Formula
cd ~/code/homebrew-tap
git init && git branch -M main

cp /path/to/macstorage/Formula/macstorage.rb Formula/

# paste in the hash from step 2
$EDITOR Formula/macstorage.rb     # replace REPLACE_WITH_RELEASE_TARBALL_SHA256

cat > README.md <<'EOF'
# homebrew-tap

Homebrew formulae for [macstorage](https://github.com/abinesh-t/macstorage).

```bash
brew install abinesh-t/tap/macstorage
```
EOF

git add -A && git commit -m "macstorage 1.0.0"
git remote add origin git@github.com:abinesh-t/homebrew-tap.git
git push -u origin main
```

## Step 4 — test it before telling anyone

```bash
brew untap abinesh-t/tap 2>/dev/null      # start clean
brew install abinesh-t/tap/macstorage
macstorage --version
brew test macstorage
brew audit --strict --online macstorage
```

`brew audit` catches the mistakes that make an install fail for other people
while working fine for you — bad SPDX license string, unreachable URL,
mismatched checksum.

To iterate on the formula without pushing each time:

```bash
brew install --build-from-source ./Formula/macstorage.rb
```

---

## Releasing a new version

1. Bump `VERSION` in `src/core.sh`, update `CHANGELOG.md`, commit
2. `git tag -a v1.1.0 -m "v1.1.0" && git push --tags`
3. Get the new tarball hash (step 2 above)
4. In `homebrew-tap`, update `url` and `sha256`, commit, push

Users get it with `brew update && brew upgrade macstorage`.

There's a helper for step 3 and 4: `scripts/bump-formula.sh` in this repo.

---

## Things that commonly go wrong

**`Error: Invalid tap name`** — repo isn't named `homebrew-tap`.

**`SHA256 mismatch`** — you hashed the script instead of the tarball, or you
re-tagged and GitHub regenerated the tarball. Re-fetch and re-hash.

**`Failed to download resource`** — the tag or release doesn't exist yet. Step 1
wasn't finished.

**Formula changes seem ignored** — Homebrew caches downloads:
`brew cleanup --prune=all && brew untap abinesh-t/tap`, then re-tap.

**Should this go into homebrew-core instead?** Eventually, maybe. Core requires
notability (roughly: an established user base, not a brand-new project) and
maintenance commitments. Start with your own tap; it's the normal path and
costs users one extra namespace prefix.
