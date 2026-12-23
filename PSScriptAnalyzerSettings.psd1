<#
    PSScriptAnalyzer configuration for PS5-Core.

    Detected automatically by the VS Code PowerShell extension: it is the default
    value of `powershell.scriptAnalysis.settingsPath`, provided THIS folder is
    opened as the workspace root. If the open workspace is E:\dev\powershell
    (both repositories at once), point to it explicitly:

        "powershell.scriptAnalysis.settingsPath": "PS5-Core/PSScriptAnalyzerSettings.psd1"

    The same file is used for formatting: PSPlaceOpenBrace and its siblings are
    the rules applied by `Invoke-Formatter` AND by the extension's formatter,
    which keeps manual formatting from diverging from what the lint checks.

    Chosen style: Stroustrup (opening brace at the end of the line, `else` and
    `catch` on their own line), 4 spaces. This is not a matter of taste: it is
    what all the code in this repository already does.

    Twin: PS7-Core/PSScriptAnalyzerSettings.psd1. Both repositories apply the same
    rules, including PSUseBOMForUnicodeEncodedFile.
#>

@{
    # The default rules, minus the exclusions below.
    IncludeDefaultRules = $true

    ExcludeRules        = @(
        # This library IS a console display layer: Write-Host is the tool here, not
        # a flaw. 89 occurrences, all deliberate.
        'PSAvoidUsingWriteHost',

        # `Start-ProgressScope` opens a display region and alters no system state:
        # -WhatIf would have nothing to announce.
        # It is the verb that triggers the rule, not the behaviour.
        'PSUseShouldProcessForStateChangingFunctions',

        # Severity Information, and triggers on functions whose return type is
        # already documented in the help.
        'PSUseOutputTypeCorrectly',

        # Only reported on internal helpers of the test harnesses (Test-Throws,
        # Test-Rejects, Invoke-RobustnessChecks): renaming them would hurt test
        # readability without bringing anything to the public surface, which is the
        # only one this rule usefully protects.
        'PSUseSingularNouns',

        # Verified false positive: `Get-Command Write-Log` returns NOTHING in a
        # clean `pwsh -NoProfile`. The rule's database references a cmdlet from a
        # Windows module absent here.
        'PSAvoidOverwritingBuiltInCmdlets'
    )

    # Deliberately LEFT ENABLED, although they are reported today:
    #   PSAvoidUsingEmptyCatchBlock       the empty catch blocks here are deliberate,
    #                                     but the rule also catches real oversights -
    #                                     the noise is the price of the safety net.
    #   PSAvoidUsingBrokenHashAlgorithms  MD5 is supported on purpose by the hashing
    #                                     library; the security signal stays useful.
    #   PSReviewUnusedParameter           reports a dead parameter.
    #   PSUseDeclaredVarsMoreThanAssignments  variable assigned but never read.

    # PSUseBOMForUnicodeEncodedFile is ENABLED here, as in PS7-Core: without a BOM,
    # Windows PowerShell 5.1 reads .ps1 files as ANSI and corrupts non-ASCII
    # characters. The repository already has 0 reports on this rule - it serves as
    # a guard rail, not as debt.

    Rules               = @{

        # --- Formatting: braces ----------------------------------------
        # OnSameLine + NewLineAfter on the closing brace = Stroustrup. In OTBS, the
        # `else` would move up next to the closing brace, which this repository
        # does not do.
        PSPlaceOpenBrace           = @{
            Enable             = $true
            OnSameLine         = $true
            NewLineAfter       = $true
            IgnoreOneLineBlock = $true
        }

        PSPlaceCloseBrace          = @{
            Enable             = $true
            NewLineAfter       = $true
            IgnoreOneLineBlock = $true
            NoEmptyLineBefore  = $false
        }

        # --- Formatting: indentation and whitespace --------------------
        PSUseConsistentIndentation = @{
            Enable              = $true
            Kind                = 'space'
            IndentationSize     = 4
            PipelineIndentation = 'IncreaseIndentationForFirstPipeline'
        }

        PSUseConsistentWhitespace  = @{
            Enable          = $true
            CheckInnerBrace = $true
            CheckOpenBrace  = $true
            CheckOpenParen  = $true
            CheckPipe       = $true
            CheckSeparator  = $true

            # $false, and this is NOT an oversight: CheckOperator requires a single
            # space around `=`, which undoes the alignment that
            # PSAlignAssignmentStatement sets just below. The two rules contradict
            # each other; this repository aligns, so this one yields.
            CheckOperator   = $false
        }

        # The hashtables in this repository are aligned on the `=` (see
        # $script:UIContext): the rule maintains that alignment instead of undoing
        # it on every format.
        PSAlignAssignmentStatement = @{
            Enable         = $true
            CheckHashtable = $true
        }

        # Disabled: the rule asks to rewrite the `-eq` operator as `EQ`, which is not
        # a casing fix but a known defect of its implementation.
        PSUseCorrectCasing         = @{
            Enable = $false
        }
    }
}
