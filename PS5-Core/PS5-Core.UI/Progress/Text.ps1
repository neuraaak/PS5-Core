<#
    "Text" progress strategy - no console region, only periodic status lines in
    the text stream.

    Originally written to remove a class of bug: display shifts come from a
    redrawn REGION coexisting with a moving text stream, and no region means
    nothing to corrupt.

    That justification has FALLEN: the visual test of 2026-09-08 did not reproduce
    any corruption with Bar, even under printing load. Bar is therefore the
    console default (see Bar.ps1).

    What justifies keeping Text, and it is not nothing:
      - it leaves a TRACE in output read back later, where Write-Progress clears
        its region and leaves nothing;
      - it renders identically in a console, in a file and in a scheduled task,
        whereas Write-Progress draws nothing at all when the output is
        redirected. That is what makes it the Auto choice in that case.

    What is lost: the animation, and the continuous percentage.

    The public API does not change one bit: Write-ProgressBar is called in exactly
    the same way in both strategies, only the rendering differs.
#>

# One line every 10%: enough to see that it moves, rare enough not to drown the
# status messages the script writes in between.
$script:ProgressTextStepPercent = 10

function Write-ProgressBarAsText {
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
        # The final line stays in the stream: it is the trace that the classic
        # Write-Progress view does not leave.
        if ($script:ProgressTextState.ContainsKey($Activity)) {
            $script:ProgressTextState.Remove($Activity)
            Write-Host "  $Activity : 100% - done" -ForegroundColor DarkGray
        }
        return
    }

    $percent = Get-ClampedPercentPS5 -Current $Current -Total $Total

    # One step crossed = one line. Without this guard, a loop of 5000 items would
    # write 5000 lines and progress would drown the useful output.
    $bucket = [int]($percent / $script:ProgressTextStepPercent)

    if (-not $script:ProgressTextState.ContainsKey($Activity)) {
        $script:ProgressTextState[$Activity] = -1
    }

    if ($bucket -le $script:ProgressTextState[$Activity]) {
        return
    }

    $script:ProgressTextState[$Activity] = $bucket

    $detail = if ($Status) { $Status } else { "$Current of $Total" }
    Write-Host ("  {0} : {1,3}% - {2}" -f $Activity, $percent, $detail) -ForegroundColor DarkGray
}
