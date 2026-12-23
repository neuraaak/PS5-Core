<#
.SYNOPSIS
    Checks the "Bar" progress strategy: robustness + rendering.

.DESCRIPTION
    Thin launcher. All the scenarios live in UiProgressChecks.ps1, shared with
    Show-UiProgress.Text.ps1: it is the only way to be sure that both strategies
    are measured in exactly the same way.

    The rendering part only makes sense in a REAL terminal: with redirected
    output, Write-Progress draws nothing and the comparison would be skewed.

.PARAMETER SkipVisual
    Runs only the robustness assertions. Usable without a terminal.

.PARAMETER OnlyVisual
    Runs only the visual part.

.PARAMETER Thorough
    Adds the printing-load scenario (one message per item).

.EXAMPLE
    .\Show-UiProgress.Bar.ps1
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

$failures = Invoke-UiProgressChecks -ProgressStyle 'Bar' -SkipVisual:$SkipVisual -OnlyVisual:$OnlyVisual -Thorough:$Thorough

exit ([int]($failures -gt 0))
