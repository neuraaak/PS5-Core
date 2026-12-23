<#
.SYNOPSIS
    Automated test suite for PS5-Core.

.DESCRIPTION
    Checks PS5-Core.Runtime (5.1 guard), PS5-Core.UI (contracts and folder
    selection) and PS5-Core.Crypto (hashing compared with public reference
    vectors, not with a second run of the same code).

    The suite must pass in BOTH progress strategies. Cases that inspect internals
    specific to one strategy are skipped cleanly in the other pass. It judges no
    RENDERING: that is the role of Show-UiProgress.Bar.ps1 / .Text.ps1, in a real
    terminal.

.PARAMETER ProgressStyle
    Strategy to test. Bar (default) or Text.

.PARAMETER OnlyRuntime
    Runs only the PS5-Core.Runtime tests.

.PARAMETER OnlyUI
    Runs only the PS5-Core.UI tests.

.EXAMPLE
    .\Test-PS5Core.ps1

.EXAMPLE
    .\Test-PS5Core.ps1 -ProgressStyle Text
#>

#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateSet('Bar', 'Text')]
    [string]$ProgressStyle = 'Bar',

    [switch]$OnlyRuntime,
    [switch]$OnlyUI
)

$ErrorActionPreference = 'Continue'

#region Test framework
################################################################################

$script:TestStats = @{ Pass = 0; Fail = 0; Skip = 0 }
$script:TestFailures = @()

function Write-TestHeader {
    param([string]$Title)
    Write-Host ""
    Write-Host ("=" * 72) -ForegroundColor Cyan
    Write-Host "  $Title" -ForegroundColor Cyan
    Write-Host ("=" * 72) -ForegroundColor Cyan
}

function Test-Case {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$Body
    )
    # Label printed AFTER the run: opening a partial line before calling the tested
    # code produces overwritten text as soon as a progress region is redrawn inside
    # it.
    try {
        $result = & $Body
        if ($result -is [string] -and $result -eq 'SKIP') {
            $script:TestStats.Skip++
            Write-Host ("  [{0,-56}] SKIP" -f $Name) -ForegroundColor Yellow
        }
        elseif ($result -eq $false) {
            $script:TestStats.Fail++
            $script:TestFailures += $Name
            Write-Host ("  [{0,-56}] FAIL" -f $Name) -ForegroundColor Red
        }
        else {
            $script:TestStats.Pass++
            Write-Host ("  [{0,-56}] OK" -f $Name) -ForegroundColor Green
        }
    }
    catch {
        $script:TestStats.Fail++
        $script:TestFailures += "$Name -> $($_.Exception.Message)"
        Write-Host ("  [{0,-56}] FAIL" -f $Name) -ForegroundColor Red
        Write-Host "    $($_.Exception.Message)" -ForegroundColor DarkRed
    }
}

function Test-Rejects {
    <#
        True when the call throws FOR A BUSINESS REASON. A plain try/catch is not
        enough: a missing command throws too, which would turn green a test written
        before the function - without proving anything.
    #>
    param([Parameter(Mandatory)][scriptblock]$Body)

    try {
        & $Body | Out-Null
        return $false
    }
    catch {
        return -not ($_.Exception -is [System.Management.Automation.CommandNotFoundException])
    }
}

#endregion


#region Setup
################################################################################

$repoRoot = Split-Path -Parent $PSScriptRoot
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) "PS5-Core-Tests-$([guid]::NewGuid().ToString('N').Substring(0,8))"
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

Write-Host ""
Write-Host "PS5-Core Test Suite" -ForegroundColor Magenta
Write-Host "  PowerShell     : $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
Write-Host "  Language mode  : $($ExecutionContext.SessionState.LanguageMode)"
Write-Host "  Modules        : $repoRoot"
Write-Host "  Progress style : $ProgressStyle"
Write-Host "  Temp dir       : $tempDir"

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

$null = Initialize-EnhancedUI -ProgressStyle $ProgressStyle

#endregion


#region PS5-Core.Runtime tests
################################################################################

if (-not $OnlyUI) {
    Write-TestHeader "PS5-Core.Runtime - Assert-PowerShell5"

    Test-Case "no-op on the current host (5.1 is a floor)" {
        try { Assert-PowerShell5; return $true } catch { return $false }
    }

    Test-Case "no-op with a deliberately low floor" {
        try { Assert-PowerShell5 -MinimumVersion '3.0'; return $true } catch { return $false }
    }

    Test-Case "throws when the host is below the requested floor" {
        try { Assert-PowerShell5 -MinimumVersion '99.0'; return $false }
        catch { return ($_.Exception.Message -match '99\.0') }
    }

    Test-Case "the guard also passes under PowerShell 7 (floor, not ceiling)" {
        # The guard answers 'recent enough?', never 'is this Windows PowerShell?'.
        # Under PS7 it must therefore pass: that is the definition of a floor.
        try { Assert-PowerShell5; return $true } catch { return $false }
    }
}

#endregion


#region PS5-Core.Runtime logging tests
################################################################################

if (-not $OnlyUI) {
    Write-TestHeader "PS5-Core.Runtime - Logging"

    Test-Case "no log file before Initialize-Logging" {
        $p = Join-Path $tempDir 'never-created.log'
        Write-Log -Message 'ignored'
        return (-not (Test-Path $p)) -and ((Get-LogContext).Enabled -eq $false)
    }

    Test-Case "Initialize-Logging creates the file and Write-Log appends a line" {
        $p = Join-Path $tempDir 'basic.log'
        Initialize-Logging -Path $p
        Write-Log -Message 'hello world'
        if (-not (Test-Path $p)) { return $false }
        $line = @(Get-Content -Path $p | Where-Object { $_ -ne '' })[-1]
        return ($line -match '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} \[INFO   \] hello world$')
    }

    Test-Case "Get-LogContext reports the active path and level" {
        $p = Join-Path $tempDir 'context.log'
        Initialize-Logging -Path $p -MinimumLevel Debug
        $ctx = Get-LogContext
        return ($ctx.Enabled -eq $true) -and ($ctx.MinimumLevel -eq 'Debug') -and ($ctx.Path -eq $p)
    }

    Test-Case "MinimumLevel filters out lower levels" {
        $p = Join-Path $tempDir 'filter.log'
        Initialize-Logging -Path $p -MinimumLevel Warning
        Write-Log -Message 'dropped' -Level Info
        Write-Log -Message 'kept' -Level Error
        $content = Get-Content -Path $p -Raw
        return ($content -notmatch 'dropped') -and ($content -match 'kept')
    }

    Test-Case "a write failure disables logging instead of throwing" {
        $sub = Join-Path $tempDir 'doomed'
        $p = Join-Path $sub 'ok-then-broken.log'
        Initialize-Logging -Path $p
        Write-Log -Message 'first'
        # The parent directory disappears: the next write cannot succeed.
        Remove-Item -Path $sub -Recurse -Force
        try {
            Write-Log -Message 'boom' -WarningAction SilentlyContinue
        }
        catch { return $false }
        return ((Get-LogContext).Enabled -eq $false)
    }

    Test-Case "Initialize-Logging throws on an unusable path" {
        try {
            Initialize-Logging -Path 'Z:\no-such-volume\deep\x.log'
            return $false
        }
        catch { return $true }
    }

    Test-Case "PROBE: .UI can resolve Write-Log across the nested boundary" {
        $ui = (Get-Module PS5-Core).NestedModules | Where-Object Name -eq 'PS5-Core.UI'
        if (-not $ui) { return $false }
        $resolved = & $ui { Get-Command Write-Log -ErrorAction SilentlyContinue }
        return ($null -ne $resolved)
    }

    Test-Case "Write-StatusMessage feeds the log with its Type as level" {
        $p = Join-Path $tempDir 'tee.log'
        Initialize-Logging -Path $p
        Write-StatusMessage 'teed message' -Type Warning 6>$null
        $content = Get-Content -Path $p -Raw
        return ($content -match '\[WARNING\] teed message')
    }

    Test-Case "Write-Header feeds the log at Info level" {
        $p = Join-Path $tempDir 'tee-header.log'
        Initialize-Logging -Path $p
        Write-Header 'Section title' 6>$null
        $content = Get-Content -Path $p -Raw
        return ($content -match '\[INFO   \] Section title')
    }

    Test-Case "Write-ProgressBar does NOT feed the log" {
        $p = Join-Path $tempDir 'tee-progress.log'
        Initialize-Logging -Path $p
        Write-ProgressBar -Activity 'Work' -Current 1 -Total 2 6>$null
        Write-ProgressBar -Activity 'Work' -Current 2 -Total 2 -Completed 6>$null
        $content = Get-Content -Path $p -Raw
        return ($content -notmatch 'Work')
    }

    Test-Case "the tee stays silent once logging has disabled itself" {
        $sub = Join-Path $tempDir 'tee-doomed'
        $p = Join-Path $sub 'off.log'
        Initialize-Logging -Path $p
        Remove-Item -Path $sub -Recurse -Force
        try {
            Write-StatusMessage 'no crash' -Type Info -WarningAction SilentlyContinue 6>$null
            return ((Get-LogContext).Enabled -eq $false)
        }
        catch { return $false }
    }
}

#endregion


#region PS5-Core.UI tests
################################################################################

if (-not $OnlyRuntime) {
    Write-TestHeader "PS5-Core.UI - contracts"

    Test-Case "Get-UIContext exposes the active strategy" {
        (Get-UIContext).ProgressStyle -eq $ProgressStyle
    }

    Test-Case "Get-UIContext reports the initialization" {
        (Get-UIContext).Initialized -eq $true
    }

    Test-Case "Initialize-EnhancedUI refuses an unknown strategy" {
        try { Initialize-EnhancedUI -ProgressStyle 'Nonexistent' | Out-Null; return $false }
        catch { return $true }
    }

    Test-Case "Initialize-EnhancedUI without a parameter does not re-resolve" {
        $before = (Get-UIContext).ProgressStyle
        $null = Initialize-EnhancedUI
        (Get-UIContext).ProgressStyle -eq $before
    }

    Test-Case "Write-StatusMessage declares AllowNull AND AllowEmptyString" {
        # Contract checked through the metadata: without BOTH, passing `$null to a
        # Mandatory parameter opens a prompt and hangs the script.
        $attrs = (Get-Command Write-StatusMessage).Parameters['Message'].Attributes
        $hasNull = @($attrs | Where-Object { $_ -is [System.Management.Automation.AllowNullAttribute] }).Count -eq 1
        $hasEmpty = @($attrs | Where-Object { $_ -is [System.Management.Automation.AllowEmptyStringAttribute] }).Count -eq 1
        $hasNull -and $hasEmpty
    }

    Test-Case "Write-StatusMessage accepts `$null without throwing or hanging" {
        Write-StatusMessage $null -Type Info
        $true
    }

    Test-Case "the six message types are accepted" {
        foreach ($t in 'Info', 'Success', 'Warning', 'Error', 'Skipped', 'Debug') {
            Write-StatusMessage "type $t" -Type $t
        }
        $true
    }

    Test-Case "no public function exposes a strategy parameter" {
        # The choice depends on the environment, not on the call site: if a strategy
        # parameter appeared elsewhere, that principle would be broken.
        $offenders = @()
        foreach ($n in 'Write-StatusMessage', 'Write-ProgressBar', 'Write-Header', 'Write-Summary', 'Read-Selection', 'Read-FolderSelection', 'Start-ProgressScope') {
            if ((Get-Command $n).Parameters.Keys -contains 'ProgressStyle') { $offenders += $n }
        }
        $offenders.Count -eq 0
    }

    Test-Case "Start-ProgressScope refuses nesting" {
        try { Start-ProgressScope { Start-ProgressScope { } }; return $false }
        catch { return $true }
    }

    Test-Case "Start-ProgressScope resets the state after an exception" {
        try { Start-ProgressScope { throw 'boom' } } catch { }
        Start-ProgressScope { $true }
    }

    Test-Case "Start-ProgressScope opens a REAL child scope" {
        # Trap parity with PS7-Core: a reassignment is lost, an object mutation is
        # kept. A pass-through without a scope would make code 'work' here that would
        # break once ported to PS7-Core.
        # The value seen INSIDE the scope is stored in the bag, which survives:
        # without reading it back, the case would also pass if the assignment had no
        # effect, and would not prove that it is the EXIT that loses it.
        $counter = 0
        $bag = @{ n = 0 }
        Start-ProgressScope { $counter = 99; $bag['seen'] = $counter; $bag['n'] = 42 } | Out-Null
        ($counter -eq 0) -and ($bag['seen'] -eq 99) -and ($bag['n'] -eq 42)
    }

    Test-Case "Write-ProgressBar tolerates Total = 0" {
        Write-ProgressBar -Activity "Zero" -Current 0 -Total 0
        Write-ProgressBar -Activity "Zero" -Completed
        $true
    }

    Test-Case "Write-Header tolerates a title wider than the console" {
        Write-Header ("T" * 400)
        $true
    }

    if ($ProgressStyle -eq 'Text') {
        Test-Case "Text: the number of lines is bounded by the steps" {
            $lines = @(& {
                    for ($i = 1; $i -le 200; $i++) { Write-ProgressBar -Activity 'Step' -Current $i -Total 200 }
                    Write-ProgressBar -Activity 'Step' -Completed
                } 6>&1)
            $steps = @($lines | Where-Object { "$_" -match 'Step' })
            $steps.Count -le 12 -and $steps.Count -ge 2
        }

        Test-Case "Text: Completed leaves a trace in the stream" {
            $lines = @(& {
                    Write-ProgressBar -Activity 'Trace' -Current 1 -Total 10
                    Write-ProgressBar -Activity 'Trace' -Completed
                } 6>&1)
            @($lines | Where-Object { "$_" -match 'done' }).Count -eq 1
        }
    }
    else {
        Test-Case "Text: the number of lines is bounded by the steps" { 'SKIP' }
        Test-Case "Text: Completed leaves a trace in the stream" { 'SKIP' }
    }

    Write-TestHeader "PS5-Core.UI - Read-FolderSelection"

    $rfsRoot = Join-Path $tempDir 'rfs'
    New-Item -ItemType Directory -Path $rfsRoot -Force | Out-Null
    foreach ($n in 'kept-a', 'kept-b', 'excluded-a') {
        New-Item -ItemType Directory -Path (Join-Path $rfsRoot $n) -Force | Out-Null
    }
    New-Item -ItemType Directory -Path (Join-Path (Join-Path $rfsRoot 'kept-a') 'child') -Force | Out-Null

    Test-Case "non-interactive returns the direct subfolders" {
        (@(Read-FolderSelection -Path $rfsRoot)).Count -eq 3
    }

    Test-Case "nested subfolders are not returned" {
        $r = @(Read-FolderSelection -Path $rfsRoot)
        -not ($r -contains (Join-Path (Join-Path $rfsRoot 'kept-a') 'child'))
    }

    Test-Case "excluded names are left out" {
        $r = @(Read-FolderSelection -Path $rfsRoot -ExcludeName 'excluded-a')
        ($r.Count -eq 2) -and -not ($r -contains (Join-Path $rfsRoot 'excluded-a'))
    }

    Test-Case "the exclusion is case-insensitive" {
        (@(Read-FolderSelection -Path $rfsRoot -ExcludeName 'EXCLUDED-A')).Count -eq 2
    }

    Test-Case "a nonexistent path throws" {
        try { Read-FolderSelection -Path (Join-Path $tempDir 'does-not-exist') | Out-Null; return $false }
        catch { return $true }
    }

    Test-Case "-Interactive with redirected input keeps everything" {
        if (-not [Console]::IsInputRedirected) { return 'SKIP' }
        (@(Read-FolderSelection -Path $rfsRoot -ExcludeName 'excluded-a' -Interactive)).Count -eq 2
    }
}

#endregion


#region PS5-Core.UI — Read-Confirmation

if (-not $OnlyRuntime) {
    Write-TestHeader "PS5-Core.UI — Read-Confirmation"

    # These assertions rely on [Console]::IsInputRedirected: in this test host stdin
    # IS redirected, so the non-interactive guard decides and no prompt blocks the
    # pass.

    Test-Case "redirected input returns the false default" {
        (Read-Confirmation -Message 'Continue?') -eq $false
    }

    Test-Case "redirected input returns an explicit -DefaultValue" {
        (Read-Confirmation -Message 'Continue?' -DefaultValue $true) -eq $true
    }

    Test-Case "returns a real boolean, not a string" {
        (Read-Confirmation -Message 'Continue?' -DefaultValue $true) -is [bool]
    }
}

#endregion


#region PS5-Core.UI — Read-TextInput

if (-not $OnlyRuntime) {
    Write-TestHeader "PS5-Core.UI — Read-TextInput"

    Test-Case "redirected input returns -Default" {
        (Read-TextInput -Message 'Name?' -Default 'fallback') -eq 'fallback'
    }

    Test-Case "redirected input without -Default throws" {
        Test-Rejects { Read-TextInput -Message 'Name?' }
    }

    Test-Case "an empty -Default is accepted with -AllowEmpty" {
        (Read-TextInput -Message 'Name?' -Default '' -AllowEmpty) -eq ''
    }

    Test-Case "an empty -Default without -AllowEmpty throws" {
        Test-Rejects { Read-TextInput -Message 'Name?' -Default '' }
    }

    Test-Case "a -Default refused by -Validate throws" {
        Test-Rejects { Read-TextInput -Message 'Number?' -Default 'abc' -Validate { $_ -match '^\d+$' } }
    }

    Test-Case "a -Default accepted by -Validate is returned" {
        (Read-TextInput -Message 'Number?' -Default '42' -Validate { $_ -match '^\d+$' }) -eq '42'
    }
}

#endregion


#region PS5-Core.UI — Start-Spinner

if (-not $OnlyRuntime) {
    Write-TestHeader "PS5-Core.UI — Start-Spinner"

    Test-Case "returns the scriptblock value" {
        (Start-Spinner -Message 'Work' -ScriptBlock { 'finished' }) -eq 'finished'
    }

    Test-Case "refuses nesting" {
        Test-Rejects {
            Start-Spinner -Message 'outer' -ScriptBlock {
                Start-Spinner -Message 'inner' -ScriptBlock { }
            }
        }
    }

    Test-Case "refuses to be called inside Start-ProgressScope" {
        # Contract taken as is from PS7-Core: the ban comes from Spectre there, which
        # cannot stack a Status inside a Progress. There is no Spectre here, but the
        # public surface of the two libraries must stay the same - a script valid on
        # one must not break on the other.
        Test-Rejects {
            Start-ProgressScope -ScriptBlock {
                Start-Spinner -Message 'inner' -ScriptBlock { }
            }
        }
    }

    Test-Case "refuses Start-ProgressScope inside it" {
        Test-Rejects {
            Start-Spinner -Message 'outer' -ScriptBlock {
                Start-ProgressScope -ScriptBlock { }
            }
        }
    }

    Test-Case "a scriptblock error propagates" {
        Test-Rejects { Start-Spinner -Message 'Work' -ScriptBlock { throw 'boom' } }
    }

    Test-Case "the state is reset after a failed scriptblock" {
        # Without cleanup in finally, the sentinel would stay armed and this second
        # call would fail with "nesting refused".
        try { Start-Spinner -Message 'Work' -ScriptBlock { throw 'boom' } } catch { }
        (Start-Spinner -Message 'Work' -ScriptBlock { 'ok' }) -eq 'ok'
    }
}

#endregion


#region PS5-Core.Crypto tests
################################################################################

if (-not $OnlyRuntime -and -not $OnlyUI) {
    Write-TestHeader "PS5-Core.Crypto - hashing"

    # Public reference vectors: hashing is an exact contract, so compare with known
    # constants rather than with a second run of the same code.
    $abcSha256 = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    $abcMd5 = '900150983cd24fb0d6963f7d28e17f72'

    $cryptoDir = Join-Path $tempDir 'crypto'
    New-Item -ItemType Directory -Path $cryptoDir -Force | Out-Null

    $abcFile = Join-Path $cryptoDir 'abc.txt'
    [System.IO.File]::WriteAllBytes($abcFile, [System.Text.Encoding]::ASCII.GetBytes('abc'))

    # Canonical name of a downloaded duplicate, and a wildcard pattern for -Path: it
    # is the case that tells Test-Path -Path from -LiteralPath.
    $bracketFile = Join-Path $cryptoDir 'copy[1].txt'
    [System.IO.File]::WriteAllBytes($bracketFile, [System.Text.Encoding]::ASCII.GetBytes('abc'))

    Test-Case "Get-StringHash SHA256 matches the reference vector" {
        (Get-StringHash -String 'abc') -eq $abcSha256
    }

    Test-Case "Get-StringHash honours -Algorithm and -UpperCase" {
        ((Get-StringHash -String 'abc' -Algorithm MD5) -eq $abcMd5) -and
        ((Get-StringHash -String 'abc' -UpperCase) -eq $abcSha256.ToUpper())
    }

    Test-Case "Get-StringHash takes the encoding into account" {
        (Get-StringHash -String 'abc' -Encoding Unicode) -ne $abcSha256
    }

    Test-Case "Get-FileHashExtended matches the reference vector" {
        (Get-FileHashExtended -Path $abcFile) -eq $abcSha256
    }

    Test-Case "Get-FileHashExtended hashes a name containing brackets" {
        (Get-FileHashExtended -Path $bracketFile) -eq $abcSha256
    }

    Test-Case "Get-FileHashExtended reports a missing file" {
        $null -eq (Get-FileHashExtended -Path (Join-Path $cryptoDir 'missing.txt') -ErrorAction SilentlyContinue)
    }

    Test-Case "Get-FileHashExtended refuses a directory" {
        $null -eq (Get-FileHashExtended -Path $cryptoDir -ErrorAction SilentlyContinue)
    }

    Test-Case "Test-FileIntegrity accepts the expected hash, whatever the case" {
        (Test-FileIntegrity -Path $abcFile -ExpectedHash $abcSha256) -and
        (Test-FileIntegrity -Path $abcFile -ExpectedHash $abcSha256.ToUpper())
    }

    Test-Case "Test-FileIntegrity refuses a different hash" {
        -not (Test-FileIntegrity -Path $abcFile -ExpectedHash ('0' * 64) -WarningAction SilentlyContinue)
    }

    Test-Case "Test-FileIntegrity compares with the requested algorithm" {
        Test-FileIntegrity -Path $abcFile -ExpectedHash $abcMd5 -Algorithm MD5
    }

    Test-Case "Test-FileIntegrity returns false on a missing file" {
        -not (Test-FileIntegrity -Path (Join-Path $cryptoDir 'missing.txt') -ExpectedHash $abcSha256 -ErrorAction SilentlyContinue)
    }
}

#endregion


#region Final report
################################################################################

Write-Host ""
Write-Host ("=" * 72) -ForegroundColor Cyan
Write-Host "  Results ($ProgressStyle)" -ForegroundColor Cyan
Write-Host ("=" * 72) -ForegroundColor Cyan
Write-Host ("  PASS : {0}" -f $script:TestStats.Pass) -ForegroundColor Green
Write-Host ("  FAIL : {0}" -f $script:TestStats.Fail) -ForegroundColor Red
Write-Host ("  SKIP : {0}" -f $script:TestStats.Skip) -ForegroundColor Yellow

if ($script:TestFailures.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($f in $script:TestFailures) {
        Write-Host "    - $f" -ForegroundColor Red
    }
}

try { Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue } catch { }

Write-Host ""
exit ([int]($script:TestStats.Fail -gt 0))

#endregion
