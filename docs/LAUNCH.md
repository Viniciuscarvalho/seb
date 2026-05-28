# OSS Launch Checklist

This project is a CLI developer tool. The best launch path is developer-first: GitHub README, Show HN or similar technical communities, and package-manager distribution once release binaries are ready.

## Readiness

- [x] Clear project purpose in `README.md`.
- [x] Installation and local development commands.
- [x] Quick-start examples.
- [x] Architecture overview.
- [x] Safety model.
- [x] License.
- [x] Contributing guide.
- [x] Security policy.
- [x] Changelog.
- [x] Automated tests.
- [x] Tagged GitHub release.
- [ ] Release binary build workflow.
- [x] Homebrew formula.

## Recommended Launch Sequence

1. Publish the repository with the current README and license.
2. Create a `v0.1.0` tag after validating the first public commit.
3. Add a GitHub Actions workflow for `swift test` on pull requests.
4. Add release automation for macOS binaries.
5. Publish Homebrew formula updates through `Viniciuscarvalho/homebrew-tap`.
6. Announce to Swift and developer-tool communities with a short demo focused on `seb init --dry-run` and safe adapter merging.

## Positioning

`seb` is for developers who want reusable engineering guidance in each project without copying large agent packs or mutating global AI-runtime configuration. The strongest differentiator is its conservative safety model: project-local scaffolding, managed adapter blocks, backups, lockfile state, and idempotent re-runs.

## Demo Script

```bash
swift run seb init --dry-run /tmp/demo-project
swift run seb init --yes /tmp/demo-project
swift run seb doctor /tmp/demo-project
```

Show the generated `.engineering/` directory, then show that `AGENTS.md` and `CLAUDE.md` only point back to that canonical structure.
