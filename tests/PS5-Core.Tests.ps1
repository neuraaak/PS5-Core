<#
.SYNOPSIS
    Tests Pester 5 de PS5-Core, executes par la CI.

.DESCRIPTION
    Sous-ensemble non interactif de Test-PS5Core.ps1 : manifestes, import du
    meta-module, surface exportee et hachage compare a des vecteurs de
    reference publics. Test-PS5Core.ps1 reste la suite complete.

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

    # Vecteurs de reference publics (« abc »).
    $script:AbcSha256 = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    $script:AbcMd5 = '900150983cd24fb0d6963f7d28e17f72'
}

AfterAll {
    Remove-Module PS5-Core -Force -ErrorAction SilentlyContinue
}

Describe 'Manifestes' {
    It '<Name> est un manifeste valide' -TestCases $Manifests {
        param($Path)
        { Test-ModuleManifest -Path $Path -ErrorAction Stop } | Should -Not -Throw
    }

    It '<Name> renseigne la licence et le projet' -TestCases $Manifests {
        param($Path)
        $data = (Import-PowerShellDataFile -LiteralPath $Path).PrivateData.PSData
        $data.LicenseUri | Should -Not -BeNullOrEmpty
        $data.ProjectUri | Should -Not -BeNullOrEmpty
    }

    It 'le depot contient les 4 manifestes attendus' {
        $Manifests.Count | Should -Be 4
    }
}

Describe 'Meta-module PS5-Core' {
    It 'est importe' {
        Get-Module PS5-Core | Should -Not -BeNullOrEmpty
    }

    It 'exporte <Name>' -TestCases $ExpectedFunctions {
        param($Name)
        Get-Command -Name $Name -Module PS5-Core* -ErrorAction SilentlyContinue |
            Should -Not -BeNullOrEmpty
    }
}

Describe 'PS5-Core.Crypto - hachage' {
    BeforeAll {
        $script:AbcFile = Join-Path $TestDrive 'abc.txt'
        [System.IO.File]::WriteAllBytes($AbcFile, [System.Text.Encoding]::ASCII.GetBytes('abc'))
        $script:BracketFile = Join-Path $TestDrive 'copie[1].txt'
        [System.IO.File]::WriteAllBytes($BracketFile, [System.Text.Encoding]::ASCII.GetBytes('abc'))
    }

    It 'Get-StringHash SHA256 correspond au vecteur de reference' {
        Get-StringHash -String 'abc' | Should -BeExactly $AbcSha256
    }

    It 'Get-StringHash honore -Algorithm MD5' {
        Get-StringHash -String 'abc' -Algorithm MD5 | Should -BeExactly $AbcMd5
    }

    It 'Get-StringHash honore -UpperCase' {
        Get-StringHash -String 'abc' -UpperCase | Should -BeExactly $AbcSha256.ToUpper()
    }

    It 'Get-FileHashExtended correspond au vecteur de reference' {
        Get-FileHashExtended -Path $AbcFile | Should -BeExactly $AbcSha256
    }

    It 'Get-FileHashExtended hache un nom contenant des crochets' {
        Get-FileHashExtended -Path $BracketFile | Should -BeExactly $AbcSha256
    }

    It 'Test-FileIntegrity accepte le hash attendu' {
        Test-FileIntegrity -Path $AbcFile -ExpectedHash $AbcSha256 | Should -BeTrue
    }

    It 'Test-FileIntegrity accepte le hash attendu en majuscules' {
        Test-FileIntegrity -Path $AbcFile -ExpectedHash $AbcSha256.ToUpper() | Should -BeTrue
    }
}
