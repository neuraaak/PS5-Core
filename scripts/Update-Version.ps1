<#
.SYNOPSIS
    Met à jour ModuleVersion dans les quatre manifestes de PS5-Core.

.DESCRIPTION
    ModuleVersion de PS5-Core.psd1 est la source de vérité de la version, et
    les trois sous-modules portent le même numéro. Ce script réécrit la ligne
    ModuleVersion des quatre manifestes en une fois, en conservant leur
    encodage (UTF-8 avec BOM) et leurs fins de ligne (CRLF).

    Il ne touche ni au CHANGELOG ni à ReleaseNotes : ces textes restent à
    rédiger à la main. La fusion sur main crée ensuite le tag vX.Y.Z et la
    GitHub Release (workflow 02-tag-sync).

.PARAMETER Version
    Nouvelle version, au format X.Y.Z (versionnage sémantique, sans suffixe).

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

# Lecture et écriture explicites en UTF-8 avec BOM : Set-Content -Encoding UTF8
# ajoute bien un BOM sous 5.1, mais réécrit aussi les fins de ligne.
$utf8Bom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true
$pattern = "(?m)^(\s*ModuleVersion\s*=\s*)'[^']*'"

# Tout valider avant d'écrire quoi que ce soit : pas de mise à jour partielle.
$updates = foreach ($path in $manifests) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Manifeste introuvable : $path"
    }
    $content = [System.IO.File]::ReadAllText($path, $utf8Bom)
    $count = ([regex]::Matches($content, $pattern)).Count
    if ($count -ne 1) {
        throw "Ligne ModuleVersion attendue une seule fois dans $path, trouvée $count fois."
    }
    [pscustomobject]@{
        Path    = $path
        Content = [regex]::Replace($content, $pattern, "`${1}'$Version'")
    }
}

foreach ($update in $updates) {
    if ($PSCmdlet.ShouldProcess($update.Path, "ModuleVersion = '$Version'")) {
        [System.IO.File]::WriteAllText($update.Path, $update.Content, $utf8Bom)
        Write-Host "Mis à jour : $($update.Path)"
    }
}
