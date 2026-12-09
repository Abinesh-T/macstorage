## What this changes

## Why

---

### If this adds or changes a deletion path

- [ ] I read [docs/SAFETY.md](../docs/SAFETY.md)
- [ ] The path regenerates automatically with no user action
- [ ] It contains no user-authored content, settings, or credentials
- [ ] It is addressed literally — no wildcards into unknown territory
- [ ] It is inside `$HOME`
- [ ] I named the application that creates it
- [ ] Tier assigned: <!-- 1 junk / 2 safe / 3 deep / 4 max -->

### All changes

- [ ] `make check` passes (shellcheck, the suite on the sources, the suite on the built file)
- [ ] Works on bash 3.2 (no associative arrays, no `mapfile`, no `${var^^}`)
- [ ] Dry run is still the default; the change is a no-op without `--apply`
- [ ] Running twice in a row is still safe

### Tested on

- macOS version:
- Confirmed the dry run output looks right before running `--apply`: yes / no
