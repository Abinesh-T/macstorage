# Security policy

## Scope

`macstorage` deletes files. The most serious defect this project can have is a
manifest entry that removes something the user cannot get back. That is treated
as a security issue, not a bug.

Also in scope:

- a path that escapes `$HOME` or follows a symlink somewhere unintended
- anything that causes deletion without `--apply`
- privilege issues — the script should never need `sudo` to delete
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

# confirm it makes no network calls
grep -nE '\b(curl|wget|nc)\b' "$(command -v macstorage)"

# confirm nothing runs in the background
launchctl list | grep -i macstorage    # expect no output
```

Releases include a `SHA256SUMS` file. To verify a downloaded release:

```bash
shasum -a 256 -c SHA256SUMS
```

## What this project will never do

- Make network requests at runtime
- Collect analytics or usage data
- Install a background agent, daemon or login item
- Request Full Disk Access
- Ask for `sudo` to delete anything

If a future version appears to do any of these, treat it as a compromise and
report it.
