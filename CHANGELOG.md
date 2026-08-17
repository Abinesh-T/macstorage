# Changelog

All notable changes to this project are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versioning follows [SemVer](https://semver.org/spec/v2.0.0.html).

## [1.0.0] — 2026-08-17

First public release.

### Added
- Tiered cleanup: `--junk`, `--safe` (default), `--deep`, `--max`
- `--pick` interactive checklist with per-item and per-category selection
- `--find` reports large personal files without deleting them
- `--docker` explains where Docker's disk image lives and whether pruning helps
- `--link` / `--doctor` / `--unlink` for relocating caches to an external drive
- `--status`, `--install`, `--version`
- Manifest covering developer tooling (npm, Yarn, pnpm, Gradle, Maven, Xcode,
  CocoaPods, pip, Homebrew) and general apps (Chrome, Firefox, Brave, Edge,
  Arc, Slack, Discord, Teams, Spotify, Zoom, Adobe, QuickLook, iOS firmware)
- Report files written to `~/.config/macstorage/`, last 10 retained

### Safety
- Dry run by default; deletion requires `--apply`
- `--max` additionally requires `--yes`
- Symlink-aware deletion preserves relocation links
- Refuses to touch symlinks when the target volume is unmounted
- No network access, no telemetry, no background agent
