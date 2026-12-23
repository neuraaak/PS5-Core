# PS5-Core

[![PSGallery version](https://img.shields.io/powershellgallery/v/PS5-Core?style=flat&label=PSGallery&logo=powershell&logoColor=white&cacheSeconds=900)](https://www.powershellgallery.com/packages/PS5-Core)
[![PowerShell versions](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat&logo=powershell&logoColor=white&cacheSeconds=900)](https://learn.microsoft.com/powershell/scripting/windows-powershell/install/installing-windows-powershell)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat&logo=github&logoColor=white&cacheSeconds=900)](https://github.com/neuraaak/PS5-Core/blob/main/LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/neuraaak/PS5-Core/02-tag-sync.yml?branch=main&style=flat&label=ci&logo=githubactions&logoColor=white&cacheSeconds=900)](https://github.com/neuraaak/PS5-Core/actions/workflows/02-tag-sync.yml?query=branch%3Amain)
[![linter](https://img.shields.io/badge/linter-PSScriptAnalyzer-5391FE?style=flat&logoColor=white&cacheSeconds=900)](https://github.com/PowerShell/PSScriptAnalyzer)
[![tests](https://img.shields.io/badge/tests-Pester-0A9EDC?style=flat&logoColor=white&cacheSeconds=900)](https://github.com/pester/Pester)

Library of reusable PowerShell modules, for **Windows PowerShell 5.1**.

Port of [PS7-Core](https://github.com/neuraaak/PS7-Core) for scripts that **are launched** by
Windows PowerShell 5.1, whatever is installed on the machine: double-clicking a
`.ps1`, a `.cmd`, a scheduled task, SCCM, GPO — all mechanisms you do not
control and that fall back to `powershell.exe`, even where `pwsh` is otherwise
present.

Same public surface as PS7-Core, same design principles; what changes is
documented below, and nothing else does.

The name carries the constraint, as it does for PS7-Core: the two libraries
coexist without any name or GUID conflict, and a script picks its own according
to the host it targets.

## Contents

```txt
PS5-Core/                  the module (target of the installation junction)
├── PS5-Core.psd1/.psm1    meta-module: loads the three submodules
├── PS5-Core.Runtime/      5.1 runtime guard
├── PS5-Core.UI/           console, two progress strategies
│   ├── Private/           invariant rendering: messages, header, selection
│   └── Progress/          Bar.ps1 and Text.ps1
└── PS5-Core.Crypto/       file and string hashing
```

## Requirements

Windows PowerShell **5.1**, and nothing else. No external dependency, no module
to install.

## The two progress strategies

**This is the only real design difference from PS7-Core, and it is not
gratuitous.** PS7-Core relies on the `Minimal` view of `Write-Progress` — a
discreet line, validated in a real terminal under heavy printing load. That
view arrived with `$PSStyle` in **PowerShell 7.2** and does not exist in 5.1:

```powershell
PS 5.1> [bool](Get-Variable PSStyle -ErrorAction SilentlyContinue)   # False
PS 7.6> $PSStyle.Progress.View                                       # Minimal
```

Windows PowerShell therefore only has the **classic view**: the full-width
banner anchored at the top of the console. Yet the *parameters* of
`Write-Progress` are identical in both versions — the code runs without error in
5.1, only the rendering differs. A test that checks for the absence of an
exception detects nothing.

| Strategy | Basis                          | Rendering                                                          |
| -------- | ------------------------------ | ------------------------------------------------------------------ |
| `Bar`    | `Write-Progress`, classic view | banner at the top of the console; the region is cleared at the end |
| `Text`   | periodic status lines          | one line every 10% in the stream; the last one stays               |

`Text` exists because display shifts all come from a **redrawn region**
coexisting with a moving text stream. Removing the region removes the class of
bug instead of managing it — the same trade-off PS7-Core already made against a
home-made inline bar.

> **Premise tested, and ruled out.** `Text` was written on the assumption that
> the classic view produced shifts with interleaved `Write-Host` calls. **That is
> false** — verified on 2026-09-08 in a real terminal (Windows Terminal,
> 5.1.26100), scenarios 3 and 5 then `-Thorough`: no lost line, no overwritten
> text, no banner residue after completion. `Bar` is therefore the console
> default, by measurement and not for lack of an alternative. Do not reopen this
> case without new evidence.
>
> What remains true of `Text`: it is the only one that leaves a **trace** in
> output read back later, and it renders identically in a console, in a file and
> in a scheduled task. That is why it is kept, and why `Auto` picks it as soon as
> the output is redirected.
>
> Not covered: the **legacy conhost** (a `.cmd` double-clicked from Explorer),
> where the classic view may render differently.

As in PS7-Core, the strategy is resolved **once**, by `Initialize-EnhancedUI`,
never per call:

```powershell
Initialize-EnhancedUI                        # Auto
Initialize-EnhancedUI -ProgressStyle Bar     # force the banner
Initialize-EnhancedUI -ProgressStyle Text    # force the status lines
```

`Auto` picks `Text` when the output is **redirected** — there is then no region
to draw in, and `Write-Progress` would render nothing at all — and `Bar`
otherwise. The switch prints **one line, only once**: never a silent
degradation. Read the active strategy with `(Get-UIContext).ProgressStyle`.

> **`Get-UIContext` is the only access.** The state lives in a module variable
> that is not exported: `Export-ModuleMember -Variable` does not cross the
> nested-submodule boundary. A trap inherited from PS7-Core, paid for once.

## What is not ported from PS7-Core, and why

| Item                               | Reason                                                                                                |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Spectre backend                    | `PwshSpectreConsole` is PS7-only, with no 5.1 equivalent                                              |
| Checkbox prompt                    | that is what Spectre provided; a numbered `Read-Host` replaces it                                     |
| `Minimal` view of `Write-Progress` | `$PSStyle` does not exist before 7.2                                                                  |
| VT100 P/Invoke (`Add-Type`)        | only served the Spectre prompts; `Write-Host -ForegroundColor` goes through the console API, not ANSI |
| `[Console]::OutputEncoding = UTF8` | side effects on everything that writes afterwards; the encoding is **observed**, not changed          |

Two direct consequences:

- the `Write-Header` rule falls back to `-` as soon as the code page is not
  UTF-8, which on a 5.1 console is the **common** case (often 850 or 437),
  whereas it was the exception in PS7;
- the code avoids `[Math]::Min` and `Add-Type`. They are the first things a host
  locked down in **Constrained Language Mode** refuses, and neither brought
  anything. `Get-FileHashExtended` likewise goes through the `Get-FileHash`
  cmdlet rather than a `[SHA256]` stream — shorter, and more likely to survive
  there.

> **CLM measured on the target machine, and ruled out.** Diagnosis of
> 2026-09-09, under 5.1 and under pwsh 7.5.4: `LanguageMode = FullLanguage` in
> both, Code Integrity usermode `Off`, AppLocker `NotConfigured`. The precautions
> above stay, they cost nothing and cover another machine — but **this is not an
> active constraint here**. `Get-StringHash` still uses .NET (no cmdlet is
> equivalent) and would fail in CLM; read the mode with
> `$ExecutionContext.SessionState.LanguageMode`.

**Two real constraints found on that machine, and these do bite:**

- **`ExecutionPolicy = MachinePolicy=RemoteSigned` under 5.1**, imposed by GPO,
  so `Set-ExecutionPolicy -Scope CurrentUser` cannot bypass it. Any `.ps1` that
  arrived by zip — PS5-Core included — must go through `Unblock-File`.
- **The 5.1 module folder is not the PS7 one**:
  `Documents\WindowsPowerShell\Modules`, not `Documents\PowerShell\Modules`,
  which Windows PowerShell ignores. See the Installation section.

## Installation

From the [PowerShell Gallery](https://www.powershellgallery.com/packages/PS5-Core):

```powershell
Install-Module -Name PS5-Core -Scope CurrentUser
```

The module is then on `PSModulePath`: `Import-Module PS5-Core` is enough, and a
script can declare its minimum version at the top, with no check after the
import:

```powershell
#Requires -Modules @{ ModuleName = 'PS5-Core'; ModuleVersion = '1.2.1' }
```

### Without access to the PowerShell Gallery

Each [GitHub release](https://github.com/neuraaak/PS5-Core/releases) carries the same
`PS5-Core.<version>.nupkg` package, starting with 1.2.1. It is a zip archive:

```powershell
$version = '1.2.1'
$modules = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Modules'

Unblock-File ".\PS5-Core.$version.nupkg"
Copy-Item ".\PS5-Core.$version.nupkg" ".\PS5-Core.$version.zip"
Expand-Archive ".\PS5-Core.$version.zip" -DestinationPath "$modules\PS5-Core\$version"
```

### From a clone

To develop, or to follow `main`: the consuming project carries its own
installation script — a clone outside any synchronized folder, then a directory
junction to `PS5-Core/`. This is the case described in [Usage](#usage).

## Usage

After an installation from the PowerShell Gallery, `Import-Module PS5-Core` is
enough. From a clone, the **parent** folder of `PS5-Core/` first goes on
`PSModulePath`. Either way there is a single import — `NestedModules` loads the three submodules:

```powershell
$env:PSModulePath += ";<parent folder of PS5-Core>"
Import-Module PS5-Core
```

> **Trap.** After the import, the submodules are no longer top-level modules:
> `Get-Module PS5-Core.UI` returns `$null`. To reach them:
> `(Get-Module PS5-Core).NestedModules | Where-Object Name -eq 'PS5-Core.UI'`.

In a script that uses a clone, pin the version **after** the import:

```powershell
#Requires -Version 5.1

$env:PSModulePath += ";<parent folder of PS5-Core>"
try { Import-Module PS5-Core -ErrorAction Stop }
catch { throw "PS5-Core not found. Run the project's installation script." }

$ps5Core = Get-Module PS5-Core
if ($ps5Core.Version -lt [version]'1.0.0') {
    throw "PS5-Core $($ps5Core.Version) is too old, 1.0.0 or later is required."
}
```

> **With a clone, do not use `#Requires -Modules`.** The directive is evaluated *before* the
> script body, hence before the script has extended `PSModulePath`: with a
> junction it always fails. The check happens after the import, and **outside the
> `try`** — otherwise an insufficient version would be reported as a module that
> cannot be found.

`CompatiblePSEditions` is deliberately **not declared**: the module also loads
under PowerShell 7. `PowerShellVersion = '5.1'` is a floor, not a ceiling. That
is what makes it possible to compare the two progress strategies on a single
machine.

## Exported functions

The surface is **identical to that of PS7-Core**, apart from the name of the
guard: a script written for one runs on the other unchanged.

### PS5-Core.Runtime

| Function             | Role                                                                            |
| -------------------- | ------------------------------------------------------------------------------- |
| `Assert-PowerShell5` | Throws if PS < 5.1 (or `-MinimumVersion`). It is a floor: also passes under PS7 |

### PS5-Core.UI

| Function                | Role                                                                      |
| ----------------------- | ------------------------------------------------------------------------- |
| `Initialize-EnhancedUI` | Initializes the UI and resolves the strategy (`Auto`/`Bar`/`Text`)        |
| `Get-UIContext`         | Active strategy and initialization state                                  |
| `Write-Header`          | Section header                                                            |
| `Write-StatusMessage`   | Typed message (`Info`, `Success`, `Warning`, `Error`, `Skipped`, `Debug`) |
| `Write-ProgressBar`     | Progress, rendered according to the resolved strategy                     |
| `Write-Summary`         | End-of-run summary                                                        |
| `Read-Selection`        | Generic numbered text prompt                                              |
| `Read-FolderSelection`  | Root + direct subfolders, exclusion by name, optional selection           |
| `Start-ProgressScope`   | Execution scope; see the trap below                                       |
| `Read-Confirmation`     | Yes/no question; returns `-DefaultValue` when the input is redirected     |
| `Read-TextInput`        | Reads one line, with `-Default`, `-AllowEmpty` and `-Validate`            |
| `Start-Spinner`         | Activity indicator for work of unknown duration                           |

> **Scope trap.** No strategy opens a live region, so `Start-ProgressScope` has
> nothing to set up — but **it is a real scope**, invoked with `&` like the
> PS7-Core one. This is deliberate: a pass-through without a scope would make code
> "work" here that would break once ported to PS7-Core. Any variable reassigned
> in the scriptblock (`=`, `+=`, `++`) creates a local copy lost on exit; mutating
> an object member (`$table[$k] = $v`, `$list.Add(...)`) works. To accumulate,
> use `[System.Collections.Generic.List[object]]`.

`Start-Spinner` covers work whose duration is unknown, where
`Write-ProgressBar` has no percentage to show. It **animates nothing** here: it
announces, then runs — animating would need a concurrent runspace for a purely
cosmetic gain.

`Start-Spinner` and `Start-ProgressScope` refuse each other, **in both
directions**. The constraint comes from PS7-Core, where Spectre can stack
neither a Status inside a Progress nor the reverse. There is no technical reason
for it here, and it is deliberate: allowing in 5.1 what PS7-Core refuses would
make code "work" that would break once ported — the same reasoning as for the
scope above.

#### Prompts without a console

`Read-Confirmation` and `Read-TextInput` must not block on a host where the
input is redirected (CI, pipe, test harness). There is a single rule: **return
the default if there is one, throw otherwise.**

| Call                                               | Redirected input     |
| -------------------------------------------------- | -------------------- |
| `Read-Confirmation -Message m`                     | `$false` (+ warning) |
| `Read-Confirmation -Message m -DefaultValue $true` | `$true` (+ warning)  |
| `Read-TextInput -Message m -Default d`             | `d` (+ warning)      |
| `Read-TextInput -Message m`                        | **throws**           |

`Read-Confirmation` always has a default, so it never throws: an unattended run
confirms nothing that nobody approved. `Read-TextInput` does not always have
one, and silently returning `''` would let a script carry on with a value nobody
chose. `-Default` is held to the same rules as a typed answer: empty without
`-AllowEmpty`, or rejected by `-Validate`, it throws rather than passing through
unchecked.

There is **no** `-Force` switch: a caller that wants to drive the
non-interactive mode already supplies `-DefaultValue` / `-Default`.

The `-Spinner` parameter of `Start-Spinner` is accepted but ignored: it exists
so that the signature stays identical to the PS7-Core one, where it selects the
Spectre animation style.

### PS5-Core.Crypto

| Function               | Role                                               |
| ---------------------- | -------------------------------------------------- |
| `Get-FileHashExtended` | Hash of a file (SHA256 / SHA1 / MD5), literal path |
| `Get-StringHash`       | Hash of a string                                   |
| `Test-FileIntegrity`   | Compares a file with an expected hash              |

### File logging

Logging is **opt-in**: until `Initialize-Logging` has been called, nothing is
written and no file is created.

```powershell
Import-Module PS5-Core
Initialize-Logging -Path "$env:LOCALAPPDATA\MyScript\run.log"

Write-StatusMessage "Processing started" -Type Info   # displays AND logs
Write-Log -Message "internal detail" -Level Debug     # logs only
```

| Function | Role |
| --- | --- |
| `Initialize-Logging -Path <f> [-MinimumLevel <n>]` | Turns the log on. May throw if the path is unusable. |
| `Write-Log -Message <m> [-Level <n>]` | Writes one line. Never throws. |
| `Get-LogContext` | Current state: `Enabled`, `Path`, `MinimumLevel`. |

Levels: `Debug` < `Info` (default) < `Warning` < `Error`.

`Write-StatusMessage` and `Write-Header` feed the log automatically.
`Write-ProgressBar` does not: progress would drown the trace.

There is **no rotation**: for one file per run, put a timestamp in `-Path`. A
write failure disables the log and emits a warning, without interrupting the
script.

## Source file encoding

The `.ps1`, `.psm1` and `.psd1` files are in **UTF-8 with BOM**, and must stay
so. Without a BOM, Windows PowerShell 5.1 reads a script as ANSI and corrupts
any non-ASCII character — including in string literals. This constraint is
specific to 5.1: PowerShell 7 assumes UTF-8 by default and does not share it.

## Versioning

**A single number for the whole library**: the four manifests carry the same
`ModuleVersion` and move together. The submodules never ship on their own, so a
version of their own would inform nobody and only drift. `ModuleVersion` is
authoritative; the `.NOTES` blocks carry no number, and the cumulative history
lives only in the root `ReleaseNotes`.

## Release

1. Bump the version of the four manifests in one command:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Update-Version.ps1 -Version 1.3.0
   ```

2. Describe the version in `CHANGELOG.md` and in `ReleaseNotes` of the root
   manifest (shown by the PowerShell Gallery). CI rejects an omission.
3. Merge into `main`. If the `vX.Y.Z` tag does not exist yet, `02-tag-sync`
   creates it with the GitHub release, then `03-publish` publishes the module to
   the PowerShell Gallery and attaches the `.nupkg` to the release. A merge
   without a version change publishes nothing.

A published version cannot be replaced. Details and failure recovery:
[.github/workflows/README.md](.github/workflows/README.md).

## Adding a function

Update `FunctionsToExport` in the `.psd1` **of the submodule and of the root** —
otherwise the function is not visible on import.

## Tests

The CI checks, in one command:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Invoke-Check.ps1
```

The full suite, which is broader, runs separately:

```powershell
.\tests\Test-PS5Core.ps1                        # automated suite, Bar strategy
.\tests\Test-PS5Core.ps1 -ProgressStyle Text    # same suite, Text strategy
```

The suite must pass in **both** strategies. It judges no rendering: it checks
contracts (bounds, refusals, scope-trap parity) and compares hashing with public
reference vectors.

### Comparing the two strategies

```powershell
.\tests\Show-UiProgress.Bar.ps1
.\tests\Show-UiProgress.Text.ps1
```

Two parts, defined in `tests/UiProgressChecks.ps1` — shared by the two
launchers, so that the strategies are measured in exactly the same way and do
not drift apart:

- **Robustness** — assertions that run without a terminal (`-SkipVisual`):
  bounds, refused parameters, `$null` on a mandatory parameter, scope nesting,
  reset after an exception, child-scope trap parity.
- **Rendering** — six scenarios to inspect **by eye** (`-OnlyVisual`), including
  the three that decide: progress with interleaved messages, a partial line
  (`-NoNewline`) followed by progress, and what is left in the output once the
  activity has completed. `-Thorough` adds the printing load.

> The rendering part only makes sense in a **real terminal**. With redirected
> output `Write-Progress` draws nothing: the `Bar` part would be empty and the
> comparison rigged in favour of `Text`. The script says so if it detects a
> redirection.

This is the part that must settle the default strategy. No assertion can answer
"does it display cleanly" — only a human in front of a real console can.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
