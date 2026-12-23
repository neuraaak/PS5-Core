<#
.SYNOPSIS
    Updates ModuleVersion in the four PS5-Core manifests.

.DESCRIPTION
    ModuleVersion in PS5-Core.psd1 is the source of truth for the version, and
    the three submodules carry the same number. This script rewrites the
    ModuleVersion line of the four manifests at once, preserving their encoding
    (UTF-8 with BOM) and their line endings (CRLF).

    It touches neither the CHANGELOG nor ReleaseNotes: those texts are still
    written by hand. Merging into main then creates the vX.Y.Z tag and the
    GitHub Release (02-tag-sync workflow).

.PARAMETER Version
    New version, in X.Y.Z format (semantic versioning, no suffix).

.EXAMPLE
    .\scripts\Update-Version.ps1 -Version 1.3.0

.EXAMPLE
    .\scripts\Update-Version.ps1 -Version 1.3.0 -WhatIf
#>
#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')]
    [string]$Version
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$moduleRoot = Join-Path -Path $repoRoot -ChildPath 'PS5-Core'
$manifests = @(
    'PS5-Core.psd1'
    'PS5-Core.Runtime\PS5-Core.Runtime.psd1'
    'PS5-Core.UI\PS5-Core.UI.psd1'
    'PS5-Core.Crypto\PS5-Core.Crypto.psd1'
) | ForEach-Object { Join-Path -Path $moduleRoot -ChildPath $_ }

# Explicit reads and writes in UTF-8 with BOM: Set-Content -Encoding UTF8 does add
# a BOM under 5.1, but also rewrites the line endings.
$utf8Bom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true
$pattern = "(?m)^(\s*ModuleVersion\s*=\s*)'[^']*'"

# Validate everything before writing anything: no partial update.
$updates = foreach ($path in $manifests) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Manifest not found: $path"
    }
    $content = [System.IO.File]::ReadAllText($path, $utf8Bom)
    $count = ([regex]::Matches($content, $pattern)).Count
    if ($count -ne 1) {
        throw "ModuleVersion line expected exactly once in $path, found $count time(s)."
    }
    [pscustomobject]@{
        Path    = $path
        Content = [regex]::Replace($content, $pattern, "`${1}'$Version'")
    }
}

foreach ($update in $updates) {
    if ($PSCmdlet.ShouldProcess($update.Path, "ModuleVersion = '$Version'")) {
        [System.IO.File]::WriteAllText($update.Path, $update.Content, $utf8Bom)
        Write-Host "Updated: $($update.Path)"
    }
}
