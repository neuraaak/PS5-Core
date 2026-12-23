<#
    Invariant console rendering of PS5-Core.UI - the part that does NOT depend on
    the progress strategy: status messages, header, selection prompt.

    Dot-sourced by PS5-Core.UI.psm1 at load time, so these functions live in the
    module scope and see the $script:* variables. They are internal: only the
    public functions of the .psm1 are exported.

    5.1 constraint assumed everywhere here: cmdlets first, no .NET call that is
    not a simple property read. In practice, no [Math]::Min and no Add-Type -
    they are the first two things a host locked down in Constrained Language Mode
    refuses, and neither brings anything here.

    Deliberate difference from the native PS7-Core backend: that one enables
    VT100 processing through a Win32 P/Invoke, needed by the Spectre prompts.
    There is no Spectre in 5.1, and Write-Host -ForegroundColor goes through the
    console API, not through ANSI sequences. The P/Invoke is therefore not ported.
#>

# Usable console width, with a fallback when there is no real host (redirected
# output, scheduled task): RawUI.WindowSize throws or returns 0 there.
function Get-ConsoleWidthPS5 {
    try {
        $width = $Host.UI.RawUI.WindowSize.Width
        if ($width -gt 20) {
            $usable = $width - 1
            if ($usable -gt 120) { return 120 }
            return $usable
        }
    }
    catch {
        Write-Verbose "Console width unavailable, using default: $_"
    }
    return 78
}

# Clamps a percentage without [Math]::Min / [Math]::Max, blocked in Constrained
# Language Mode.
function Get-ClampedPercentPS5 {
    param(
        [int]$Current,
        [int]$Total
    )

    if ($Total -le 0) { return 0 }

    $percent = [int](($Current / $Total) * 100)
    if ($percent -lt 0) { return 0 }
    if ($percent -gt 100) { return 100 }
    return $percent
}

function Write-StatusMessagePS5 {
    param(
        [string]$Message,
        [string]$Type
    )

    # Same prefixes and same colors as PS7-Core, so that a script produces
    # recognizable output whichever library carries it.
    switch ($Type) {
        'Info' { Write-Host $Message -ForegroundColor Cyan }
        'Success' { Write-Host "OK: " -ForegroundColor Green -NoNewline; Write-Host $Message }
        'Warning' { Write-Host "WARN: " -ForegroundColor Yellow -NoNewline; Write-Host $Message }
        'Error' { Write-Host "ERROR: " -ForegroundColor Red -NoNewline; Write-Host $Message }
        'Skipped' { Write-Host "SKIP: " -ForegroundColor DarkGray -NoNewline; Write-Host $Message }
        'Debug' { Write-Host "DEBUG: " -ForegroundColor DarkGray -NoNewline; Write-Host $Message }
        default { Write-Host $Message }
    }
}

# Rule character. U+2500 is only readable if the output really is UTF-8. In 5.1
# the default code page of a Windows console is often 850 or 437, where the thin
# line comes out as mojibake - the ASCII fallback is therefore the NORMAL case
# here, not the exception it is in PS7.
#
# PS5-Core never forces [Console]::OutputEncoding: writing that property is
# refused in Constrained Language Mode, and changing the output encoding of a 5.1
# host has side effects on everything that writes after us. The encoding is
# observed, not changed.
function Get-RuleCharPS5 {
    try {
        # Redirected output: [Console]::OutputEncoding says nothing about the
        # downstream decoder (file, pipe, CI capture). ASCII keeps logs readable.
        if ([Console]::IsOutputRedirected) { return '-' }

        if ([Console]::OutputEncoding.CodePage -eq 65001) { return [string][char]0x2500 }
    }
    catch {
        Write-Verbose "Output encoding unavailable: $_"
    }
    return '-'
}

function Write-HeaderPS5 {
    param(
        [string]$Title,
        [string]$Color = 'Cyan'
    )

    $consoleColor = try { [System.ConsoleColor]$Color } catch { [System.ConsoleColor]::Cyan }

    $width = Get-ConsoleWidthPS5
    $label = " $Title "
    $lead = 2
    $trail = $width - $lead - $label.Length
    if ($trail -lt 0) { $trail = 0 }
    $rule = Get-RuleCharPS5

    Write-Host ($rule * $lead) -ForegroundColor DarkGray -NoNewline
    Write-Host $label -ForegroundColor $consoleColor -NoNewline
    Write-Host ($rule * $trail) -ForegroundColor DarkGray
}

function Read-SelectionPS5 {
    param(
        [object[]]$Items,
        [PSCustomObject[]]$Choices,
        [string]$Message
    )

    # Numbered text prompt. There is no 5.1 equivalent to the Spectre checkbox
    # prompt: Read-Host is the only mechanism available without a dependency, and
    # it has the advantage of working on any host.
    Write-Host ""
    Write-StatusMessagePS5 -Message $Message -Type Info

    for ($i = 0; $i -lt $Choices.Count; $i++) {
        Write-Host ("  [{0}] {1}" -f ($i + 1), $Choices[$i].Label)
    }

    Write-Host ""
    $answer = Read-Host "Entries to keep (e.g. 1,3,5 - '*' for all - empty for none)"
    $answer = $answer.Trim()

    if ([string]::IsNullOrEmpty($answer)) {
        return @()
    }

    if ($answer -eq '*') {
        return $Items
    }

    $picked = @()

    foreach ($token in $answer.Split(',')) {
        $token = $token.Trim()
        $index = 0

        if ([int]::TryParse($token, [ref]$index) -and $index -ge 1 -and $index -le $Choices.Count) {
            $picked += $Choices[$index - 1].Value
        }
        else {
            Write-StatusMessagePS5 -Message "Ignored invalid entry: $token" -Type Warning
        }
    }

    return $picked
}


function Read-ConfirmationPS5 {
    param(
        [string]$Message,
        [bool]$DefaultValue
    )

    # The label shows the default in uppercase: it is the only indication the user
    # gets when submitting an empty line.
    $hint = if ($DefaultValue) { '[Y/n]' } else { '[y/N]' }

    while ($true) {
        Write-Host ''
        $answer = (Read-Host "$Message $hint").Trim()

        if ([string]::IsNullOrEmpty($answer)) {
            return $DefaultValue
        }

        # The French answers stay accepted: they were the documented ones up to 1.2.1.
        switch -Regex ($answer) {
            '^(o|oui|y|yes)$' { return $true }
            '^(n|non|no)$' { return $false }
            default {
                Write-StatusMessagePS5 -Message "Answer 'y' or 'n'." -Type Warning
            }
        }
    }
}

function Get-TextInputRejectionPS5 {
    <#
        Returns $null when the value is acceptable, otherwise the reason for the
        refusal. Shared by the prompt AND by the non-interactive guard: this is the
        only place that decides what a valid input is, so that a value refused at
        the prompt cannot be accepted as a default.
    #>
    param(
        [string]$Value,
        [bool]$AllowEmpty,
        [scriptblock]$Validate
    )

    if ([string]::IsNullOrEmpty($Value) -and -not $AllowEmpty) {
        return 'A value is required.'
    }

    if ($null -eq $Validate) {
        return $null
    }

    # $_ in the validation scriptblock: that is the PowerShell convention
    # (ValidateScript), and the caller expects it rather than a named parameter.
    $accepted = ForEach-Object -InputObject $Value -Process $Validate

    if ($accepted) {
        return $null
    }

    return "The value '$Value' is not valid."
}

function Read-TextInputPS5 {
    param(
        [string]$Message,
        [string]$Default,
        [bool]$HasDefault,
        [bool]$AllowEmpty,
        [scriptblock]$Validate
    )

    $hint = if ($HasDefault -and -not [string]::IsNullOrEmpty($Default)) { " [$Default]" } else { '' }

    while ($true) {
        Write-Host ''
        $answer = (Read-Host "$Message$hint").Trim()

        if ([string]::IsNullOrEmpty($answer) -and $HasDefault) {
            $answer = $Default
        }

        $rejection = Get-TextInputRejectionPS5 -Value $answer -AllowEmpty $AllowEmpty -Validate $Validate

        if ($null -eq $rejection) {
            return $answer
        }

        Write-StatusMessagePS5 -Message $rejection -Type Warning
    }
}

function Start-SpinnerPS5 {
    param(
        [string]$Message,
        [scriptblock]$ScriptBlock
    )

    # No animation: running one would need a concurrent runspace for a purely
    # cosmetic gain. Announce, then run - exactly what the Text strategy does for
    # progress.
    Write-StatusMessagePS5 -Message "$Message..." -Type Info
    return & $ScriptBlock
}
