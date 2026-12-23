# Changelog

All notable changes to this project are recorded here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
the project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.2.2] - 2026-12-23

### Changed

- The whole repository is now in English: documentation, comments, help, tests
  and messages.
- UI: `Read-Confirmation` shows `[Y/n]` / `[y/N]` instead of `[O/n]` / `[o/N]`
  (`o`, `oui` and `non` are still accepted). The `Read-TextInput` refusal
  messages and the final line of the `Text` strategy (`done`) are in English.

## [1.2.1] - 2026-12-23

No code change in the module.

### Added

- Publication to the PowerShell Gallery (`03-publish`), with the `.nupkg`
  attached to the GitHub release. The package contains the MIT license.
- `scripts/Invoke-Check.ps1`: same checks locally, in CI and before publishing.
  It also verifies that `CHANGELOG.md` and `ReleaseNotes` describe the current
  version.
- `scripts/Build-Package.ps1`: builds the package, installs it from a throwaway
  repository and checks its exports. Run on every pull request.
- `CONTRIBUTING.md`, `AGENTS.md`, workflow documentation, pre-commit hooks and
  markdownlint configuration.

### Changed

- README: installation from the PowerShell Gallery, badges aligned with the
  other libraries.

### Fixed

- Manifests: `LicenseUri` and `ProjectUri` were empty.
- Root manifest: `ReleaseNotes` stopped at version 1.1.0.

## [1.2.0] - 2026-12-06

### Added

- UI: `Read-Confirmation`, `Read-TextInput` and `Start-Spinner`, ported from
  PS7-Core.
- Runtime: logging to a file (`Initialize-Logging`, `Write-Log`,
  `Get-LogContext`).
- `.editorconfig`: UTF-8 with BOM and CRLF for the PowerShell sources.
- Non-interactive Pester 5 suite (`tests/PS5-Core.Tests.ps1`).
- GitHub Actions continuous integration under Windows PowerShell 5.1: BOM check,
  PSScriptAnalyzer, Pester.
- Dependabot for GitHub Actions.
- Versioned release flow: `scripts/Update-Version.ps1` bumps `ModuleVersion` in
  the four manifests, CI checks that they agree, and the `02-tag-sync` workflow
  creates the `vX.Y.Z` tag and the GitHub Release (git-cliff notes) on every
  merge into `main` that introduces a new version.
- `CHANGELOG.md` and `SECURITY.md`.

### Fixed

- Runtime: logging is no longer subject to an inherited `-WhatIf`.

### Changed

- Line endings of the PowerShell sources pinned to CRLF (`.gitattributes`).
- README: project rationale corrected after diagnosing the target machine.
- README: badges, absolute link to PS7-Core, Release section.
- CI workflow renamed to `01-ci.yml`, reusable (`workflow_call`), actions pinned
  by SHA.

## Earlier versions

- Initial PS5-Core, a port of PS7-Core for Windows PowerShell 5.1 (Runtime, UI
  and Crypto modules).

[Unreleased]: https://github.com/neuraaak/PS5-Core/compare/v1.2.2...HEAD
[1.2.2]: https://github.com/neuraaak/PS5-Core/compare/v1.2.1...v1.2.2
[1.2.1]: https://github.com/neuraaak/PS5-Core/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/neuraaak/PS5-Core/releases/tag/v1.2.0
