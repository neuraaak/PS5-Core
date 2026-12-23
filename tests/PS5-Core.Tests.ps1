<#
.SYNOPSIS
    Pester 5 tests for PS5-Core, run by CI.

.DESCRIPTION
    Non-interactive subset of Test-PS5Core.ps1: manifests, meta-module import,
    exported surface and hashing compared with public reference vectors.
    Test-PS5Core.ps1 remains the full suite.

.EXAMPLE
    Invoke-Pester -Path .\tests
#>

#Requires -Version 5.1

BeforeDiscovery {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $script:Manifests = @(
        Get-ChildItem -Path (Join-Path $repoRoot 'PS5-Core') -Filter '*.psd1' -Recurse |
            ForEach-Object { @{ Path = $_.FullName; Name = $_.Name } }
    )
    $script:ExpectedFunctions = @(
        'Assert-PowerShell5', 'Initialize-Logging', 'Write-Log', 'Get-LogContext',
        'Initialize-EnhancedUI', 'Get-UIContext', 'Write-StatusMessage', 'Write-ProgressBar',
        'Start-ProgressScope', 'Write-Header', 'Write-Summary', 'Read-Selection',
        'Read-FolderSelection', 'Read-Confirmation', 'Read-TextInput', 'Start-Spinner',
        'Get-FileHashExtended', 'Get-StringHash', 'Test-FileIntegrity'
    ) | ForEach-Object { @{ Name = $_ } }
}

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $manifestPath = Join-Path $repoRoot 'PS5-Core\PS5-Core.psd1'
    Import-Module $manifestPath -Force -ErrorAction Stop

    # Public reference vectors ("abc").
    $script:AbcSha256 = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    $script:AbcMd5 = '900150983cd24fb0d6963f7d28e17f72'
}

AfterAll {
    Remove-Module PS5-Core -Force -ErrorAction SilentlyContinue
}

Describe 'Manifests' {
    It '<Name> is a valid manifest' -TestCases $Manifests {
        param($Path)
        { Test-ModuleManifest -Path $Path -ErrorAction Stop } | Should -Not -Throw
    }

    It '<Name> fills in the license and the project' -TestCases $Manifests {
        param($Path)
        $data = (Import-PowerShellDataFile -LiteralPath $Path).PrivateData.PSData
        $data.LicenseUri | Should -Not -BeNullOrEmpty
        $data.ProjectUri | Should -Not -BeNullOrEmpty
    }

    It 'the repository contains the 4 expected manifests' {
        $Manifests.Count | Should -Be 4
    }
}

Describe 'PS5-Core meta-module' {
    It 'is imported' {
        Get-Module PS5-Core | Should -Not -BeNullOrEmpty
    }

    It 'exports <Name>' -TestCases $ExpectedFunctions {
        param($Name)
        Get-Command -Name $Name -Module PS5-Core* -ErrorAction SilentlyContinue |
            Should -Not -BeNullOrEmpty
    }
}

Describe 'PS5-Core.Crypto - hashing' {
    BeforeAll {
        $script:AbcFile = Join-Path $TestDrive 'abc.txt'
        [System.IO.File]::WriteAllBytes($AbcFile, [System.Text.Encoding]::ASCII.GetBytes('abc'))
        $script:BracketFile = Join-Path $TestDrive 'copy[1].txt'
        [System.IO.File]::WriteAllBytes($BracketFile, [System.Text.Encoding]::ASCII.GetBytes('abc'))
    }

    It 'Get-StringHash SHA256 matches the reference vector' {
        Get-StringHash -String 'abc' | Should -BeExactly $AbcSha256
    }

    It 'Get-StringHash honours -Algorithm MD5' {
        Get-StringHash -String 'abc' -Algorithm MD5 | Should -BeExactly $AbcMd5
    }

    It 'Get-StringHash honours -UpperCase' {
        Get-StringHash -String 'abc' -UpperCase | Should -BeExactly $AbcSha256.ToUpper()
    }

    It 'Get-FileHashExtended matches the reference vector' {
        Get-FileHashExtended -Path $AbcFile | Should -BeExactly $AbcSha256
    }

    It 'Get-FileHashExtended hashes a name containing brackets' {
        Get-FileHashExtended -Path $BracketFile | Should -BeExactly $AbcSha256
    }

    It 'Test-FileIntegrity accepts the expected hash' {
        Test-FileIntegrity -Path $AbcFile -ExpectedHash $AbcSha256 | Should -BeTrue
    }

    It 'Test-FileIntegrity accepts the expected hash in uppercase' {
        Test-FileIntegrity -Path $AbcFile -ExpectedHash $AbcSha256.ToUpper() | Should -BeTrue
    }
}
