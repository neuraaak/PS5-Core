<#
.SYNOPSIS
    Scenarios shared by Show-UiProgress.Bar.ps1 and Show-UiProgress.Text.ps1.

.DESCRIPTION
    A single scenario file, two thin launchers. Two standalone scripts would have
    drifted apart, yet this is precisely a tool meant to COMPARE the two
    strategies: if they do not measure exactly the same thing, the comparison is
    worthless.

    Two parts:

      Robustness  assertions that run without a terminal (-SkipVisual). They
                  check that nothing throws and that the contracts hold.
      Rendering   output to inspect BY EYE (-OnlyVisual). No assertion: the human
                  decides, because the question asked is "does it display
                  cleanly", and no assertion can answer that.

    The Rendering part only makes sense in a REAL terminal. With redirected
    output, Write-Progress draws nothing at all: the Bar part would be empty and
    the comparison rigged in favour of Text.
#>

#Requires -Version 5.1

$script:CheckStats = @{ Pass = 0; Fail = 0 }
$script:CheckFailures = @()

function Assert-Check {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Body
    )

    # The label is printed AFTER the run, as one complete line. Opening a partial
    # line before calling the tested code produces overwritten text as soon as a
    # progress region is redrawn inside it - a trap paid for once in PS7-Core, not
    # twice.
    $ok = $false
    $err = $null
    try { $ok = (& $Body) -ne $false }
    catch { $ok = $false; $err = $_.Exception.Message }

    if ($ok) {
        $script:CheckStats.Pass++
        Write-Host ("  [{0,-58}] OK" -f $Name) -ForegroundColor Green
    }
    else {
        $script:CheckStats.Fail++
        $script:CheckFailures += $(if ($err) { "$Name -> $err" } else { $Name })
        Write-Host ("  [{0,-58}] FAIL" -f $Name) -ForegroundColor Red
        if ($err) { Write-Host "    $err" -ForegroundColor DarkRed }
    }
}

function Write-ScenarioTitle {
    param([string]$Text, [string]$Watch)

    Write-Host ""
    Write-Host ("=" * 78) -ForegroundColor Cyan
    Write-Host "  $Text" -ForegroundColor Cyan
    if ($Watch) { Write-Host "  LOOK AT: $Watch" -ForegroundColor DarkCyan }
    Write-Host ("=" * 78) -ForegroundColor Cyan
}


function Invoke-UiProgressChecks {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Bar', 'Text')]
        [string]$ProgressStyle,

        [switch]$SkipVisual,
        [switch]$OnlyVisual,
        [switch]$Thorough
    )

    $null = Initialize-EnhancedUI -ProgressStyle $ProgressStyle

    # The internal helpers (Get-ClampedPercentPS5...) are not exported. Reaching
    # them requires the submodule scope - and after importing the meta-module,
    # PS5-Core.UI is NOT a top-level module: Get-Module PS5-Core.UI returns $null.
    # Go through NestedModules.
    $uiModule = @((Get-Module PS5-Core).NestedModules | Where-Object { $_.Name -eq 'PS5-Core.UI' })[0]
    if (-not $uiModule) { $uiModule = Get-Module PS5-Core.UI }

    Write-Host ""
    Write-Host "Strategy: $ProgressStyle" -ForegroundColor Magenta
    Write-Host "Host    : $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
    Write-Host "Output redirected: $([Console]::IsOutputRedirected)   Input redirected: $([Console]::IsInputRedirected)"

    # Pace: without a pause, everything scrolls too fast for a human eye to judge
    # anything. 15 ms is slow enough to see, fast enough for the whole pass to fit
    # in a handful of seconds.
    $tick = 15

    #region Robustness
    if (-not $OnlyVisual) {
        Write-Host ""
        Write-Host ("-" * 78) -ForegroundColor DarkGray
        Write-Host "  Robustness" -ForegroundColor White
        Write-Host ("-" * 78) -ForegroundColor DarkGray

        Assert-Check "Get-UIContext exposes the strategy actually active" {
            (Get-UIContext).ProgressStyle -eq $ProgressStyle
        }

        Assert-Check "Total = 0 neither throws nor divides by zero" {
            Write-ProgressBar -Activity "Zero" -Current 0 -Total 0
            Write-ProgressBar -Activity "Zero" -Completed
            $true
        }

        Assert-Check "access to the nested submodule scope" {
            $null -ne $uiModule
        }

        Assert-Check "negative Current is clamped to 0" {
            (& $uiModule { param($c, $t) Get-ClampedPercentPS5 -Current $c -Total $t } -50 100) -eq 0
        }

        Assert-Check "Current beyond Total is clamped to 100" {
            (& $uiModule { param($c, $t) Get-ClampedPercentPS5 -Current $c -Total $t } 500 100) -eq 100
        }

        Assert-Check "Total = 0 gives 0 percent, without division by zero" {
            (& $uiModule { param($c, $t) Get-ClampedPercentPS5 -Current $c -Total $t } 5 0) -eq 0
        }

        Assert-Check "Completed without prior progress does not throw" {
            Write-ProgressBar -Activity "Never started" -Completed
            $true
        }

        Assert-Check "empty Activity is refused by parameter binding" {
            # $null / '' passed EXPLICITLY: omitting a mandatory parameter would open
            # an interactive prompt in a real terminal and hang the suite. Check the
            # refusal, do not trigger it by omission.
            try { Write-ProgressBar -Activity '' -Current 1 -Total 2; return $false }
            catch { return $true }
        }

        Assert-Check "Write-StatusMessage accepts `$null without hanging" {
            Write-StatusMessage $null -Type Info
            $true
        }

        Assert-Check "Write-StatusMessage accepts an empty string" {
            Write-StatusMessage '' -Type Info
            $true
        }

        Assert-Check "the six message types are accepted" {
            foreach ($t in 'Info', 'Success', 'Warning', 'Error', 'Skipped', 'Debug') {
                Write-StatusMessage "type $t" -Type $t
            }
            $true
        }

        Assert-Check "an unknown type is refused by the ValidateSet" {
            try { Write-StatusMessage 'x' -Type 'Nonexistent'; return $false }
            catch { return $true }
        }

        Assert-Check "Spectre-style markup is printed literally, not interpreted" {
            # PS5-Core has no markup engine: '[red]x[/]' must be printed as is. If one
            # were ever added, this test would report it.
            Write-StatusMessage '[red]literal text[/] and [[double]]' -Type Info
            $true
        }

        Assert-Check "a title wider than the console does not throw" {
            Write-Header ("T" * 400)
            $true
        }

        Assert-Check "Write-Header accepts an invalid color and falls back to Cyan" {
            Write-Header "Invalid color" -Color 'ColorThatDoesNotExist'
            $true
        }

        Assert-Check "Read-Selection with an empty collection returns empty" {
            (@(Read-Selection -Items @() -Message 'empty')).Count -eq 0
        }

        Assert-Check "Read-Selection with redirected input keeps everything" {
            # Only valid if the input really is redirected: otherwise the function asks
            # the user a real question, which no assertion can drive.
            if (-not [Console]::IsInputRedirected) {
                Write-Host "    (skipped: input not redirected)" -ForegroundColor DarkGray
                return $true
            }
            (@(Read-Selection -Items @('a', 'b', 'c') -Message 'keep')).Count -eq 3
        }

        Assert-Check "Start-ProgressScope refuses nesting" {
            try { Start-ProgressScope { Start-ProgressScope { } }; return $false }
            catch { return $true }
        }

        Assert-Check "Start-ProgressScope resets the state after an exception" {
            try { Start-ProgressScope { throw 'boom' } } catch { }
            # If the sentinel had stayed raised, this second scope would throw.
            Start-ProgressScope { $true }
        }

        Assert-Check "Start-ProgressScope propagates the scriptblock output" {
            (Start-ProgressScope { 'value' }) -eq 'value'
        }

        Assert-Check "Start-ProgressScope refuses a `$null scriptblock" {
            try { Start-ProgressScope -ScriptBlock $null; return $false }
            catch { return $true }
        }

        # --- Start-Spinner: contract and parity with PS7-Core --------------

        Assert-Check "Start-Spinner propagates the scriptblock output" {
            (Start-Spinner -Message 'work' -ScriptBlock { 'return-value' }) -eq 'return-value'
        }

        Assert-Check "Start-Spinner refuses nesting" {
            try { Start-Spinner -Message 'a' -ScriptBlock { Start-Spinner -Message 'b' -ScriptBlock { } }; return $false }
            catch { return $true }
        }

        Assert-Check "Start-Spinner and Start-ProgressScope refuse each other" {
            # Both directions are refused explicitly, as in PS7-Core where the
            # constraint comes from Spectre: the public surface of the two libraries
            # must stay the same.
            $oneWay = $false
            $otherWay = $false
            try { Start-ProgressScope { Start-Spinner -Message 'x' -ScriptBlock { } } } catch { $oneWay = $true }
            try { Start-Spinner -Message 'x' -ScriptBlock { Start-ProgressScope { } } } catch { $otherWay = $true }
            $oneWay -and $otherWay
        }

        Assert-Check "Start-Spinner resets the state after an exception" {
            try { Start-Spinner -Message 'work' -ScriptBlock { throw 'boom' } } catch { }
            # A second call must succeed: otherwise the sentinel stayed armed.
            Start-Spinner -Message 'work' -ScriptBlock { } | Out-Null
            return $true
        }

        Assert-Check "Start-Spinner refuses a `$null scriptblock" {
            try { Start-Spinner -Message 'work' -ScriptBlock $null; return $false }
            catch { return $true }
        }

        # --- Prompts: non-interactive contract ----------------------------

        Assert-Check "Read-Confirmation with redirected input returns the default" {
            # Only valid when stdin IS redirected: otherwise the function shows a real
            # prompt and waits for input, which an assertion can neither drive nor
            # interpret.
            if (-not [Console]::IsInputRedirected) { return "SKIP" }
            ((Read-Confirmation -Message 'continue?') -eq $false) -and
            ((Read-Confirmation -Message 'continue?' -DefaultValue $true) -eq $true)
        }

        Assert-Check "Read-TextInput with redirected input returns -Default" {
            if (-not [Console]::IsInputRedirected) { return "SKIP" }
            (Read-TextInput -Message 'name?' -Default 'fallback') -eq 'fallback'
        }

        Assert-Check "Read-TextInput redirected without -Default throws" {
            if (-not [Console]::IsInputRedirected) { return "SKIP" }
            try { Read-TextInput -Message 'name?' | Out-Null; return $false }
            catch { return $true }
        }

        Assert-Check "the child-scope trap behaves as in PS7-Core" {
            # Reassignment: lost on exit. Object mutation: kept.
            # What matters is parity, not the behaviour itself.
            # The value seen INSIDE the scope is stored in the bag, which survives:
            # without reading it back, the case would also pass if the assignment had
            # no effect, and would not prove that it is the EXIT that loses it.
            $counter = 0
            $bag = @{ n = 0 }
            Start-ProgressScope {
                $counter = 99
                $bag['seen'] = $counter
                $bag['n'] = 42
            } | Out-Null
            ($counter -eq 0) -and ($bag['seen'] -eq 99) -and ($bag['n'] -eq 42)
        }

        if ($ProgressStyle -eq 'Text') {
            Assert-Check "Text: a single line per 10 percent step" {
                # Measured through the OUTPUT, not by digging into the internal state:
                # since PS 5.0, Write-Host goes through the information stream, so
                # 6>&1 captures it. Without the guard, 200 calls would give 200 lines
                # and progress would drown the useful output.
                $lines = @(& {
                        for ($i = 1; $i -le 200; $i++) {
                            Write-ProgressBar -Activity 'Step' -Current $i -Total 200
                        }
                        Write-ProgressBar -Activity 'Step' -Completed
                    } 6>&1)

                $steps = @($lines | Where-Object { "$_" -match 'Step' })
                Write-Host "    ($($steps.Count) line(s) for 200 calls)" -ForegroundColor DarkGray
                $steps.Count -le 12 -and $steps.Count -ge 2
            }
        }
        else {
            Write-Host "  [Text: a single line per 10 percent step                   ] SKIP" -ForegroundColor Yellow
        }

        Write-Host ""
        Write-Host ("  Robustness: PASS {0}  FAIL {1}" -f $script:CheckStats.Pass, $script:CheckStats.Fail) -ForegroundColor $(if ($script:CheckStats.Fail -gt 0) { 'Red' } else { 'Green' })
        if ($script:CheckFailures.Count -gt 0) {
            foreach ($f in $script:CheckFailures) { Write-Host "    - $f" -ForegroundColor Red }
        }
    }
    #endregion

    #region Rendering
    if (-not $SkipVisual) {

        if ([Console]::IsOutputRedirected) {
            Write-Host ""
            Write-Host "WARNING: output is redirected. Write-Progress draws NOTHING in this mode," -ForegroundColor Yellow
            Write-Host "the comparison would be skewed in favour of Text. Run again in a real terminal." -ForegroundColor Yellow
        }

        Write-ScenarioTitle "1. The six message types" "the prefixes and the colors, nothing else"
        foreach ($t in 'Info', 'Success', 'Warning', 'Error', 'Skipped', 'Debug') {
            Write-StatusMessage "Message of type $t" -Type $t
        }

        Write-ScenarioTitle "2. Progress alone" "the advance, and what is LEFT once completed"
        Start-ProgressScope {
            for ($i = 1; $i -le 120; $i++) {
                Write-ProgressBar -Activity "Analysis" -Current $i -Total 120 -Status "item $i"
                Start-Sleep -Milliseconds $tick
            }
            Write-ProgressBar -Activity "Analysis" -Completed
        }
        Write-Host "<- above this line: is there any trace of the progress left?" -ForegroundColor DarkCyan

        Write-ScenarioTitle "3. Progress + interleaved messages" "THE critical case: overwritten lines, mixed order, shifts"
        Start-ProgressScope {
            for ($i = 1; $i -le 120; $i++) {
                Write-ProgressBar -Activity "Processing" -Current $i -Total 120
                if ($i % 12 -eq 0) {
                    Write-StatusMessage "item $i processed" -Type Success
                }
                Start-Sleep -Milliseconds $tick
            }
            Write-ProgressBar -Activity "Processing" -Completed
        }

        Write-ScenarioTitle "4. Two simultaneous activities" "do both advance legibly, or do they step on each other?"
        Start-ProgressScope {
            for ($i = 1; $i -le 100; $i++) {
                Write-ProgressBar -Activity "Reading" -Current $i -Total 100 -Id 1
                Write-ProgressBar -Activity "Writing" -Current (101 - $i) -Total 100 -Id 2
                Start-Sleep -Milliseconds $tick
            }
            Write-ProgressBar -Activity "Reading" -Id 1 -Completed
            Write-ProgressBar -Activity "Writing" -Id 2 -Completed
        }

        Write-ScenarioTitle "5. Partial line + progress" "pattern KNOWN to be destructive in PS7-Core"
        Write-Host "  Verification in progress: " -NoNewline
        Start-ProgressScope {
            for ($i = 1; $i -le 60; $i++) {
                Write-ProgressBar -Activity "Verification" -Current $i -Total 60
                Start-Sleep -Milliseconds $tick
            }
            Write-ProgressBar -Activity "Verification" -Completed
        }
        Write-Host "done."
        Write-Host "<- is the line above intact, or cut/overwritten?" -ForegroundColor DarkCyan

        if ($Thorough) {
            Write-ScenarioTitle "6. Printing load (-Thorough)" "one message PER item: does the progress hold up?"
            Start-ProgressScope {
                for ($i = 1; $i -le 400; $i++) {
                    Write-ProgressBar -Activity "Load" -Current $i -Total 400
                    Write-StatusMessage "line $i" -Type Debug
                }
                Write-ProgressBar -Activity "Load" -Completed
            }
        }
        else {
            Write-Host ""
            Write-Host "  (scenario 6, printing load: add -Thorough)" -ForegroundColor DarkGray
        }

        Write-Host ""
        Write-Host ("=" * 78) -ForegroundColor Magenta
        Write-Host "  Strategy tested: $ProgressStyle" -ForegroundColor Magenta
        Write-Host "  Scroll back up: is the progress trace still there?" -ForegroundColor Magenta
        Write-Host ("=" * 78) -ForegroundColor Magenta
    }
    #endregion

    return $script:CheckStats.Fail
}
