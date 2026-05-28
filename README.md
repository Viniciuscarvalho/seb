<div align="center">

# seb

**Software Engineer Bundle Starter Pack for Codex, Claude, and project-local engineering guidance.**

[![Swift](https://img.shields.io/badge/Swift-6.3-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux-lightgrey.svg)](#installation)
[![CLI](https://img.shields.io/badge/type-CLI-111827.svg)](#quick-start)
[![Codex](https://img.shields.io/badge/Codex-ready-10a37f.svg)](#runtime-adapters)
[![Claude](https://img.shields.io/badge/Claude-ready-6b46c1.svg)](#runtime-adapters)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Donate](https://img.shields.io/badge/donate-GitHub%20Sponsors-ea4aaa.svg)](https://github.com/sponsors/Viniciuscarvalho)

Project scaffolding that gives every repository a clean `.engineering/` home for reusable domain guidance, stack overlays, and AI-runtime adapters without touching global config.

</div>

`seb` is a Swift command-line tool that bootstraps a reusable engineering bundle into any new or existing project.

It creates a project-local `.engineering/` directory with editable skeletons for backend, frontend, mobile, QA, and product-management work. It also detects common stacks and adds lightweight Codex and Claude adapter sections so both runtimes know where the canonical guidance lives.

`seb` is intentionally a scaffolder, not a delivery workflow engine. It does not install global configuration, duplicate content into runtime-specific skill folders, or force a PRD-to-ship process onto a project.

## Features

- `seb init [path]` creates the `.engineering/` bundle.
- `seb init --dry-run` reports planned changes without writing tracked project files.
- `seb init --yes` runs non-interactively.
- `seb doctor [path]` reports detected overlays and adapter status.
- `seb version` prints the CLI version.
- Project root detection prefers `.git`, then known package manifests, then the current directory.
- Stack detection supports Swift/iOS, Node/TypeScript, Python, and Go.
- Codex and Claude adapters are managed with marker blocks in `AGENTS.md` and `CLAUDE.md`.
- Existing adapter files are backed up before modification.
- Re-runs are idempotent and preserve user-authored content outside SEB marker blocks.
- `.engineering/seb.lock.json` records installed files, generated sections, selected overlays, version, and checksums.

## Installation

### Homebrew

```bash
brew tap viniciuscarvalho/tap
brew install seb
```

Or install directly from the tap:

```bash
brew install viniciuscarvalho/tap/seb
```

Verify the installation:

```bash
seb version
```

### Local Development

```bash
git clone https://github.com/Viniciuscarvalho/seb.git
cd seb
swift run seb version
```

### Build a Local Binary

```bash
swift build -c release
.build/release/seb version
```

The package exposes a SwiftPM executable product named `seb`, which is what the Homebrew formula builds.

## Quick Start

Run `seb init` in a project:

```bash
swift run seb init /path/to/project --yes
```

Preview changes first:

```bash
swift run seb init /path/to/project --dry-run
```

Inspect an initialized project:

```bash
swift run seb doctor /path/to/project
```

## Generated Structure

```text
.engineering/
  README.md
  seb.lock.json
  domains/
    backend/
      agent.md
      SKILL.md
    frontend/
      agent.md
      SKILL.md
    mobile/
      agent.md
      SKILL.md
    qa/
      agent.md
      SKILL.md
    productmanager/
      agent.md
      SKILL.md
  overlays/
    <detected-stack>/
      README.md
  config/
    codex.config.toml.example
    claude.settings.local.json.example
  templates/
    AGENTS.md.section.md
    CLAUDE.md.section.md
```

Every domain skeleton includes responsibilities, expected inputs, expected outputs, constraints, and a minimal checklist. These files are designed to be edited by the project team.

## Runtime Adapters

`seb init` creates or updates:

- `AGENTS.md` for Codex
- `CLAUDE.md` for Claude

Managed content is wrapped in marker blocks:

```html
<!-- seb:begin runtime-adapter v1 -->
...
<!-- seb:end runtime-adapter -->
```

Content outside those markers is preserved. If an existing adapter file needs to be modified, `seb` creates a timestamped backup next to it before writing.

`seb` does not edit `~/.codex/config.toml`, Claude global settings, `.codex/skills`, or `.claude/skills` in v1.

## Stack Detection

`seb` detects overlays from project files:

| Overlay | Signals |
| --- | --- |
| `swift-ios` | `Package.swift`, `*.xcodeproj`, `*.xcworkspace` |
| `node-typescript` | `package.json`, `tsconfig.json`, npm/yarn/pnpm/bun lockfiles |
| `python` | `pyproject.toml`, `requirements.txt`, `uv.lock` |
| `go` | `go.mod` |

Detected overlays add stack-specific guidance under `.engineering/overlays/<stack>/` and are referenced from the runtime adapter sections.

## Architecture

The package has two targets:

- `SebCore`: the testable library that owns root detection, stack detection, marker merging, scaffolding generation, backups, lockfile writing, doctor reports, and CLI argument execution.
- `seb`: a thin executable target that passes command-line arguments into `SebCLI`.

Core types:

- `ProjectRootDetector` finds the project root from `.git`, manifests, or the current directory.
- `StackDetector` maps project files to `StackOverlay` values.
- `MarkerMerge` creates and replaces managed adapter blocks.
- `SebInstaller` performs `init` and `doctor` operations.
- `SebCLI` parses commands and renders human-readable output.

## Safety Model

`seb` is conservative by default:

- It writes only inside the target project.
- It never changes global user configuration.
- It creates backups before changing existing `AGENTS.md` or `CLAUDE.md`.
- It preserves content outside managed marker blocks.
- It reports drift when managed or scaffolded content differs from the generated baseline.
- It does not delete user-created files.

## Development

Run the full test suite:

```bash
swift test
```

Run the CLI during development:

```bash
swift run seb init --dry-run /tmp/example-project
swift run seb doctor /tmp/example-project
```

## Test Coverage

The current test suite covers:

- Project root detection.
- Stack detection for Swift/iOS, Node/TypeScript, Python, and Go.
- Marker merge behavior for empty, existing, and previously managed adapter files.
- Backup creation before modifying an existing adapter.
- Lockfile creation and idempotent re-run behavior.
- Dry-run behavior.
- Expected `.engineering/`, `AGENTS.md`, and `CLAUDE.md` creation.

## Roadmap

- Release automation for tagged builds.
- A future explicit `--global` mode for users who want runtime configuration changes.
- More stack overlays.
- Richer `doctor` checks for drift, missing files, and adapter health.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Security

See [SECURITY.md](SECURITY.md).

## License

MIT. See [LICENSE](LICENSE).
