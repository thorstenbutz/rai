---
description: PowerShell style for AI — quotes, naming, cmdlets, advanced functions, F8 demo override
globs: '**/*.ps1,**/*.psm1,**/*.psd1'
alwaysApply: false
---

# PowerShell (AI ruleset, condensed)

## Defaults (production / scripts)

- **Strings**: Prefer single quotes; use double only when expansion or embedding requires it.
- **Cmdlets**: Full names; **named parameters only**—no positional args; **no abbreviations**.
- **Output**: Avoid `Write-Host`; emit objects or use approved streams as appropriate.
- **Flow**: Omit `return` unless it clearly improves control flow.
- **Formatting**: Avoid the `-f` format operator unless unavoidable.
- **.NET**: Prefer static/type-accelerator syntax when stable; use **`New-Object`** when that is more reliable for handwritten code. Favor stable, mainstream .NET APIs.
- **Comments (explanatory)**: Prefix with **`##`**.

## Naming

- **Public** identifiers: **PascalCase**.
- **Private** helpers (variables, non-exported helpers): **camelCase**.
- **Simple functions** (private): **camelCase**, **no hyphen** in the name; plain `function` body—skip `[CmdletBinding()]` and heavy parameter metadata unless needed.
- **Advanced functions**: **`ApprovedVerb-SingularNoun`**. Comment-based help block **directly above** the function.
- **Parameters** (public or private): **PascalCase** (each name starts with a capital letter).

## Advanced functions (cmdlets)

- Use `[CmdletBinding()]`; implement **`begin` / `process` / `end`** for pipeline and array input.
- Add **`ValueFromPipeline`** and **`ValueFromPipelineByPropertyName`** where they make sense; put **ByValue** on the parameter that is the primary pipeline input.
- Accept **arrays** and process with loops where appropriate.
- Keep **each `[Parameter(...)]` line as a single line** (one-line attribute blocks).
- In attributes: **do not** use `$true` / `$false`; **avoid default values** in parameter declarations.
- Simple private helpers remain non-cmdlet **camelCase** functions without hyphens.

## F8 / demo mode (overrides)

When the task is explicitly **demo**, **F8**, **slide**, or **one-liner** style:

- Prefer **short, simple** script—ideally a **one-liner**.
- **No** functions or advanced cmdlets **unless the user asks**.
- **No** prerequisite checks or validation scaffolding.

All other sections are **relaxed** for that snippet only.
