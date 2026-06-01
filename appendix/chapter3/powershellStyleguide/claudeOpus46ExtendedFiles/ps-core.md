---
trigger: always_on
description: Core PowerShell coding standard — naming, formatting, functions, error handling, security, output
---
# Generated from: core/powershell-style-rules.yaml v1.0.0
# Do not edit — regenerate from core.

# PowerShell Coding Standard — Core Rules

## Security
- Use [PSCredential] for credentials — never [string] passwords (SEC-001)
- Never use ConvertTo-SecureString -AsPlainText -Force in production (SEC-002)
- Accept PSCredential as parameter — do not call Get-Credential inside functions (SEC-003)

## Error Handling
- Use -ErrorAction Stop on cmdlets inside try blocks (ERR-001)
- Place entire transaction inside try block (ERR-002)
- Use ThrowTerminatingError() for critical failures (ERR-003)

## Naming
- Verb-Noun with PascalCase; approved verbs only (NAM-001)
- PascalCase for all public identifiers (NAM-002)
- Keywords and operators in lowercase (NAM-003)
- Full command names — no aliases (NAM-004)
- Full explicit parameter names — no positional binding (NAM-005)
- Explicit paths via $PSScriptRoot (NAM-006)

## Function Design
- Always [CmdletBinding()] (FUN-001)
- Explicit param(), begin, process, end in order (FUN-002)
- No return keyword — emit directly in process block (FUN-003)
- Output in process {}, not begin/end (FUN-004)
- Validation attributes over body validation (FUN-005)
- [OutputType()] on all advanced functions (FUN-006)
- DefaultParameterSetName with parameter sets (FUN-007)
- SupportsShouldProcess for state-changing functions (FUN-008)

## Formatting
- 4 spaces indent, no tabs (FMT-001)
- Max 115 chars; use splatting (FMT-002)
- OTBS: opening brace end of line (FMT-003)
- No backtick continuation (FMT-004)
- Space around operators (FMT-006)
- No semicolons as terminators (FMT-007)
- No trailing whitespace (FMT-008)

## Documentation
- Comment-based help inside every function (DOC-001)
- Parameter comments above declarations (DOC-002)
- Comments explain why, not what (DOC-003)

## Output
- Write-Verbose/Debug/Information — not Write-Host (OUT-001)
- No Format-* inside reusable functions (OUT-002)

## Performance
- [uint32] cast for bitwise ops — prevent int64 sign-extension (PRF-003)
