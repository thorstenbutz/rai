# Generated from: core/powershell-style-rules.yaml v1.0.0
# Do not edit — regenerate from core.

# PowerShell Coding Standard

Apply these rules when writing or reviewing PowerShell code (.ps1, .psm1, .psd1 files).

## Security

- Use [PSCredential] for credentials — never accept passwords as [string] or store in plain text (SEC-001)
- Never use ConvertTo-SecureString -AsPlainText -Force in production code (SEC-002)
- Accept PSCredential as a parameter — do not call Get-Credential inside functions (SEC-003)

## Error Handling

- Use -ErrorAction Stop on cmdlets inside try blocks to make non-terminating errors trappable (ERR-001)
- Place all dependent commands inside a single try block rather than tracking success with flags (ERR-002)
- Use $PSCmdlet.ThrowTerminatingError() for critical failures, Write-Error for non-fatal issues (ERR-003)

## Naming

- Use Verb-Noun format with PascalCase for all function names; use only approved verbs from Get-Verb (NAM-001)
- Use PascalCase for all public identifiers: functions, parameters, variables, module names (NAM-002)
- Write PowerShell keywords (foreach, if, param) and operators (-eq, -match) in lowercase (NAM-003)
- Use full command names — never use aliases (gci, ?, %) in scripts (NAM-004)
- Use full explicit parameter names — do not rely on positional binding (NAM-005)
- Use full explicit paths based on $PSScriptRoot — avoid ~ and bare relative paths (NAM-006)

## Function Design

- Always use [CmdletBinding()] on every function and script (FUN-001)
- Declare param(), begin, process, end blocks explicitly and in order (FUN-002)
- Avoid the return keyword — emit objects directly in the process block (FUN-003)
- Emit pipeline output in process {}, not begin {} or end {} (FUN-004)
- Use parameter validation attributes ([ValidateRange()], [ValidateSet()], etc.) instead of body validation (FUN-005)
- Specify [OutputType()] on all advanced functions (FUN-006)
- Provide DefaultParameterSetName when using parameter sets (FUN-007)
- Use SupportsShouldProcess and call $PSCmdlet.ShouldProcess() for state-changing functions (FUN-008)

## Formatting

- Use four spaces per indentation level — no tabs (FMT-001)
- Limit lines to 115 characters; use splatting or implied continuation to break long lines (FMT-002)
- Use One True Brace Style: opening brace at end of line, closing brace on new line (FMT-003)
- Avoid backtick line continuation — use splatting, parentheses, brackets, or pipe breaks (FMT-004)
- Use a single space around operators and parameter names (FMT-006)
- Do not use semicolons as line terminators (FMT-007)
- Remove trailing whitespace from all lines (FMT-008)

## Documentation

- Write comment-based help (.SYNOPSIS + .EXAMPLE) inside every function (DOC-001)
- Document each parameter with a comment directly above its declaration in the param block (DOC-002)
- Write comments that explain reasoning and decisions, not what the code does (DOC-003)

## Output

- Use Write-Verbose, Write-Debug, Write-Information for status — not Write-Host (OUT-001)
- Do not use Format-Table or Format-List inside reusable functions (OUT-002)
- Avoid mixing output types in a single function (OUT-003)

## Versioning

- Use Semantic Versioning (MAJOR.MINOR.PATCH) for module versions in manifests (VER-001)
- Use pre-release labels (-alpha, -beta.1, -rc.1) for unstable versions via the Prerelease manifest field (VER-002)
- Never modify a released version — always release a new version number (VER-003)
- Provide a module manifest (.psd1) for every module with all required fields (VER-004)
- Reset PATCH to 0 when MINOR increments; reset MINOR and PATCH to 0 when MAJOR increments (VER-005)

## Performance

- Cast operands to [uint32] in bitwise operations to prevent int64 sign-extension bugs (PRF-003)
- Measure performance with Measure-Command before optimising (PRF-001)
- Prefer pipeline streaming over buffering entire collections into memory (PRF-002)

## Language & Interop

- Declare #Requires -Version for minimum PowerShell version compatibility (LNG-001)
- Prefer native PowerShell cmdlets over .NET methods or external executables (LNG-002)
