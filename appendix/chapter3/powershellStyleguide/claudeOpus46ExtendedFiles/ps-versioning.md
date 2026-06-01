---
trigger: model_decision
description: PowerShell module versioning and manifest rules — apply when working on .psd1 manifests or release workflows
---
# Generated from: core/powershell-style-rules.yaml v1.0.0
# Do not edit — regenerate from core.

# Module Versioning (SemVer 2.0.0)

- Use Semantic Versioning MAJOR.MINOR.PATCH for ModuleVersion (VER-001)
  - MAJOR: breaking changes
  - MINOR: backward-compatible additions
  - PATCH: backward-compatible bug fixes
- Use pre-release labels via Prerelease manifest field (VER-002)
  - Format: -alpha, -beta.1, -rc.1
- Never modify a released version — publish fixes as new version (VER-003)
- Provide complete .psd1 manifest for every module (VER-004)
  - Required: ModuleVersion, Author, Description, FunctionsToExport
- Reset lower segments on increment: MINOR resets PATCH; MAJOR resets both (VER-005)

# Language & Interop

- Declare #Requires -Version for minimum PowerShell version (LNG-001)
- Prefer native cmdlets over .NET methods or external tools (LNG-002)
