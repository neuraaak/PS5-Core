# Contributing to PS5-Core

Every contribution goes through a **pull request** to `main`, documentation
included. Only the repository owner can push directly to `main`.

## Getting started

1. Check the existing issues and pull requests. For a significant change,
   discuss the expected behaviour before coding it.
2. Create a branch from an up-to-date `main`, limited to a single topic.
3. Install the development tools in Windows PowerShell 5.1:

   ```powershell
   Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser -Force -SkipPublisherCheck
   Install-Module PSScriptAnalyzer -Scope CurrentUser -Force
   ```

4. Optional: enable the git hooks with [pre-commit](https://pre-commit.com/)
   (`pre-commit install`). They run the same checks as CI.

## Checking

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Invoke-Check.ps1
```

This script runs all the checks replayed by CI; `-Task` isolates one:

| Task       | Check                                                                 |
| ---------- | --------------------------------------------------------------------- |
| `Encoding` | UTF-8 BOM on every PowerShell source                                  |
| `Version`  | Same version in the four manifests, `CHANGELOG.md` and `ReleaseNotes` |
| `Lint`     | PSScriptAnalyzer, fails on `Error` severity                           |
| `Test`     | Pester suite                                                          |

A change in `PS5-Core.UI` is also checked with the full suite, in **both**
progress strategies, from a real console:

```powershell
.\tests\Test-PS5Core.ps1
.\tests\Test-PS5Core.ps1 -ProgressStyle Text
```

To check the package itself (PowerShell 7.4+):

```powershell
pwsh -NoProfile -File scripts/Build-Package.ps1
```

## Project rules

- Everything in the repository is written in English.
- A public function is added to `FunctionsToExport` of the submodule **and** of
  the root, otherwise it is not visible on import.
- PS5-Core and [PS7-Core](https://github.com/neuraaak/PS7-Core) share the same
  public surface: report any difference between the two in the pull request.
- A bug fix comes with a test that fails without it.
- A behaviour change updates the README and `CHANGELOG.md`.

## Opening the pull request

Commit messages follow
[Conventional Commits](https://www.conventionalcommits.org/en/): the release
notes are generated from them. The description states the problem, the proposed
change, how to verify it and the checks that were not run, with the reason.

For a security vulnerability, follow [SECURITY.md](SECURITY.md) rather than
opening a public issue.
