@{
    RootModule        = 'CodeQuality.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = 'f3b6c1d2-9a4e-4d18-bb27-2c6f7e1a4d92'
    Author            = 'Reverse AI-ngineering (PSConfEU 2026)'
    Description       = 'Multi-dimensional PowerShell code-quality assessment: score and compare AI-generated scripts on a weighted rubric (correctness, metrics, robustness, security, craftsmanship, readability, performance, testability, linting).'
    PowerShellVersion = '7.0'
    FormatsToProcess  = @('CodeQuality.format.ps1xml')
    FunctionsToExport = @('Invoke-CodeQuality','Invoke-BatchCodeQuality')
    CmdletsToExport   = @()
    AliasesToExport   = @()
    VariablesToExport = @()
}
