# PowerShell Style Standard

A unified, machine-readable PowerShell coding standard synthesised from the PoshCode Practice & Style Guide, Microsoft PowerShell Style Guide, and Semantic Versioning 2.0.0 — with vendor-specific projections for every major aigentic IDE.

---

## Directory Structure

```
powershell-style-standard/
│
│   ─── CORE (vendor-agnostic, authoritative, version-controlled) ───
│
├── core/
│   ├── powershell-style-rules.yaml      ← CANONICAL RULE SET (source of truth)
│   │     35 rules, 10 categories, full schema per rule
│   │
│   └── powershell-style-reference.md    ← COMPREHENSIVE REFERENCE
│         Synthesis process, delta tables, candidate rules,
│         source cross-reference matrix, changelog
│
│   ─── VENDOR (tool-specific projections, derived from core/) ──────
│
└── vendor/
    │
    ├── AGENTS.md                        ← Cross-tool standard
    │     Works with: Codex, Cursor, Copilot, Windsurf,
    │     Gemini CLI, Claude Code (fallback), and others
    │
    ├── claude/
    │   └── CLAUDE.md                    ← Anthropic Claude Code
    │
    ├── github/
    │   └── copilot-instructions.md      ← GitHub Copilot (prioritised subset)
    │
    ├── cursor/
    │   └── rules/
    │       ├── ps-naming.mdc            ← Glob: *.ps1, *.psm1, *.psd1
    │       ├── ps-formatting.mdc        ← Glob: *.ps1, *.psm1
    │       ├── ps-error-handling.mdc    ← Glob: *.ps1, *.psm1
    │       ├── ps-documentation.mdc     ← Glob: *.ps1, *.psm1
    │       └── ps-versioning.mdc        ← Glob: *.psd1
    │
    └── windsurf/
        └── rules/
            ├── ps-core.md               ← Trigger: always_on
            └── ps-versioning.md         ← Trigger: model_decision
```

## Key Principle

**`core/` is the source of truth.** Vendor files in `vendor/` are derived projections — condensed, priority-ordered, and formatted for each tool's constraints. When updating rules, always edit `core/powershell-style-rules.yaml` first, then regenerate vendor files. Every vendor file carries a header comment noting this.

---

## Quick Start — Adoption by IDE

### AGENTS.md (universal — recommended starting point)
```bash
cp vendor/AGENTS.md <your-project-root>/AGENTS.md
```
Works with Codex, Cursor, Copilot, Windsurf, Gemini CLI, and Claude Code (as fallback).

### Claude Code
```bash
cp vendor/claude/CLAUDE.md <your-project-root>/CLAUDE.md
```

### GitHub Copilot
```bash
mkdir -p <your-project-root>/.github
cp vendor/github/copilot-instructions.md <your-project-root>/.github/copilot-instructions.md
```

### Cursor
```bash
mkdir -p <your-project-root>/.cursor/rules
cp vendor/cursor/rules/*.mdc <your-project-root>/.cursor/rules/
```

### Windsurf
```bash
mkdir -p <your-project-root>/.windsurf/rules
cp vendor/windsurf/rules/*.md <your-project-root>/.windsurf/rules/
```

### Multiple tools at once
Copy AGENTS.md to the project root (covers most tools), then add tool-specific files only for tools that benefit from their native features (e.g., Cursor's glob-scoped activation).

---

## Sources

| Code | Name | License |
|------|------|---------|
| S1 | [PoshCode PowerShell Practice & Style](https://github.com/poshcode/powershellpracticeandstyle) | CC BY-SA 4.0 |
| S2 | [Microsoft PowerShell Style Guide](https://learn.microsoft.com/en-us/powershell/scripting/community/contributing/powershell-style-guide) | MIT |
| S3 | [Semantic Versioning 2.0.0](https://semver.org/) | CC BY 3.0 |

---

## Rule Summary

| Category | Rules | Error | Warning | Information |
|----------|-------|-------|---------|-------------|
| Naming | 7 | 2 | 4 | 1 |
| Formatting | 8 | 0 | 6 | 2 |
| Function Design | 8 | 1 | 6 | 1 |
| Documentation | 4 | 0 | 1 | 3 |
| Error Handling | 3 | 1 | 2 | 0 |
| Output | 3 | 0 | 2 | 1 |
| Performance | 3 | 0 | 1 | 2 |
| Security | 3 | 2 | 1 | 0 |
| Versioning | 5 | 2 | 2 | 1 |
| Language & Interop | 2 | 0 | 1 | 1 |
| **Total** | **46** (35 + 4 candidates + 7 info) | **8** | **26** | **12** |

Plus 4 candidate rules pending promotion (see `core/powershell-style-reference.md`, Section 3).

---

## Contributing

1. Edit `core/powershell-style-rules.yaml` — never edit vendor files directly.
2. Assign new rules the next sequential ID in their category.
3. Include at least one source reference.
4. Regenerate vendor files and verify character limits.
5. Update the changelog in `core/powershell-style-reference.md`.
