<#
.SYNOPSIS
    Checks the "Text" progress strategy: robustness + rendering.

.DESCRIPTION
    Thin launcher. All the scenarios live in UiProgressChecks.ps1, shared with
    Show-UiProgress.Bar.ps1: it is the only way to be sure that both strategies
    are measured in exactly the same way.

    Unlike Bar, this strategy opens no console region: its rendering is therefore
    identical in a terminal, in a file and in a scheduled task. The visual part
    must still be compared side by side with the Bar one, in the SAME terminal,
    for the comparison to be fair.

.PARAMETER SkipVisual
    Runs only the robustness assertions.

.PARAMETER OnlyVisual
    Runs only the visual part.

.PARAMETER Thorough
    Adds the printing-load scenario (one message per item).

.EXAMPLE
    .\Show-UiProgress.Text.ps1
#>

#Requires -Version 5.1

[CmdletBinding()]
param(
    [switch]$SkipVisual,
    [switch]$OnlyVisual,
    [switch]$Thorough
)

$repoRoot = Split-Path -Parent $PSScriptRoot

if ($env:PSModulePath -notlike "*$repoRoot*") {
    $env:PSModulePath += ";$repoRoot"
}

try {
    Import-Module PS5-Core -Force -ErrorAction Stop
}
catch {
    Write-Host "FATAL: cannot load PS5-Core: $_" -ForegroundColor Red
    exit 2
}

. (Join-Path $PSScriptRoot 'UiProgressChecks.ps1')

$failures = Invoke-UiProgressChecks -ProgressStyle 'Text' -SkipVisual:$SkipVisual -OnlyVisual:$OnlyVisual -Thorough:$Thorough

exit ([int]($failures -gt 0))
