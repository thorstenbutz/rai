# CodeQuality.psm1 - Multi-dimensional PowerShell code-quality assessment.
# Companion to Ghcp.psm1: score AI-generated scripts on a weighted rubric so
# different Models can be compared on the same yardstick.
# Public:   Invoke-CodeQuality, Invoke-BatchCodeQuality
# Private:  Get-CqScriptAst, Get-CqCyclomaticComplexity, Get-CqRuleSetting,
#           Get-CqDefaultConfig, Measure-CqCategory

#region Module-scoped defaults

# Default category weights (total 100). Mirrors the rubric: Correctness and the
# security/robustness axes dominate; performance and testability are tie-breakers.
$script:DefaultWeights = [ordered]@{
    Correctness   = 20
    Metrics       = 10
    Robustness    = 15
    Security      = 15
    Craftsmanship = 10
    Readability   = 10
    Performance   = 5
    Testability   = 5
    Linting       = 10
}

# Cyclomatic-complexity score bands are applied inline in Invoke-CodeQuality
# (CC <=10 => 100, <=20 => 80, <=50 => 50, else 10). Lower CC is better.

# PSScriptAnalyzer rules treated as security signals.
$script:SecurityRules = @(
    'PSAvoidUsingInvokeExpression'
    'PSAvoidUsingPlainTextForPassword'
    'PSAvoidUsingConvertToSecureStringWithPlainText'
    'PSUsePSCredentialType'
    'PSAvoidUsingComputerNameHardcoded'
)

# Approved PowerShell verbs (from Get-Verb), cached once at import. Used by the
# RequireApprovedVerbs readability check, which encodes Microsoft Required
# Development Guideline RD01 "Use Only Approved Verbs".
$script:ApprovedVerbs = @((Get-Verb).Verb)

#endregion Module-scoped defaults

#region Private helpers

function Get-CqDefaultConfig {
    <#
    .SYNOPSIS
        Returns the built-in default assessment configuration.

    .DESCRIPTION
        Produces a hashtable with Weights, EnabledCategories, and per-category
        Rules toggles. Every individual check defaults to enabled, so an
        assessment run with no -ConfigPath uses the full rubric uniformly.

    .OUTPUTS
        System.Collections.Hashtable
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    @{
        Weights           = @{}
        EnabledCategories = @($script:DefaultWeights.Keys)
        Rules             = @{
            Metrics       = @{ EnableCyclomaticComplexity = $true; EnableFunctionLengthCheck = $true }
            Robustness    = @{ RequireTryCatch = $true; RequireErrorActionStop = $true; RequireShouldProcess = $true; RequireParamValidation = $true }
            Security      = @{ CheckInvokeExpression = $true; CheckPlainTextPassword = $true; CheckSecureStringUsage = $true }
            Craftsmanship = @{ RequireAdvancedFunction = $true; CheckFunctionLengthSRP = $true; CheckParameterCountSRP = $true; CheckGlobalVariables = $true }
            Readability   = @{ PenalizeAliases = $true; RequirePascalCaseFunctions = $true; RequireApprovedVerbs = $true; RequireCommentBasedHelp = $true }
            Performance   = @{ CheckFilterLeft = $true }
            Testability   = @{ CheckParameterizedFunctions = $true }
            Linting       = @{ UsePSScriptAnalyzer = $true; CheckOneLinePipes = $true; CheckNullOnLeft = $true; CheckHardcodedComputerName = $true; CheckEmptyCatchBlocks = $true; CheckGlobalVariables = $true; CheckCredentialType = $true }
        }
    }
}

function Get-CqRuleSetting {
    <#
    .SYNOPSIS
        Resolves a single rule toggle from a loaded configuration object.

    .DESCRIPTION
        Looks up Rules.<Category>.<RuleName> in a configuration that may be a
        hashtable (defaults) or a PSCustomObject (parsed JSON). Returns the
        supplied default when the path is absent.

    .OUTPUTS
        System.Boolean
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        $Config,

        [Parameter(Mandatory)]
        [string]$Category,

        [Parameter(Mandatory)]
        [string]$RuleName,

        [bool]$Default = $true
    )

    $rules = $Config.Rules
    if ($null -eq $rules) { return $Default }

    $categoryRules = if ($rules -is [hashtable]) { $rules[$Category] } else { $rules.$Category }
    if ($null -eq $categoryRules) { return $Default }

    if ($categoryRules -is [hashtable]) {
        if ($categoryRules.ContainsKey($RuleName)) { return [bool]$categoryRules[$RuleName] }
        return $Default
    }

    $names = $categoryRules.PSObject.Properties.Name
    if ($names -contains $RuleName) { return [bool]$categoryRules.$RuleName }
    return $Default
}

function Get-CqScriptAst {
    <#
    .SYNOPSIS
        Parses PowerShell source into an AST, token list, and parse errors.

    .DESCRIPTION
        Wraps [System.Management.Automation.Language.Parser]::ParseInput so the
        caller gets a single object exposing the Ast, Tokens, and Errors. Used
        by every static check in the assessor.

    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Code
    )

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Code, [ref]$tokens, [ref]$errors)

    [pscustomobject]@{
        Ast    = $ast
        Tokens = $tokens
        Errors = $errors
    }
}

function Get-CqCyclomaticComplexity {
    <#
    .SYNOPSIS
        Approximates cyclomatic complexity from an AST.

    .DESCRIPTION
        Counts decision points (if/else, loops, switch, catch, trap, ternary)
        plus one. This is a McCabe-style approximation suitable for comparing
        scripts relative to one another, not a certified metric.

    .OUTPUTS
        System.Int32
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Ast
    )

    $decisionTypes = @(
        [System.Management.Automation.Language.IfStatementAst]
        [System.Management.Automation.Language.LoopStatementAst]
        [System.Management.Automation.Language.SwitchStatementAst]
        [System.Management.Automation.Language.CatchClauseAst]
        [System.Management.Automation.Language.TrapStatementAst]
        [System.Management.Automation.Language.TernaryExpressionAst]
    )

    $count = 1
    foreach ($type in $decisionTypes) {
        $count += @($Ast.FindAll({ param($node) $node -is $type }.GetNewClosure(), $true)).Count
    }
    $count
}

#endregion Private helpers

#region Public functions

function Invoke-CodeQuality {
    <#
    .SYNOPSIS
        Scores a PowerShell script or script block against a weighted quality rubric.

    .DESCRIPTION
        Combines AST inspection, optional PSScriptAnalyzer linting, and optional
        Pester results to score code across nine dimensions: Correctness, Metrics,
        Robustness, Security, Craftsmanship, Readability, Performance, Testability,
        and Linting (DSC Community style checks). Each dimension is scored 0-100,
        multiplied by its weight, and summed into an overall weighted score.

        The assessor degrades gracefully: when PSScriptAnalyzer or Pester are not
        installed, the affected checks are skipped rather than failing the run.
        The Robustness dimension is relevance-aware: error-handling checks apply
        only when the code calls external commands, ShouldProcess applies only to
        state-changing code, and parameter validation is credited for either
        [Validate*] attributes or explicit throw-based guard clauses.

    .PARAMETER Path
        Path to a .ps1 / .psm1 file to assess.

    .PARAMETER ScriptBlock
        A script block to assess instead of a file.

    .PARAMETER TestPath
        Optional path to a Pester test file. When supplied, the Correctness score
        is the test pass rate. When omitted (the common case for comparing
        arbitrary AI-generated scripts), Correctness falls back to a static,
        execution-free heuristic: it starts at 100 and deducts for defects that
        are detectable without running the code (parse errors, PSScriptAnalyzer
        Error/ParseError findings, and unresolved commands). This heuristic is
        deliberately imprecise and is intended for relative model comparison, not
        as proof of correctness.

    .PARAMETER ConfigPath
        Optional path to a JSON configuration file that overrides category weights,
        enables/disables categories, and toggles individual checks. Omit for a
        uniform default assessment.

    .PARAMETER CustomWeights
        Hashtable of weight overrides applied after the config file (highest
        priority), e.g. @{ Security = 25; Performance = 0 }.

    .EXAMPLE
        Invoke-CodeQuality -Path .\ai-output.ps1

        Scores a single file with the default rubric and returns an assessment object.

    .EXAMPLE
        Invoke-CodeQuality -Path .\ai-output.ps1 -TestPath .\ai-output.Tests.ps1 |
            Select-Object -ExpandProperty Categories | Format-Table

        Includes a correctness score from Pester and prints the per-category breakdown.

    .EXAMPLE
        Invoke-CodeQuality -ScriptBlock { Get-ChildItem | Where-Object Name -like '*.log' } -ConfigPath .\strict.json

        Assesses an inline script block using a custom configuration.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

        An assessment object with Source, OverallScore, MaxScore, ParseError, and
        a Categories collection (Category, Score, Weight, Weighted, Measured,
        Notes). A category with Measured = $false (Score is $null) was not
        measured or is not applicable and does not contribute to OverallScore.

    .LINK
        Invoke-BatchCodeQuality
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path', Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory, ParameterSetName = 'ScriptBlock')]
        [ValidateNotNull()]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$TestPath,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath,

        [Parameter()]
        [hashtable]$CustomWeights = @{}
    )

    # --- Load source ---
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        if (-not (Test-Path -LiteralPath $Path)) {
            throw "File not found: $Path"
        }
        $code = Get-Content -LiteralPath $Path -Raw
        $source = (Resolve-Path -LiteralPath $Path).Path
    } else {
        $code = $ScriptBlock.ToString()
        $source = '<scriptblock>'
    }

    $parsed = Get-CqScriptAst -Code $code
    $ast = $parsed.Ast
    $tokens = $parsed.Tokens
    $hasParseError = @($parsed.Errors).Count -gt 0

    # --- Resolve configuration: defaults < config file < CustomWeights ---
    $config = Get-CqDefaultConfig
    $weights = [ordered]@{}
    foreach ($key in $script:DefaultWeights.Keys) { $weights[$key] = $script:DefaultWeights[$key] }

    if ($ConfigPath) {
        if (-not (Test-Path -LiteralPath $ConfigPath)) {
            throw "Config file not found: $ConfigPath"
        }
        try {
            $json = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
            if ($json.PSObject.Properties.Name -contains 'Weights') { $config.Weights = $json.Weights }
            if ($json.PSObject.Properties.Name -contains 'EnabledCategories') { $config.EnabledCategories = @($json.EnabledCategories) }
            if ($json.PSObject.Properties.Name -contains 'Rules') { $config.Rules = $json.Rules }
        } catch {
            # Malformed config must not silently pass as default: surface and stop.
            throw "Invalid config file '$ConfigPath': $($_.Exception.Message)"
        }
    }

    # Apply weight overrides from config (hashtable or PSCustomObject).
    $configWeightNames = if ($config.Weights -is [hashtable]) { $config.Weights.Keys } else { $config.Weights.PSObject.Properties.Name }
    foreach ($category in @($weights.Keys)) {
        if ($configWeightNames -contains $category) {
            $weights[$category] = if ($config.Weights -is [hashtable]) { $config.Weights[$category] } else { $config.Weights.$category }
        }
    }
    # CustomWeights win over everything.
    foreach ($key in $CustomWeights.Keys) {
        if ($weights.Contains($key)) { $weights[$key] = $CustomWeights[$key] }
    }

    $enabled = $config.EnabledCategories
    $functions = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))

    # Cache PSScriptAnalyzer results once; reused by Security and Linting.
    $analyzerAvailable = [bool](Get-Module -ListAvailable -Name PSScriptAnalyzer)
    $analyzerResults = @()
    if ($analyzerAvailable) {
        try {
            Import-Module PSScriptAnalyzer -ErrorAction Stop -WarningAction SilentlyContinue
            $analyzerResults = @(Invoke-ScriptAnalyzer -ScriptDefinition $code -ErrorAction SilentlyContinue)
        } catch {
            # Analyzer present but failed to run; treat as unavailable for this run.
            Write-Verbose "PSScriptAnalyzer run failed: $($_.Exception.Message)"
            $analyzerAvailable = $false
        }
    }

    $scores = @{}
    $notes = @{}
    foreach ($category in $weights.Keys) {
        $scores[$category] = if ($enabled -contains $category) { 100 } else { $null }
        $notes[$category] = ''
    }

    # A parse error caps the whole assessment: nothing else can be trusted.
    if ($hasParseError) {
        $firstError = @($parsed.Errors)[0].Message
        if ($enabled -contains 'Correctness') {
            $scores['Correctness'] = 0
            $notes['Correctness'] = "Parse error: $firstError"
        }
    }

    # --- Correctness ---
    # Correctness cannot be proven without executing the code, and this tool is
    # meant to compare arbitrary AI-generated scripts for which no bespoke Pester
    # test exists. So by default Correctness is a *static heuristic*: start at
    # 100 and deduct for defects that are detectable without running the code
    # (parse errors, PSScriptAnalyzer Error/ParseError findings, and commands
    # that resolve to nothing — typos or calls to cmdlets/functions that do not
    # exist). It is deliberately imprecise; supply -TestPath for a real,
    # test-driven score when one is available.
    if ($enabled -contains 'Correctness' -and -not $hasParseError) {
        if ($TestPath -and (Test-Path -LiteralPath $TestPath) -and (Get-Module -ListAvailable -Name Pester)) {
            try {
                Import-Module Pester -ErrorAction Stop -WarningAction SilentlyContinue
                $testResult = Invoke-Pester -Path $TestPath -PassThru -Output None -ErrorAction Stop
                if ($testResult.TotalCount -gt 0) {
                    $scores['Correctness'] = [math]::Round(($testResult.PassedCount / $testResult.TotalCount) * 100)
                    $notes['Correctness'] = "$($testResult.PassedCount)/$($testResult.TotalCount) tests passed"
                } else {
                    $scores['Correctness'] = 0
                    $notes['Correctness'] = 'No tests discovered'
                }
            } catch {
                $scores['Correctness'] = 0
                $notes['Correctness'] = "Pester run failed: $($_.Exception.Message)"
            }
        } else {
            # Static, execution-free heuristic.
            $correctnessScore = 100
            $correctnessNotes = @()

            # 1) PSScriptAnalyzer Error / ParseError severity = a genuine defect,
            #    not a style nit. Each one is a strong negative signal.
            $analyzerErrors = @($analyzerResults | Where-Object { $_.Severity -in 'Error', 'ParseError' })
            if ($analyzerErrors.Count) {
                $correctnessScore -= ($analyzerErrors.Count * 30)
                $correctnessNotes += "$($analyzerErrors.Count) analyzer error(s)"
            }

            # 2) Unresolved commands: a command name that is neither a function
            #    defined in the script nor resolvable on this host usually means a
            #    typo or a call to something that does not exist (e.g. a misspelled
            #    cmdlet). Dynamic invocations (& $var) report no name and are skipped.
            $definedFunctionNames = @($functions | ForEach-Object { $_.Name })
            $commandNames = @(
                $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
                    ForEach-Object { $_.GetCommandName() } |
                    Where-Object { $_ } |
                    Select-Object -Unique
            )
            $unresolved = @($commandNames | Where-Object {
                ($_ -notin $definedFunctionNames) -and -not (Get-Command -Name $_ -ErrorAction SilentlyContinue)
            })
            if ($unresolved.Count) {
                $correctnessScore -= ($unresolved.Count * 15)
                $correctnessNotes += "$($unresolved.Count) unresolved command(s): $($unresolved -join ', ')"
            }

            if (-not $correctnessNotes) { $correctnessNotes += 'no statically detectable defects (heuristic; not test-verified)' }
            $scores['Correctness'] = [math]::Max(0, [math]::Round($correctnessScore))
            $notes['Correctness'] = $correctnessNotes -join '; '
        }
    }

    # --- Metrics (cyclomatic complexity + function length) ---
    if ($enabled -contains 'Metrics') {
        $complexityScore = 100
        $lengthScore = 100
        $metricNotes = @()

        if (Get-CqRuleSetting -Config $config -Category 'Metrics' -RuleName 'EnableCyclomaticComplexity') {
            $cc = Get-CqCyclomaticComplexity -Ast $ast
            # Forgiving bands: input validation, bitwise/subnet math and pipeline
            # branching legitimately raise CC. Neither MS nor the DSC Community
            # style guides mandate a low complexity ceiling, so only genuinely
            # tangled code is penalized.
            $complexityScore = if ($cc -le 15) { 100 } elseif ($cc -le 30) { 80 } elseif ($cc -le 60) { 50 } else { 20 }
            $metricNotes += "CC=$cc"
        }

        if ((Get-CqRuleSetting -Config $config -Category 'Metrics' -RuleName 'EnableFunctionLengthCheck') -and $functions.Count -gt 0) {
            # Threshold is deliberately high (100 lines). A complete advanced
            # function with comment-based help, validation and 3 examples is
            # routinely 60-90 lines and must not be penalized for thoroughness.
            $longFunctions = @($functions | Where-Object { ($_.Extent.EndLineNumber - $_.Extent.StartLineNumber + 1) -gt 100 })
            $lengthScore = [math]::Max(0, 100 - ($longFunctions.Count / $functions.Count * 100))
            $metricNotes += "$($longFunctions.Count)/$($functions.Count) functions over 100 lines"
        }

        $scores['Metrics'] = [math]::Round(($complexityScore + $lengthScore) / 2)
        $notes['Metrics'] = $metricNotes -join '; '
    }

    # --- Robustness ---
    # Each check contributes to $possible only when it is *relevant* to the code
    # under test: error-handling checks are skipped for code that calls no
    # external commands, and ShouldProcess is skipped for read-only code that
    # changes no state. This avoids penalizing correct, idiomatic scripts (e.g.
    # a pure function that validates input with throw and has nothing to catch).
    if ($enabled -contains 'Robustness') {
        $earned = 0
        $possible = 0
        $robustNotes = @()

        # Command calls that are not the script's own functions => "external".
        # In-memory / session-local cmdlets are excluded: they neither perform
        # real I/O (so try/catch & -ErrorAction Stop are not required) nor change
        # persistent system state (so ShouldProcess does not apply).
        $pureCmdlets = @(
            'New-Object', 'New-TimeSpan', 'New-Guid', 'New-Variable', 'New-PSObject'
            'Add-Member', 'Add-Type'
            'Set-Variable', 'Set-Alias', 'Set-StrictMode'
            'Write-Output', 'Write-Verbose', 'Write-Debug', 'Write-Information', 'Write-Host'
            # Pure in-memory pipeline / utility cmdlets (no I/O, no system state)
            'ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object'
            'Measure-Object', 'Group-Object', 'Compare-Object', 'Get-Member'
            'Get-Random', 'Get-Date', 'Out-Null', 'Out-String'
            'Format-Table', 'Format-List', 'Format-Custom', 'Format-Wide'
        )
        $functionNames = @($functions | ForEach-Object { $_.Name })
        $commandAsts = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))
        $externalCommands = @($commandAsts | Where-Object {
            $name = $_.GetCommandName()
            $name -and ($name -notin $functionNames) -and ($name -notin $pureCmdlets)
        })
        $callsExternalCommands = $externalCommands.Count -gt 0

        # Mutating intent: state-changing verbs, file-write cmdlets, or output
        # redirection. Read-only verbs (Get/Test/Measure) and the in-memory
        # cmdlets above do not count.
        $mutatingVerbPattern = '^(Set|New|Remove|Add|Clear|Disable|Enable|Stop|Start|Restart|Move|Rename|Copy|Export|Import|Install|Uninstall|Register|Unregister|Save|Publish|Update|Reset|Suspend|Resume|Send)-'
        $mutatingCmdlets = 'Out-File', 'Set-Content', 'Add-Content', 'Tee-Object'
        $hasMutatingCommand = [bool](@($commandAsts | Where-Object {
            $name = $_.GetCommandName()
            $name -and ($name -notin $pureCmdlets) -and
            (($name -match $mutatingVerbPattern) -or ($name -in $mutatingCmdlets))
        }).Count)
        $hasFileRedirection = [bool]$ast.Find({ param($node)
            $node -is [System.Management.Automation.Language.FileRedirectionAst]
        }, $true)
        $hasMutatingIntent = $hasMutatingCommand -or $hasFileRedirection

        if (Get-CqRuleSetting -Config $config -Category 'Robustness' -RuleName 'RequireTryCatch') {
            # Only relevant when the code calls external commands that can fail.
            if ($callsExternalCommands) {
                $possible += 25
                if ($ast.Find({ param($node) $node -is [System.Management.Automation.Language.TryStatementAst] }, $true)) {
                    $earned += 25
                } else { $robustNotes += 'no try/catch around external calls' }
            } else {
                $robustNotes += 'try/catch n/a (no external calls)'
            }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Robustness' -RuleName 'RequireErrorActionStop') {
            # -ErrorAction Stop only matters when external commands are invoked.
            if ($callsExternalCommands) {
                $possible += 25
                if ($code -match '-ErrorAction\s+Stop' -or $code -match '\$ErrorActionPreference\s*=\s*[''"]Stop[''"]') {
                    $earned += 25
                } else { $robustNotes += 'no -ErrorAction Stop' }
            } else {
                $robustNotes += 'ErrorAction n/a (no external calls)'
            }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Robustness' -RuleName 'RequireShouldProcess') {
            # ShouldProcess is only correct for state-changing code; a read-only
            # function should NOT declare it, so don't penalize its absence.
            if ($hasMutatingIntent) {
                $possible += 25
                $hasShouldProcess = $functions | Where-Object {
                    $_.Body.ParamBlock -and
                    ($_.Body.ParamBlock.Attributes.NamedArguments.ArgumentName -contains 'SupportsShouldProcess')
                }
                if ($hasShouldProcess) { $earned += 25 } else { $robustNotes += 'no SupportsShouldProcess on mutating code' }
            } else {
                $robustNotes += 'ShouldProcess n/a (read-only)'
            }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Robustness' -RuleName 'RequireParamValidation') {
            $possible += 25
            # Credit either declarative [Validate*] attributes OR explicit
            # throw-based guard clauses inside a function body — both are
            # legitimate, idiomatic input validation in PowerShell.
            $hasValidateAttribute = [bool](@($functions | Where-Object {
                $_.Body.ParamBlock -and
                ($_.Body.ParamBlock.Parameters.Attributes.TypeName.Name -match '^Validate')
            }).Count)
            $hasThrowGuard = if ($functions.Count -gt 0) {
                [bool](@($functions | Where-Object {
                    $_.Body.FindAll({ param($node) $node -is [System.Management.Automation.Language.ThrowStatementAst] }, $true)
                }).Count)
            } else {
                [bool]$ast.Find({ param($node) $node -is [System.Management.Automation.Language.ThrowStatementAst] }, $true)
            }
            if ($hasValidateAttribute -or $hasThrowGuard) {
                $earned += 25
                $robustNotes += if ($hasValidateAttribute) { 'param validation via attribute' } else { 'param validation via throw guard' }
            } else {
                $robustNotes += 'no parameter validation'
            }
        }

        $scores['Robustness'] = if ($possible -gt 0) { [math]::Round($earned / $possible * 100) } else { 100 }
        $notes['Robustness'] = $robustNotes -join '; '
    }

    # --- Security ---
    if ($enabled -contains 'Security') {
        $deduction = 0
        $securityNotes = @()
        $flagged = @($analyzerResults | Where-Object { $_.RuleName -in $script:SecurityRules })

        if ((Get-CqRuleSetting -Config $config -Category 'Security' -RuleName 'CheckInvokeExpression') -and
            ($flagged.RuleName -contains 'PSAvoidUsingInvokeExpression')) {
            $deduction += 30; $securityNotes += 'Invoke-Expression'
        }
        if ((Get-CqRuleSetting -Config $config -Category 'Security' -RuleName 'CheckPlainTextPassword') -and
            (($flagged.RuleName -contains 'PSAvoidUsingPlainTextForPassword') -or
             ($flagged.RuleName -contains 'PSAvoidUsingConvertToSecureStringWithPlainText'))) {
            $deduction += 30; $securityNotes += 'plain-text secret'
        }
        if ((Get-CqRuleSetting -Config $config -Category 'Security' -RuleName 'CheckSecureStringUsage') -and
            ($code -match 'SecureString|PSCredential')) {
            $deduction = [math]::Max(0, $deduction - 20); $securityNotes += 'uses SecureString/PSCredential (credit)'
        }
        if (-not $analyzerAvailable) { $securityNotes += 'PSScriptAnalyzer not available' }

        $scores['Security'] = [math]::Max(0, 100 - $deduction)
        $notes['Security'] = $securityNotes -join '; '
    }

    # --- Craftsmanship ---
    if ($enabled -contains 'Craftsmanship') {
        $craftScore = 100
        $craftNotes = @()

        if (Get-CqRuleSetting -Config $config -Category 'Craftsmanship' -RuleName 'RequireAdvancedFunction') {
            # MS strongly-encouraged guidance: package reusable tools as advanced
            # functions with [CmdletBinding()]. A script that does its work at
            # script scope with no advanced function is missing the fundamental
            # tool structure, so it must not coast at a perfect Craftsmanship
            # score just because the function-gated checks below were skipped.
            $advanced = @($functions | Where-Object {
                $_.Body.ParamBlock -and ($_.Body.ParamBlock.Attributes.TypeName.Name -contains 'CmdletBinding')
            })
            if ($advanced.Count -eq 0) {
                $craftScore -= 40
                $craftNotes += if ($functions.Count -eq 0) {
                    'no function defined (expected an advanced function with [CmdletBinding()])'
                } else {
                    'no advanced function ([CmdletBinding()] missing)'
                }
            }
        }
        if ((Get-CqRuleSetting -Config $config -Category 'Craftsmanship' -RuleName 'CheckFunctionLengthSRP') -and $functions.Count -gt 0) {
            # High threshold: a thorough advanced function is not a code smell.
            $long = @($functions | Where-Object { ($_.Extent.EndLineNumber - $_.Extent.StartLineNumber + 1) -gt 100 })
            $craftScore -= ($long.Count / $functions.Count * 50)
            if ($long.Count) { $craftNotes += "$($long.Count) function(s) over 100 lines" }
        }
        if ((Get-CqRuleSetting -Config $config -Category 'Craftsmanship' -RuleName 'CheckParameterCountSRP') -and $functions.Count -gt 0) {
            # MS guidance explicitly sets no hard limit on parameter count; only
            # flag clearly bloated signatures (>8) as a possible SRP smell.
            $bloated = @($functions | Where-Object { $_.Body.ParamBlock -and $_.Body.ParamBlock.Parameters.Count -gt 8 })
            $craftScore -= ($bloated.Count / $functions.Count * 30)
            if ($bloated.Count) { $craftNotes += "$($bloated.Count) function(s) with >8 params" }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Craftsmanship' -RuleName 'CheckGlobalVariables') {
            $globals = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.VariablePath.IsGlobal }, $true))
            $craftScore -= ($globals.Count * 10)
            if ($globals.Count) { $craftNotes += "$($globals.Count) global variable(s)" }
        }

        $scores['Craftsmanship'] = [math]::Max(0, [math]::Round($craftScore))
        $notes['Craftsmanship'] = $craftNotes -join '; '
    }

    # --- Readability ---
    if ($enabled -contains 'Readability') {
        $readScore = 100
        $readNotes = @()

        if (Get-CqRuleSetting -Config $config -Category 'Readability' -RuleName 'PenalizeAliases') {
            $commandAsts = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))
            $aliasCount = 0
            foreach ($command in $commandAsts) {
                $name = $command.GetCommandName()
                if ($name -and (Get-Alias -Name $name -ErrorAction SilentlyContinue)) { $aliasCount++ }
            }
            $readScore -= ($aliasCount * 5)
            if ($aliasCount) { $readNotes += "$aliasCount alias use(s)" }
        }
        if ($functions.Count -gt 0) {
            if (Get-CqRuleSetting -Config $config -Category 'Readability' -RuleName 'RequirePascalCaseFunctions') {
                $nonPascal = @($functions | Where-Object { $_.Name -cnotmatch '^[A-Z][a-z]+-[A-Z]' })
                $readScore -= ($nonPascal.Count / $functions.Count * 20)
                if ($nonPascal.Count) { $readNotes += "$($nonPascal.Count) non Verb-Noun name(s)" }
            }
            if (Get-CqRuleSetting -Config $config -Category 'Readability' -RuleName 'RequireApprovedVerbs') {
                # MS Required Development Guideline RD01: the verb must come from
                # the approved set (Get-Verb). Only checks Verb-Noun names.
                $unapproved = @($functions | Where-Object {
                    ($_.Name -like '*-*') -and ((($_.Name -split '-', 2)[0]) -notin $script:ApprovedVerbs)
                })
                $readScore -= ($unapproved.Count / $functions.Count * 20)
                if ($unapproved.Count) { $readNotes += "$($unapproved.Count) unapproved verb(s)" }
            }
            if (Get-CqRuleSetting -Config $config -Category 'Readability' -RuleName 'RequireCommentBasedHelp') {
                $withHelp = @($functions | Where-Object { $_.GetHelpContent() })
                $readScore -= (($functions.Count - $withHelp.Count) / $functions.Count * 20)
                $readNotes += "$($withHelp.Count)/$($functions.Count) functions documented"
            }
        }

        $scores['Readability'] = [math]::Max(0, [math]::Min(100, [math]::Round($readScore)))
        $notes['Readability'] = $readNotes -join '; '
    }

    # --- Performance (filter-left) ---
    if ($enabled -contains 'Performance') {
        if (Get-CqRuleSetting -Config $config -Category 'Performance' -RuleName 'CheckFilterLeft') {
            $pipelines = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.PipelineAst] -and $node.PipelineElements.Count -gt 1 }, $true))
            $violations = 0
            foreach ($pipeline in $pipelines) {
                $elements = $pipeline.PipelineElements
                for ($i = 0; $i -lt $elements.Count - 1; $i++) {
                    $current = $elements[$i]
                    $next = $elements[$i + 1]
                    if ($current -is [System.Management.Automation.Language.CommandAst] -and $next -is [System.Management.Automation.Language.CommandAst]) {
                        $producer = $current.GetCommandName()
                        $consumer = $next.GetCommandName()
                        if ($producer -in 'Get-ChildItem', 'Get-Process', 'Get-Service', 'Get-Item' -and
                            $consumer -in 'Where-Object', 'where', '?') {
                            $violations++
                        }
                    }
                }
            }
            $scores['Performance'] = [math]::Max(0, 100 - ($violations * 15))
            if ($violations) { $notes['Performance'] = "$violations late-filter pipeline(s)" }
        }
    }

    # --- Testability ---
    if ($enabled -contains 'Testability') {
        if (Get-CqRuleSetting -Config $config -Category 'Testability' -RuleName 'CheckParameterizedFunctions') {
            if ($functions.Count -gt 0) {
                $parameterized = @($functions | Where-Object { $_.Body.ParamBlock -and $_.Body.ParamBlock.Parameters.Count -gt 0 })
                $scores['Testability'] = [math]::Round($parameterized.Count / $functions.Count * 100)
                $notes['Testability'] = "$($parameterized.Count)/$($functions.Count) functions parameterized"
            } else {
                $scores['Testability'] = 50
                $notes['Testability'] = 'raw script, no functions'
            }
        }
    }

    # --- Linting (PSScriptAnalyzer + DSC Community style) ---
    if ($enabled -contains 'Linting') {
        $lintScore = 100
        $lintNotes = @()

        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'UsePSScriptAnalyzer') {
            if ($analyzerAvailable) {
                $lintScore -= ($analyzerResults.Count * 3)
                if ($analyzerResults.Count) { $lintNotes += "$($analyzerResults.Count) analyzer finding(s)" }
            } else {
                $lintNotes += 'PSScriptAnalyzer not available'
            }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'CheckOneLinePipes') {
            $lines = $code -split "`r`n|`n"
            $multiPipe = @($lines | Where-Object { (@($_.ToCharArray() | Where-Object { $_ -eq '|' })).Count -gt 1 }).Count
            $lintScore -= ($multiPipe * 5)
            if ($multiPipe) { $lintNotes += "$multiPipe line(s) with >1 pipe" }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'CheckNullOnLeft') {
            $nullRight = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.BinaryExpressionAst] -and
                $node.Operator -in 'Ieq', 'Ceq', 'Ine', 'Cne' -and
                $node.Right.Extent.Text -eq '$null'
            }, $true)).Count
            $lintScore -= ($nullRight * 10)
            if ($nullRight) { $lintNotes += "$nullRight `$null-on-right comparison(s)" }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'CheckHardcodedComputerName') {
            $hardcoded = ([regex]::Matches($code, "-ComputerName\s+['""][^'""]+['""]")).Count
            $lintScore -= ($hardcoded * 10)
            if ($hardcoded) { $lintNotes += "$hardcoded hard-coded ComputerName" }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'CheckEmptyCatchBlocks') {
            $emptyCatch = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CatchClauseAst] }, $true) |
                Where-Object { $_.Body.Statements.Count -eq 0 }).Count
            $lintScore -= ($emptyCatch * 15)
            if ($emptyCatch) { $lintNotes += "$emptyCatch empty catch block(s)" }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'CheckGlobalVariables') {
            $globals = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.VariablePath.IsGlobal }, $true)).Count
            $lintScore -= ($globals * 10)
            if ($globals) { $lintNotes += "$globals global variable(s)" }
        }
        if (Get-CqRuleSetting -Config $config -Category 'Linting' -RuleName 'CheckCredentialType') {
            $plainCred = 0
            foreach ($paramBlock in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParamBlockAst] }, $true)) {
                foreach ($parameter in $paramBlock.Parameters) {
                    if ($parameter.Name.VariablePath.UserPath -match 'Pass|Cred' -and $parameter.StaticType -eq [string]) {
                        $plainCred++
                    }
                }
            }
            $lintScore -= ($plainCred * 20)
            if ($plainCred) { $lintNotes += "$plainCred plain-text credential param(s)" }
        }

        $scores['Linting'] = [math]::Max(0, [math]::Round($lintScore))
        $notes['Linting'] = $lintNotes -join '; '
    }

    # --- Assemble result ---
    # A category whose score is $null was not measured (e.g. Correctness with no
    # Pester test) or is not applicable. It is still emitted for transparency but
    # excluded from the weighted total so it neither inflates nor deflates the
    # overall score.
    $categories = foreach ($category in $weights.Keys) {
        if ($enabled -notcontains $category) { continue }
        $score = $scores[$category]
        $weight = $weights[$category]
        $isMeasured = $null -ne $score
        [pscustomobject]@{
            PSTypeName = 'CodeQuality.Category'
            Category   = $category
            Score      = $score
            Weight     = $weight
            Weighted   = if ($isMeasured) { [math]::Round($score * $weight / 100, 2) } else { $null }
            Measured   = $isMeasured
            Notes      = $notes[$category]
        }
    }

    $measuredCategories = @($categories | Where-Object { $_.Measured })
    $totalWeight = ($measuredCategories | Measure-Object -Property Weight -Sum).Sum
    $overall = if ($totalWeight -gt 0) {
        [math]::Round((($measuredCategories | Measure-Object -Property Weighted -Sum).Sum) / $totalWeight * 100, 2)
    } else { 0 }

    [pscustomobject]@{
        PSTypeName   = 'CodeQuality.Assessment'
        Source       = $source
        OverallScore = $overall
        MaxScore     = 100
        ParseError   = $hasParseError
        Categories   = @($categories)
    }
}

function Invoke-BatchCodeQuality {
    <#
    .SYNOPSIS
        Assesses every PowerShell script in a folder and returns a comparison report.

    .DESCRIPTION
        Scans a source folder for script files, maps each to a Model identifier,
        runs Invoke-CodeQuality (optionally with a per-Model config and a matching
        Pester test file), and returns one summary row per script. For a fair
        head-to-head comparison, omit -ConfigFolder so every script is scored with
        the same default rubric.

    .PARAMETER SourceFolder
        Root folder containing the scripts to assess.

    .PARAMETER ModelMapping
        How to derive the Model identifier for each script:
        ParentFolder (the immediate parent folder name), FileNamePrefix (the part
        of the file name before the first underscore), or FileName (the base name).

    .PARAMETER ConfigFolder
        Optional folder of per-Model JSON configs named <Model>.json. Use only for
        deliberately model-specific assessments, not for fair comparisons.

    .PARAMETER TestFolder
        Optional folder of Pester tests; a file named <ScriptBaseName>.Tests.ps1
        is used for the Correctness score of the matching script.

    .PARAMETER OutputCsv
        Optional path to export the summary rows as CSV.

    .PARAMETER Recurse
        Search sub-folders recursively. Enabled by default.

    .EXAMPLE
        Invoke-BatchCodeQuality -SourceFolder .\AI-Outputs

        Scores every script under AI-Outputs with the uniform default rubric.

    .EXAMPLE
        Invoke-BatchCodeQuality -SourceFolder .\Scripts -TestFolder .\Tests -OutputCsv .\report.csv |
            Sort-Object OverallScore -Descending

        Includes correctness, writes a CSV, and ranks the models by overall score.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

        One row per script: Model, File, OverallScore, ParseError, and one
        <Category> column per scored dimension.

    .LINK
        Invoke-CodeQuality
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceFolder,

        [Parameter()]
        [ValidateSet('ParentFolder', 'FileNamePrefix', 'FileName')]
        [string]$ModelMapping = 'ParentFolder',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigFolder,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$TestFolder,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$OutputCsv,

        [Parameter()]
        [switch]$Recurse = $true
    )

    if (-not (Test-Path -LiteralPath $SourceFolder)) {
        throw "Source folder not found: $SourceFolder"
    }

    $getParams = @{
        Path   = $SourceFolder
        Filter = '*.ps1'
        File   = $true
    }
    if ($Recurse) { $getParams['Recurse'] = $true }
    $scripts = @(Get-ChildItem @getParams | Where-Object { $_.Name -notlike '*.Tests.ps1' })

    if ($scripts.Count -eq 0) {
        Write-Warning "No .ps1 files found in $SourceFolder"
        return
    }

    $results = foreach ($script in $scripts) {
        Write-Verbose "Assessing $($script.FullName)"

        $model = switch ($ModelMapping) {
            'ParentFolder'   { $script.Directory.Name }
            'FileNamePrefix' { ($script.BaseName -split '_', 2)[0] }
            'FileName'       { $script.BaseName }
        }

        $configPath = $null
        if ($ConfigFolder -and (Test-Path -LiteralPath $ConfigFolder)) {
            $candidate = Join-Path $ConfigFolder "$model.json"
            if (Test-Path -LiteralPath $candidate) { $configPath = $candidate }
        }

        $testPath = $null
        if ($TestFolder -and (Test-Path -LiteralPath $TestFolder)) {
            $candidate = Join-Path $TestFolder "$($script.BaseName).Tests.ps1"
            if (Test-Path -LiteralPath $candidate) { $testPath = $candidate }
        }

        $row = [ordered]@{
            Model        = $model
            File         = $script.FullName
            OverallScore = $null
            ParseError   = $null
        }

        try {
            $invokeParams = @{ Path = $script.FullName }
            if ($testPath) { $invokeParams['TestPath'] = $testPath }
            if ($configPath) { $invokeParams['ConfigPath'] = $configPath }

            $assessment = Invoke-CodeQuality @invokeParams
            $row['OverallScore'] = $assessment.OverallScore
            $row['ParseError'] = $assessment.ParseError
            foreach ($category in $assessment.Categories) {
                $row[$category.Category] = $category.Score
            }
        } catch {
            Write-Warning "Assessment failed for $($script.FullName): $($_.Exception.Message)"
            $row['OverallScore'] = 'N/A'
        }

        [pscustomobject]$row
    }

    if ($OutputCsv) {
        $results | Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Encoding utf8
        Write-Verbose "Report written to $OutputCsv"
    }

    $results
}

#endregion Public functions

Export-ModuleMember -Function Invoke-CodeQuality, Invoke-BatchCodeQuality
