<#
.SYNOPSIS
    Console UI module for Windows PowerShell 5.1.

.DESCRIPTION
    Console output with no external dependency, with two interchangeable
    progress strategies:

      Bar   Write-Progress, classic 5.1 view (banner at the top of the console).
      Text  periodic status lines in the stream, no redrawn region.

    What PS5-Core does NOT port from PS7-Core, and why:

      - the Spectre backend. PwshSpectreConsole is PS7-only and has no 5.1
        equivalent, so there is nothing to choose on that side.
      - the 'Minimal' view of Write-Progress. It arrived with $PSStyle in
        PowerShell 7.2, and the native PS7-Core backend assumes it.
        $PSStyle does not exist in 5.1: only the classic view is available.

    That second point is what justifies the two strategies. The axis of
    variation in PS7-Core was the backend, because two complete rendering
    engines competed there. Here messages, header and selection are identical
    from one strategy to the other: the only point of variation is progress,
    and the axis says so.

    The PRINCIPLES of PS7-Core are kept as they are:
      - the strategy is resolved ONCE by Initialize-EnhancedUI, never per call:
        the choice depends on the environment, not on the call site;
      - no public function exposes a strategy parameter, and the calling code
        is identical in both modes;
      - both implementations are ALWAYS dot-sourced, which makes it possible to
        force either one from any machine and to test both without a dedicated
        machine;
      - 'Auto' announces its switch with one line, only once: never a silent
        degradation.

.NOTES
    Author:  Neuraaak
    License: MIT
#>

#region Module Variables

# UI context: which progress strategy is active, and whether we are initialized.
$script:UIContext = @{
    ProgressStyle = 'None'
    Initialized   = $false
}

# Activity name -> last 10% step already printed, for the Text strategy.
$script:ProgressTextState = @{}

# Nesting sentinel. Neither strategy opens a live region, so nothing else can
# detect nesting.
$script:InProgressScope = $false

# Nesting sentinel for Start-Spinner, for the same reason as the one above: the
# state cannot be deduced from any live region, it has to be carried.
$script:InSpinner = $false

# The Auto switch notice is issued once per session, not per call.
$script:AutoNoticeShown = $false

# Resolution of the PS5-Core.Runtime logger, done ONLY ONCE. The call crosses
# the nested-submodule boundary: the project did not use that path before
# logging, and a test probe covers it.
# The separate flag avoids probing again on every call when the function is
# missing (direct import of PS5-Core.UI, outside the meta-module).
$script:LogWriterProbed = $false
$script:LogWriter = $null

# Display Type -> log level mapping. Success and Skipped are information: they
# do not deserve a level of their own.
$script:LogLevelForType = @{
    Info    = 'Info'
    Success = 'Info'
    Skipped = 'Info'
    Debug   = 'Debug'
    Warning = 'Warning'
    Error   = 'Error'
}

function Write-TeeLog {
    param(
        [AllowNull()][AllowEmptyString()][string]$Message,
        [string]$Level = 'Info'
    )

    if (-not $script:LogWriterProbed) {
        $script:LogWriter = Get-Command Write-Log -ErrorAction SilentlyContinue
        $script:LogWriterProbed = $true
    }
    if ($null -eq $script:LogWriter) { return }

    # Write-Log never throws, but display comes before the trace: should that
    # guarantee ever change, the tee must still break nothing.
    try { & $script:LogWriter -Message $Message -Level $Level } catch { }
}

#endregion


#region Strategy Loading

. (Join-Path $PSScriptRoot 'Private\Console.ps1')
. (Join-Path $PSScriptRoot 'Progress\Bar.ps1')
. (Join-Path $PSScriptRoot 'Progress\Text.ps1')

#endregion


#region Public Functions

<#
.SYNOPSIS
    Initializes the UI system and resolves the progress strategy.

.DESCRIPTION
    'Auto' picks Text when the output is redirected - there is then no console
    region to draw a banner in, and Write-Progress would render nothing at all -
    and Bar otherwise. The switch is announced once.

    'Bar' and 'Text' force the strategy, including where Auto would have picked
    the other one. That is how the two are compared side by side on a single
    machine, which is the only way to settle the rendering question.

    Unlike PS7-Core, this function touches NEITHER the output encoding NOR the
    VT100 mode of the console. VT100 only served the Spectre prompts there, which
    are absent here; and forcing [Console]::OutputEncoding on a 5.1 host has side
    effects on everything that writes afterwards. The encoding is observed (see
    Get-RuleCharPS5), not changed.

.PARAMETER ProgressStyle
    Auto (default), Bar, or Text. Passing this parameter resolves the strategy
    again even if the UI is already initialized.

.EXAMPLE
    Initialize-EnhancedUI

.EXAMPLE
    Initialize-EnhancedUI -ProgressStyle Text
    Forces the status lines, even in a real terminal.

.OUTPUTS
    Hashtable containing UI context information.
#>
function Initialize-EnhancedUI {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false)]
        [ValidateSet('Auto', 'Bar', 'Text')]
        [string]$ProgressStyle = 'Auto'
    )

    $styleRequested = $PSBoundParameters.ContainsKey('ProgressStyle')

    if ($script:UIContext.Initialized -and -not $styleRequested) {
        Write-Verbose "UI already initialized (progress style: $($script:UIContext.ProgressStyle))."
        return $script:UIContext
    }

    switch ($ProgressStyle) {
        'Bar' {
            $script:UIContext.ProgressStyle = 'Bar'
        }
        'Text' {
            $script:UIContext.ProgressStyle = 'Text'
        }
        default {
            $redirected = $false
            try { $redirected = [Console]::IsOutputRedirected }
            catch { Write-Verbose "Cannot determine output redirection: $_" }

            if ($redirected) {
                $script:UIContext.ProgressStyle = 'Text'

                # Never degrade silently: say it once, then stay quiet.
                if (-not $script:AutoNoticeShown) {
                    $script:AutoNoticeShown = $true
                    Write-Host "Output is redirected - using textual progress lines." -ForegroundColor DarkGray
                }
            }
            else {
                $script:UIContext.ProgressStyle = 'Bar'
            }
        }
    }

    $script:UIContext.Initialized = $true

    Write-Verbose "UI initialized: progressStyle=$($script:UIContext.ProgressStyle)"

    return $script:UIContext
}


<#
.SYNOPSIS
    Returns the current UI context (progress strategy, initialization state).

.DESCRIPTION
    The only supported way to read the UI context. The module state lives in
    $script:UIContext and is NOT exported: Export-ModuleMember -Variable does
    not cross the nested-module boundary, so when PS5-Core.UI is loaded as a
    nested module of PS5-Core the variable would never reach the caller.

.EXAMPLE
    if ((Get-UIContext).ProgressStyle -eq 'Text') { ... }

.OUTPUTS
    Hashtable. Keys: ProgressStyle, Initialized.
#>
function Get-UIContext {
    [CmdletBinding()]
    param ()

    return $script:UIContext
}


<#
.SYNOPSIS
    Runs a scriptblock inside a progress scope.

.DESCRIPTION
    Neither strategy opens a live region: there is nothing to set up or tear
    down, and Write-ProgressBar works just as well outside any scope. The
    function is kept nonetheless, and remains a REAL scope invoked with '&', for
    two reasons.

    First, API parity: a script written for PS7-Core runs here unchanged. Then,
    and above all, TRAP parity - the child-scope trap below behaves identically
    in both libraries. A pass-through that opened no scope would make code
    "work" that would break once ported to PS7-Core, which is far worse than a
    useless scope.

    Does not support nesting, in either strategy.

    IMPORTANT (child scope): the scriptblock runs in a child scope. Any variable
    reassigned inside it (=, +=, ++) creates a local copy lost on exit. Mutating
    an object member ($table[$k] = $v, $list.Add(...)) works. To accumulate, use
    [System.Collections.Generic.List[object]] and .Add() rather than += on an
    array.

.PARAMETER ScriptBlock
    The work to run. Receives one positional argument, always $null: there is no
    progress context in 5.1. The argument exists so that the signature stays the
    PS7-Core one.

.EXAMPLE
    Start-ProgressScope -ScriptBlock {
        for ($i = 1; $i -le $total; $i++) {
            Write-ProgressBar -Activity "Scanning" -Current $i -Total $total
        }
        Write-ProgressBar -Activity "Scanning" -Completed
    }
#>
function Start-ProgressScope {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    if ($script:InProgressScope) {
        throw "Start-ProgressScope does not support nesting."
    }

    # Mirror of the refusal made by Start-Spinner. Contract taken from PS7-Core,
    # where it comes from a Spectre limitation: the two libraries share their
    # public surface, a script valid on one must not break on the other.
    if ($script:InSpinner) {
        throw "Start-ProgressScope cannot run inside Start-Spinner."
    }

    $script:InProgressScope = $true
    try {
        return & $ScriptBlock $null
    }
    finally {
        $script:InProgressScope = $false
        $script:ProgressTextState = @{}
    }
}


<#
.SYNOPSIS
    Writes colored status messages.

.PARAMETER Message
    The message to display.

.PARAMETER Type
    Info, Success, Warning, Error, Skipped or Debug.

.EXAMPLE
    Write-StatusMessage "Operation completed" -Type Success
#>
function Write-StatusMessage {
    [CmdletBinding()]
    param (
        # AllowNull + AllowEmptyString: without them, passing $null to a Mandatory
        # parameter does NOT throw, PowerShell opens an interactive prompt and the
        # script hangs forever. For a display function, blocking is the worst
        # possible outcome: accept it, and print an empty line. A trap inherited
        # from PS7-Core, paid for once, not twice.
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Message,

        [Parameter(Mandatory = $false)]
        [ValidateSet('Info', 'Success', 'Warning', 'Error', 'Skipped', 'Debug')]
        [string]$Type = 'Info'
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    Write-TeeLog -Message $Message -Level $script:LogLevelForType[$Type]

    Write-StatusMessagePS5 -Message $Message -Type $Type
}


<#
.SYNOPSIS
    Displays a progress indicator for operations.

.DESCRIPTION
    Routes to the strategy resolved at initialization. The call is identical in
    both cases; only the rendering differs.

.PARAMETER Activity
    The activity description.

.PARAMETER Current
    The current item number being processed.

.PARAMETER Total
    The total number of items to process.

.PARAMETER Status
    Additional status information to display.

.PARAMETER Id
    Progress bar ID for nested bars. Bar strategy only: the Text strategy has no
    region, so there is nothing to nest.

.PARAMETER ParentId
    Parent progress bar ID. Bar strategy only.

.PARAMETER Completed
    Marks the activity as completed. In Bar the region is cleared; in Text a last
    line is written and stays in the stream.

.EXAMPLE
    Write-ProgressBar -Activity "Processing files" -Current 50 -Total 100
#>
function Write-ProgressBar {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Activity,

        [Parameter(Mandatory = $false)]
        [int]$Current = 0,

        [Parameter(Mandatory = $false)]
        [int]$Total = 100,

        [Parameter(Mandatory = $false)]
        [string]$Status,

        [Parameter(Mandatory = $false)]
        [int]$Id = 0,

        [Parameter(Mandatory = $false)]
        [int]$ParentId = -1,

        [Parameter(Mandatory = $false)]
        [switch]$Completed
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    if ($script:UIContext.ProgressStyle -eq 'Text') {
        Write-ProgressBarAsText -Activity $Activity -Current $Current -Total $Total -Status $Status -Id $Id -ParentId $ParentId -Completed:$Completed
        return
    }

    Write-ProgressBarAsBar -Activity $Activity -Current $Current -Total $Total -Status $Status -Id $Id -ParentId $ParentId -Completed:$Completed
}


<#
.SYNOPSIS
    Displays a formatted header.

.DESCRIPTION
    A title framed by horizontal rules. The rule falls back to '-' as soon as the
    output is redirected or the code page is not UTF-8 - which, on a 5.1 console,
    is the common case.

.PARAMETER Title
    The header title.

.PARAMETER Color
    The header color.

.EXAMPLE
    Write-Header "My Application"
#>
function Write-Header {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Title,

        [Parameter(Mandatory = $false)]
        [string]$Color = 'Cyan'
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    Write-TeeLog -Message $Title -Level 'Info'

    Write-HeaderPS5 -Title $Title -Color $Color

    Write-Host ""
}


<#
.SYNOPSIS
    Displays a formatted summary section.

.PARAMETER Title
    The summary title (default: "Summary").

.EXAMPLE
    Write-Summary
    Write-StatusMessage "Total: 100" -Type Info
#>
function Write-Summary {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false)]
        [string]$Title = 'Summary'
    )

    Write-Host ""
    Write-Header $Title -Color Green
}


<#
.SYNOPSIS
    Prompts the user to pick a subset of items.

.DESCRIPTION
    Numbered text prompt: "1,3,5", "*" for all, empty for none. Items are
    returned as they are, original type preserved.

    There is no checkbox prompt in 5.1 - that is what Spectre brought to
    PS7-Core, and it has no dependency-free equivalent.

    The prompt requires a real console. When the input is redirected (scheduled
    task, piped call), no prompt is possible: the function warns and returns all
    items unchanged, so the caller behaves as if no filtering had been requested.

.PARAMETER Items
    The items to choose from. Returned as-is, so any type is preserved.

.PARAMETER Message
    The prompt title.

.PARAMETER LabelProperty
    Name of the property used to label each item. Defaults to its string form.

.EXAMPLE
    $keep = Read-Selection -Items $folders -Message "Folders to process"
#>
function Read-Selection {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowEmptyCollection()]
        [object[]]$Items,

        [Parameter(Mandatory = $false)]
        [string]$Message = 'Select the entries to keep',

        [Parameter(Mandatory = $false)]
        [string]$LabelProperty
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    if ($Items.Count -eq 0) {
        return @()
    }

    # No console to prompt on: keep everything rather than silently dropping items
    if ([Console]::IsInputRedirected) {
        Write-StatusMessage "Input is redirected, interactive selection skipped: all $($Items.Count) entrie(s) kept." -Type Warning
        return $Items
    }

    # Wrap each item so the prompt shows a label while we return the original object
    $choices = @(
        foreach ($item in $Items) {
            $label = if ($LabelProperty) { [string]$item.$LabelProperty } else { [string]$item }

            [PSCustomObject]@{
                Label = $label
                Value = $item
            }
        }
    )

    return Read-SelectionPS5 -Items $Items -Choices $choices -Message $Message
}


<#
.SYNOPSIS
    Scans a root folder's direct subfolders, then prompts the user to pick which to keep.

.DESCRIPTION
    Candidates are the DIRECT subfolders of the root folder, never the root
    itself nor a deeper descendant. Any candidate whose name matches -ExcludeName
    (case-insensitive) is left out.

    Without -Interactive, all candidates are returned as they are. With it,
    Read-Selection shows the prompt and only the selected folders are returned.

.PARAMETER Path
    The root folder to scan. Must exist.

.PARAMETER ExcludeName
    Direct-subfolder names to exclude from the candidates, case-insensitive.

.PARAMETER Interactive
    Show the prompt. Without it, all candidates are returned as-is.

.PARAMETER Message
    The prompt title, used only when -Interactive is set.

.OUTPUTS
    String[]. Full paths of the selected direct subfolders.

.EXAMPLE
    $folders = Read-FolderSelection -Path 'C:\Projects' -ExcludeName '.git' -Interactive
#>
function Read-FolderSelection {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Path,

        [Parameter(Mandatory = $false)]
        [string[]]$ExcludeName = @(),

        [Parameter(Mandatory = $false)]
        [switch]$Interactive,

        [Parameter(Mandatory = $false)]
        [string]$Message = 'Folders to process'
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "Path not found or not a directory: $Path"
    }

    $rootFolder = Get-Item -LiteralPath $Path -Force
    $excludeSet = @($ExcludeName | ForEach-Object { $_.ToLower() })

    $candidates = @()

    foreach ($sub in @(Get-ChildItem -LiteralPath $rootFolder.FullName -Directory -ErrorAction SilentlyContinue)) {
        if ($excludeSet -contains $sub.Name.ToLower()) {
            continue
        }

        $candidates += [PSCustomObject]@{
            Path  = $sub.FullName
            Label = $sub.Name
        }
    }

    if (-not $Interactive) {
        return @($candidates | ForEach-Object { $_.Path })
    }

    $selected = @(Read-Selection -Items $candidates -Message $Message -LabelProperty 'Label')
    return @($selected | ForEach-Object { $_.Path })
}

#endregion


<#
.SYNOPSIS
    Asks a yes/no question.

.DESCRIPTION
    When the input is redirected (CI, a pipe, a test host) there is no console
    to prompt on: the function warns and returns -DefaultValue instead of
    blocking. The default is $false, so an unattended run never confirms an
    action nobody approved.

.PARAMETER Message
    The question to display.

.PARAMETER DefaultValue
    The answer returned on an empty reply, and when the input is redirected.

.OUTPUTS
    Boolean.

.EXAMPLE
    if (Read-Confirmation -Message 'Delete the folder?') { Remove-Item $path }
#>
function Read-Confirmation {
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowNull()][AllowEmptyString()]
        [string]$Message,

        [Parameter(Mandatory = $false)]
        [bool]$DefaultValue = $false
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    if ([Console]::IsInputRedirected) {
        $answer = if ($DefaultValue) { 'yes' } else { 'no' }
        Write-StatusMessage "Input is redirected, confirmation skipped: answering '$answer'." -Type Warning
        return $DefaultValue
    }

    return Read-ConfirmationPS5 -Message $Message -DefaultValue $DefaultValue
}


<#
.SYNOPSIS
    Reads a line of text.

.DESCRIPTION
    Interactively, the prompt repeats until the answer satisfies -AllowEmpty and
    -Validate. When the input is redirected there is nothing to repeat, so the
    contract is: return -Default if the caller supplied one, otherwise throw.
    Returning an empty string instead would let a script carry on with a value
    nobody chose.

    -Default is held to the same rules as a typed answer: a default that
    -Validate rejects, or an empty one without -AllowEmpty, throws rather than
    passing through unchecked.

.PARAMETER Message
    The prompt to display.

.PARAMETER Default
    Value used on an empty reply, and returned when the input is redirected.

.PARAMETER AllowEmpty
    Accept an empty answer. Without it, an empty answer is refused.

.PARAMETER Validate
    Scriptblock receiving the answer as $_ and returning $true to accept it.

.OUTPUTS
    String.

.EXAMPLE
    $port = Read-TextInput -Message 'Port' -Default '8080' -Validate { $_ -match '^\d+$' }
#>
function Read-TextInput {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowNull()][AllowEmptyString()]
        [string]$Message,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$Default,

        [Parameter(Mandatory = $false)]
        [switch]$AllowEmpty,

        [Parameter(Mandatory = $false)]
        [scriptblock]$Validate
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    $hasDefault = $PSBoundParameters.ContainsKey('Default')

    if ([Console]::IsInputRedirected) {
        if (-not $hasDefault) {
            throw "Input is redirected and no -Default was supplied: Read-TextInput has no value to return for '$Message'."
        }

        $rejection = Get-TextInputRejectionPS5 -Value $Default -AllowEmpty $AllowEmpty.IsPresent -Validate $Validate

        if ($null -ne $rejection) {
            throw "Input is redirected and the supplied -Default is not usable: $rejection"
        }

        Write-StatusMessage 'Input is redirected, prompt skipped: using the supplied default.' -Type Warning
        return $Default
    }

    return Read-TextInputPS5 -Message $Message -Default $Default -HasDefault $hasDefault -AllowEmpty $AllowEmpty.IsPresent -Validate $Validate
}


<#
.SYNOPSIS
    Runs a scriptblock behind a spinner, for work of unknown duration.

.DESCRIPTION
    Use it where Write-ProgressBar does not apply: no countable steps, so no
    percentage to show. The spinner lives exactly as long as the scriptblock and
    is torn down even when the block throws.

    Windows PowerShell 5.1 has no live renderer here: the message is announced,
    then the work runs. Animating it would need a concurrent runspace for a
    purely cosmetic gain.

    Start-Spinner and Start-ProgressScope refuse each other, in both directions.
    The rule comes from PS7-Core, where Spectre cannot nest a Status inside a
    Progress; it is kept here so the two libraries expose the same contract.

.PARAMETER Message
    The label shown while the work runs.

.PARAMETER ScriptBlock
    The work to run. Its value is returned to the caller.

.PARAMETER Spinner
    Accepted for signature parity with PS7-Core, where it selects the Spectre
    spinner style. Unused here: this backend does not animate.

.OUTPUTS
    Whatever the scriptblock returns.

.EXAMPLE
    $releases = Start-Spinner -Message 'Calling the API' -ScriptBlock {
        Invoke-RestMethod https://example.invalid/releases
    }
#>
function Start-Spinner {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowNull()][AllowEmptyString()]
        [string]$Message,

        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [Parameter(Mandatory = $false)]
        [string]$Spinner = 'Dots'
    )

    if (-not $script:UIContext.Initialized) {
        $null = Initialize-EnhancedUI
    }

    if ($script:InSpinner) {
        throw "Start-Spinner does not support nesting."
    }

    if ($script:InProgressScope) {
        throw "Start-Spinner cannot run inside Start-ProgressScope."
    }

    $script:InSpinner = $true
    try {
        return Start-SpinnerPS5 -Message $Message -ScriptBlock $ScriptBlock
    }
    finally {
        $script:InSpinner = $false
    }
}


#region Module Initialization

Export-ModuleMember -Function @(
    'Initialize-EnhancedUI',
    'Get-UIContext',
    'Write-StatusMessage',
    'Write-ProgressBar',
    'Start-ProgressScope',
    'Write-Header',
    'Write-Summary',
    'Read-Selection',
    'Read-FolderSelection',
    'Read-Confirmation',
    'Read-TextInput',
    'Start-Spinner'
)

#endregion
