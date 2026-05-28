# Security Policy

## Supported Versions

`seb` is pre-1.0. Security fixes will target the latest release.

## Reporting a Vulnerability

Please report vulnerabilities through GitHub security advisories when the repository is public. If advisories are not enabled, open a private communication channel with the maintainer before publishing details.

## Scope

Security-sensitive areas include:

- Any behavior that writes outside the selected project.
- Any future global Codex or Claude configuration mutation.
- Backup creation and file overwrite behavior.
- Handling of project files that may contain secrets.

`seb init` should not read, copy, or publish secrets. It only creates local scaffolding and runtime adapter sections.
