# Security policy

## Scope

`macstorage` deletes files. The most serious defect this project can have is a
manifest entry that removes something the user cannot get back. That is treated
as a security issue, not a bug.

Also in scope:

- a path that escapes `$HOME` or follows a symlink somewhere unintended
- anything that causes deletion without `--apply`
- privilege issues — only `--system` acts as root, and only through the fixed
  list of commands in `src/commands/admin.sh`, after macOS asks for your
  password; anything else running as root is in scope
- a compromised or tampered `install.sh` download path

## Reporting

**For data-loss defects**, open a public issue. Speed matters more than
disclosure control here: there is no exploit to weaponise, and other users need
to stop running the affected version immediately. Title it clearly, e.g.
`data loss: --safe removes ~/Library/Foo`.

**For anything involving the install path or supply chain**, use GitHub's
private vulnerability reporting (Security → Report a vulnerability) rather than
a public issue.

Expect an initial response within a few days. This is a personal project, not a
funded one — that's the honest expectation to set.

## Supported versions

The latest tagged release only. If you're running an older version, update
before reporting.

## Verifying what you installed

The whole point of this project is that you can check it yourself.

```bash
# read it — what you installed is one file
less "$(command -v macstorage)"

# confirm it makes no network calls of its own (pip/uv in --venvs --rebuild
# are the one exception, and only when you ask for a rebuild)
grep -nE '\b(curl|wget|nc)\b' "$(command -v macstorage)"

# confirm nothing runs in the background
launchctl list | grep -i macstorage    # expect no output
```

Releases include a `SHA256SUMS` file. To verify a downloaded release:

```bash
shasum -a 256 -c SHA256SUMS
```

From 1.1.1 on, each release file also carries a signed build attestation:
proof that GitHub's release workflow built it from the tagged source. With the
GitHub CLI (`install.sh` does this itself when `gh` is signed in):

```bash
gh attestation verify macstorage --repo abinesh-t/macstorage
```

## What this project will never do

- Make network requests at runtime, except `--venvs --rebuild`, which runs
  `pip` or `uv` to download the packages the environment had
- Collect analytics or usage data
- Install a background agent, daemon or login item
- Request Full Disk Access
- Ask for `sudo` or an administrator password, except `--system --apply`,
  which runs a fixed list of commands through macOS's own password dialog

If a future version appears to do any of these, treat it as a compromise and
report it.
