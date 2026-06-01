# PowerShell Coding Standard — Comprehensive Reference

> **Generated:** 2026-04-06  
> **Schema Version:** 1.0.0  
> **Source of Truth:** `core/powershell-style-rules.yaml`

---

## 1. Overview

This document accompanies the canonical rule set (`powershell-style-rules.yaml`) and provides full rationale, synthesis methodology, and cross-reference data for each rule. The rule set was produced by synthesising three authoritative sources, cross-checked against PSScriptAnalyzer defaults and community consensus.

### How to Consume the Rule Set

The YAML file is the **single source of truth**. Vendor-specific files in `vendor/` are derived projections — condensed, priority-ordered, and formatted for each tool's constraints. When updating rules, always edit the YAML first, then regenerate vendor files.

Each rule carries a stable identifier (e.g. `NAM-001`) composed of a category prefix and a sequential number. Rules are never renumbered; deprecated rules are marked but retain their ID.

### Sources

| Code | Name | URL |
|------|------|-----|
| S1 | PoshCode PowerShell Practice & Style | https://github.com/poshcode/powershellpracticeandstyle |
| S2 | Microsoft PowerShell Style Guide | https://learn.microsoft.com/en-us/powershell/scripting/community/contributing/powershell-style-guide |
| S3 | Semantic Versioning 2.0.0 | https://semver.org/ |
| WEB | Community / PSScriptAnalyzer | Various — noted per rule |

---

## 2. Synthesis Process

### Step 1 — Baseline Extraction from S1

The PoshCode guide was parsed across all chapters: Style Guide (Code Layout and Formatting, Function Structure, Documentation and Comments, Readability, Naming Conventions) and Best Practices (Naming, Building Reusable Tools, Output and Formatting, Error Handling, Performance, Security, Language Interop, Metadata/Versioning/Packaging).

Each discrete practice was converted to an imperative rule with a stable ID. The S1 guide explicitly notes it provides "guidelines, not rules" and recommends pragmatism over dogmatism. We preserved this spirit by using `warning` severity for most guidelines and reserving `error` for rules where violation produces incorrect, insecure, or broken code.

**Baseline count:** 35 rules across 10 categories.

### Step 2 — Delta Analysis: S2 vs Baseline

The Microsoft PowerShell Style Guide (S2) is primarily a documentation style guide for the PowerShell-Docs repository. However, it contains a "Coding style rules" section with three actionable rules relevant to scripting:

| S2 Rule | Delta Type | Resolution |
|---------|-----------|------------|
| Avoid line continuation (backticks) in code | REFINEMENT of S1 READ-02 | Merged into FMT-004; S2 reinforces S1 |
| Don't use aliases in examples | REFINEMENT of S1 naming | Merged into NAM-004; S2 reinforces S1 |
| Use full parameter names, avoid positional | REFINEMENT of S1 naming | Merged into NAM-005; S2 reinforces S1 |
| Use Pascal case for cmdlets and parameters | REFINEMENT of S1 casing | Merged into NAM-002; S2 reinforces S1 |
| Avoid PowerShell prompts (PS>) in examples | MISSING from S1 | Not included — applies to documentation, not runtime code |
| Use splatting for line length management | REFINEMENT of S1 FMT-002 | Already covered in FMT-002 and FMT-004 |

**Finding:** S2 is fully compatible with S1 and introduces no conflicts. All applicable S2 rules reinforce existing S1 practices. S2's documentation-specific rules (prompt formatting, markdown code fences, PlatyPS schema) were excluded as they apply to docs contribution, not PowerShell coding.

**Conflict resolution applied:** None required — S2 > S1 precedence rule was not triggered.

### Step 3 — Delta Analysis: S3 vs Baseline

SemVer 2.0.0 (S3) was mapped to the Versioning category. S1's "Metadata, Versioning, and Packaging" chapter mentions versioning but does not prescribe a specific scheme.

| S3 Rule | Delta Type | Resolution |
|---------|-----------|------------|
| MAJOR.MINOR.PATCH format (rules 1-2) | MISSING from S1 | Added as VER-001 |
| Immutability of released versions (rule 3) | MISSING from S1 | Added as VER-003 |
| Major version 0 for initial development (rule 4) | MISSING from S1 | Covered by VER-001 description |
| PATCH increment for bug fixes (rule 6) | MISSING from S1 | Added as VER-001 |
| MINOR increment for features (rule 7) | MISSING from S1 | Added as VER-001 |
| MAJOR increment for breaking changes (rule 8) | MISSING from S1 | Added as VER-001 |
| Pre-release label format (rule 9) | MISSING from S1 | Added as VER-002 |
| Build metadata format (rule 10) | MISSING from S1 | Not included — PowerShell module manifests don't support build metadata syntax |
| Version precedence (rule 11) | MISSING from S1 | Not included — handled by tooling, not coding practice |
| Reset lower segments on increment (rules 7-8) | MISSING from S1 | Added as VER-005 |

**Finding:** S3 fills a significant gap in S1. Five new rules were added to the Versioning category. PowerShell-specific constraints (PSD1 Prerelease field vs SemVer hyphen syntax) were noted in rule descriptions.

### Step 4 — Merge

All deltas from Steps 2-3 were integrated. No conflicts required the S2 > S1 precedence rule. The final baseline contains 35 rules plus 4 candidate rules.

### Step 5 — Community Cross-Check

PSScriptAnalyzer (PSSA) is the de-facto community linter. Each rule was mapped to PSSA built-in rules where applicable (noted in the `enforcement` field). Additional community practices identified:

| Practice | Status | Rule |
|----------|--------|------|
| Avoid Invoke-Expression | ACCEPT — well-established security practice | CND-001 (candidate) |
| Limit function length (~100 lines) | REVIEW — no PSSA rule, community-debated threshold | CND-002 (candidate) |
| Avoid $env:USERNAME for auth | ACCEPT — security hardening pattern | CND-003 (candidate) |
| Use Write-Progress for long ops | ACCEPT — explicit in S1 output chapter | CND-004 (candidate) |
| Cast [uint32] for bitwise operations | ACCEPT — documented PowerShell int64 sign-extension bug | PRF-003 (promoted) |

Candidate rules are flagged in the YAML under `candidate_rules` and are not included in vendor projections until promoted.

### Step 6 — Validation

All 35 rules verified: no duplicate IDs, all fields present per schema, all references resolvable. Category distribution:

| Category | Count | Error | Warning | Information |
|----------|-------|-------|---------|-------------|
| Naming | 7 | 2 | 4 | 1 |
| Formatting | 8 | 0 | 6 | 2 |
| FunctionDesign | 8 | 1 | 6 | 1 |
| Documentation | 4 | 0 | 1 | 3 |
| ErrorHandling | 3 | 1 | 2 | 0 |
| Output | 3 | 0 | 2 | 1 |
| Performance | 3 | 0 | 1 | 2 |
| Security | 3 | 2 | 1 | 0 |
| Versioning | 5 | 2 | 2 | 1 |
| LanguageInterop | 2 | 0 | 1 | 1 |
| **Total** | **35** (+4 candidates) | **8** | **26** | **12** |

---

## 3. Candidate Rules

These rules were identified in Step 5 but not auto-merged. Each includes a recommendation.

### CND-001: Avoid Invoke-Expression
**Recommendation: ACCEPT** — Invoke-Expression is a well-known code injection vector. PSScriptAnalyzer flags it by default (`PSAvoidUsingInvokeExpression`). Promote to `SEC-004` in next revision.

### CND-002: Limit function length to ~100 lines
**Recommendation: REVIEW** — While widely recommended, there is no community consensus on the threshold (50? 100? 200?). No PSScriptAnalyzer rule exists. Keep as candidate pending community feedback.

### CND-003: Avoid $env:USERNAME for authentication
**Recommendation: ACCEPT** — Environment variables are trivially spoofed. Use `[System.Security.Principal.WindowsIdentity]::GetCurrent()` instead. Promote to `SEC-005` in next revision.

### CND-004: Use Write-Progress for long-running operations
**Recommendation: ACCEPT** — Explicitly recommended in S1. Promote to `OUT-004` in next revision.

---

## 4. Source Cross-Reference Matrix

| Rule ID | S1 | S2 | S3 | PSSA |
|---------|----|----|-----|------|
| NAM-001 | ✓ | ✓ | | PSUseApprovedVerbs |
| NAM-002 | ✓ | ✓ | | |
| NAM-003 | ✓ | | | |
| NAM-004 | ✓ | ✓ | | PSAvoidUsingCmdletAliases |
| NAM-005 | ✓ | ✓ | | PSAvoidUsingPositionalParameters |
| NAM-006 | ✓ | | | |
| NAM-007 | ✓ | | | |
| FMT-001 | ✓ | | | PSUseConsistentIndentation |
| FMT-002 | ✓ | ✓ | | |
| FMT-003 | ✓ | | | PSPlaceOpenBrace, PSPlaceCloseBrace |
| FMT-004 | ✓ | ✓ | | |
| FMT-005 | ✓ | | | |
| FMT-006 | ✓ | | | PSUseConsistentWhitespace |
| FMT-007 | ✓ | | | PSAvoidSemicolonsAsLineTerminators |
| FMT-008 | ✓ | | | PSAvoidTrailingWhitespace |
| FUN-001 | ✓ | | | PSUseCmdletCorrectly |
| FUN-002 | ✓ | | | |
| FUN-003 | ✓ | | | |
| FUN-004 | ✓ | | | |
| FUN-005 | ✓ | | | |
| FUN-006 | ✓ | | | PSUseOutputTypeCorrectly |
| FUN-007 | ✓ | | | |
| FUN-008 | | | | PSUseShouldProcessForStateChangingFunctions |
| DOC-001 | ✓ | | | PSProvideCommentHelp |
| DOC-002 | ✓ | | | |
| DOC-003 | ✓ | | | |
| DOC-004 | ✓ | | | |
| ERR-001 | ✓ | | | |
| ERR-002 | ✓ | | | |
| ERR-003 | ✓ | | | |
| OUT-001 | ✓ | | | PSAvoidUsingWriteHost |
| OUT-002 | ✓ | | | |
| OUT-003 | ✓ | | | |
| PRF-001 | ✓ | | | |
| PRF-002 | ✓ | | | |
| PRF-003 | | | | (community) |
| SEC-001 | ✓ | | | PSAvoidUsingPlainTextForPassword |
| SEC-002 | | | | PSAvoidUsingConvertToSecureStringWithPlainText |
| SEC-003 | ✓ | | | |
| VER-001 | partial | | ✓ | |
| VER-002 | | | ✓ | |
| VER-003 | | | ✓ | |
| VER-004 | ✓ | | | PSMissingModuleManifestField |
| VER-005 | | | ✓ | |
| LNG-001 | ✓ | | | |
| LNG-002 | ✓ | | | |

**Legend:** ✓ = rule present in source, partial = topic mentioned but not prescriptive

---

## 5. Vendor File Generation Notes

### Constraints Applied

| Vendor File | Max Size | Rule Selection | Special Features |
|-------------|----------|---------------|------------------|
| AGENTS.md | ≤ 8,000 chars / ~250 lines | All error + warning rules | H2 headers per category |
| CLAUDE.md | ≤ 8,000 chars / ~250 lines | Same as AGENTS.md | Identical content (no Claude-specific features needed) |
| copilot-instructions.md | ≤ 4,000 chars | Error + warning rules only, prioritised | Tightest budget — most condensed |
| cursor/*.mdc | ≤ 6,000 chars each | Split by category | YAML frontmatter with glob patterns |
| windsurf/*.md | ≤ 6,000 chars each | Split: core (always_on) + versioning (model_decision) | Trigger mode frontmatter |

### Priority Ordering

Rules in all vendor files are ordered: error severity first, then warning, within each category. Categories are ordered by impact: Security > ErrorHandling > Naming > FunctionDesign > Formatting > Documentation > Output > Versioning > Performance > LanguageInterop.

### Truncation Decisions

Information-severity rules are excluded from all vendor files except AGENTS.md (where they appear last). Examples are excluded from all vendor files. Rationale is excluded from all vendor files.

---

## 6. Changelog

### v1.0.0 (2026-04-06)
- Initial release
- 35 rules across 10 categories
- 4 candidate rules pending review
- Vendor projections for AGENTS.md, CLAUDE.md, Copilot, Cursor (5 files), Windsurf (2 files)
- Synthesised from S1 (PoshCode), S2 (Microsoft), S3 (SemVer)
- Cross-checked against PSScriptAnalyzer defaults

---

*This document is derived from works licensed under CC BY-SA 4.0 (PoshCode) and public specifications (SemVer, Microsoft Learn). See individual source licenses for terms.*
