# Changelog

All notable changes to `seb` will be documented in this file.

## 0.1.0 - 2026-05-28

### Added

- Initial Swift CLI package with the `seb` executable.
- `seb init [path]`, `seb init --dry-run`, and `seb init --yes`.
- `seb doctor [path]`.
- `seb version`.
- Project root detection from `.git`, package manifests, or current directory.
- Stack overlays for Swift/iOS, Node/TypeScript, Python, and Go.
- `.engineering/` scaffolding with backend, frontend, mobile, QA, and product-manager domains.
- Managed Codex and Claude adapter blocks in `AGENTS.md` and `CLAUDE.md`.
- Timestamped backups before modifying existing adapter files.
- `.engineering/seb.lock.json` with version, selected overlays, generated sections, installed files, and checksums.
- Unit and integration-style tests for the v1 behavior.
