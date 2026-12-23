<#
    "Bar" progress strategy - Write-Progress, classic 5.1 view.

    This is the direct port of the native PS7-Core backend, and it is precisely
    where it does NOT carry over as is. PS7-Core relies on the 'Minimal' view of
    Write-Progress, introduced with $PSStyle in PowerShell 7.2 and now the
    default: a discreet line at the bottom of the region, validated in a real
    terminal under heavy printing load.

    $PSStyle does not exist before 7.2 - verified: absent in 5.1.26100. Windows
    PowerShell therefore only has the CLASSIC view, the full-width banner anchored
    at the top of the console. The PARAMETERS of Write-Progress are identical
    (Id, ParentId, SecondsRemaining...), so this code runs without the slightest
    error in 5.1: what differs is the rendering, not the call contract. A test
    that merely checks for the absence of an exception will see nothing.

    This banner was SUSPECTED of producing shifts with interleaved Write-Host
    calls. The suspicion was tested and RULED OUT: verified on 2026-09-08 in a
    real terminal (Windows Terminal, 5.1.26100), progress with interleaved
    messages, a partial line followed by progress, then 400 items with one message
    per item - no lost line, no overwritten text, no banner residue after
    completion.

    That is why Bar is the Auto default in a console: by measurement, not for lack
    of an alternative. Do not reopen this case without new evidence.
    Not covered: the legacy conhost, where the rendering may differ.
#>

function Write-ProgressBarAsBar {
    param(
        [string]$Activity,
        [int]$Current,
        [int]$Total,
        [string]$Status,
        [int]$Id,
        [int]$ParentId,
        [switch]$Completed
    )

    if ($Completed) {
        # Write-Progress CLEARS its region: after a -Completed no trace is left in
        # output read back later. This is an observable difference from the Text
        # strategy, which leaves its last line.
        Write-Progress -Activity $Activity -Id $Id -Completed
        return
    }

    $percent = Get-ClampedPercentPS5 -Current $Current -Total $Total

    $progressParams = @{
        Activity        = $Activity
        Status          = if ($Status) { $Status } else { "$Current of $Total" }
        PercentComplete = $percent
        Id              = $Id
    }

    if ($ParentId -ge 0) {
        $progressParams['ParentId'] = $ParentId
    }

    Write-Progress @progressParams
}
