# Generated from: core/powershell-style-rules.yaml v1.0.0
# Do not edit — regenerate from core.

# PowerShell Coding Standard (Prioritised)

## Security
- Use [PSCredential] for credentials — never [string] passwords
- Never use ConvertTo-SecureString -AsPlainText -Force in production
- Accept PSCredential as parameter — do not call Get-Credential inside functions

## Error Handling
- Use -ErrorAction Stop on cmdlets inside try blocks
- Place entire transaction inside try block — no external success flags
- Use ThrowTerminatingError() for critical failures

## Naming
- Use Verb-Noun with PascalCase; only approved verbs from Get-Verb
- Use PascalCase for all public identifiers
- Use full command names — no aliases in scripts
- Use full explicit parameter names — no positional binding
- Use explicit paths via $PSScriptRoot — no ~ or relative paths
- Write keywords and operators in lowercase

## Function Design
- Always use [CmdletBinding()] on functions and scripts
- Declare param(), begin, process, end explicitly in order
- Avoid return keyword — emit objects directly in process block
- Use parameter validation attributes not body validation
- Specify [OutputType()] on all advanced functions
- Provide DefaultParameterSetName with parameter sets
- Use SupportsShouldProcess for state-changing functions

## Formatting
- 4 spaces per indent, no tabs
- Max 115 chars per line; use splatting for long commands
- One True Brace Style: opening brace end of line
- No backtick line continuation — use splatting or natural breaks
- Space around operators and parameters
- No semicolons as line terminators
- No trailing whitespace

## Documentation
- Comment-based help (.SYNOPSIS + .EXAMPLE) inside every function

## Output
- Use Write-Verbose/Debug/Information — not Write-Host
- No Format-Table/List inside reusable functions

## Versioning
- Semantic Versioning MAJOR.MINOR.PATCH in module manifests
- Never modify released versions
- Provide .psd1 manifest for every module

## Performance
- Cast [uint32] for bitwise ops to prevent int64 sign-extension
