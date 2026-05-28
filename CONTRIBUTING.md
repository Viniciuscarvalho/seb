# Contributing

Thanks for improving `seb`.

## Development Setup

Requirements:

- macOS or Linux with Swift 6.3 or newer.

Run the test suite:

```bash
swift test
```

Run the CLI locally:

```bash
swift run seb version
swift run seb init --dry-run /tmp/example-project
```

## Change Guidelines

- Keep v1 focused on project-local scaffolding.
- Do not add global Codex or Claude configuration changes unless the command is explicit and tested.
- Preserve user content outside SEB marker blocks.
- Add tests for root detection, stack detection, merge behavior, backups, lockfile changes, or CLI output when touching those areas.
- Keep generated skeletons useful but lightweight; avoid turning them into a full delivery workflow.

## Pull Request Checklist

- [ ] `swift test` passes.
- [ ] README or docs are updated when behavior changes.
- [ ] New generated files are covered by tests.
- [ ] User-authored project files remain protected outside managed marker blocks.
