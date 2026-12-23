# AGENTS.md — PS5-Core

Reference file for AI agents working on this repository.
Read it in full before any change.

## Project identity

| Field          | Value                                                 |
| -------------- | ----------------------------------------------------- |
| **Name**       | PS5-Core                                              |
| **Version**    | `ModuleVersion` in `PS5-Core/PS5-Core.psd1`           |
| **PowerShell** | Windows PowerShell 5.1 (floor, also loads under 7)    |
| **License**    | MIT                                                   |
| **PSGallery**  | <https://www.powershellgallery.com/packages/PS5-Core> |
| **Twin**       | <https://github.com/neuraaak/PS7-Core>                |

## Architecture

```text
PS5-Core/                  published meta-module, loads the three submodules
├── PS5-Core.Runtime/      version guard, file logging
├── PS5-Core.UI/           console: `Bar` and `Text` progress strategies
└── PS5-Core.Crypto/       file and string hashing
scripts/                   checks, package build, version
tests/                     Pester (*.Tests.ps1) and manual scripts
```

The README explains the design choices. Read it before questioning them: several
obvious "simplifications" are ruled out there, with the reason.

## Commands

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Invoke-Check.ps1      # all the CI checks
pwsh -NoProfile -File scripts/Build-Package.ps1     # builds and verifies the package
```

## Conventions

- All text in English: code, comments, messages, documentation, commits.
- PowerShell sources in UTF-8 **with BOM** and CRLF.
- Stroustrup style, 4 spaces (`PSScriptAnalyzerSettings.psd1`).
- `FunctionsToExport` is updated in the submodule **and** at the root.
- Public surface identical to that of PS7-Core, apart from the name of the guard.
- No mandatory dependency.
- Commits: [Conventional Commits](https://www.conventionalcommits.org/en/),
  in lowercase, `type(scope): message`.

## Not to be done without explicit approval

- Bumping `ModuleVersion`: once merged into `main`, a new version is published
  to the PowerShell Gallery, where it can no longer be replaced.
- Changing the workflows, moving a tag or force-pushing.
- Adding a dependency or removing an exported function.
