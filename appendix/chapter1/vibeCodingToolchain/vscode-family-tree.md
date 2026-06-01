# The VS Code Family Tree

*A simplified genealogy for IT instruction*

---

## The Family Metaphor — Key Definitions

| Relationship | Software equivalent | Test |
|---|---|---|
| **Parent** | The project that a tool is *built on top of* | "Does it run on / descend from this?" |
| **Child** | A **fork** — takes the parent's entire codebase and builds on it | "Was the parent's repo cloned to start this?" |
| **Sibling** | Shares a parent (same runtime/platform) but is independently built | "Same foundation, different codebase?" |
| **Grandparent** | The project that a *parent* was built on or inspired by | One more generation back |
| **Neighborhood** | The organization / ecosystem where the family lives | "Who employs / funds / hosts this?" |

**The golden rule:** Fork = child. Independent project on same platform = sibling.

---

## The Four Generations

### Generation 0 — Grandparents

**node-webkit (NW.js)** — Created by Roger Wang at Intel's Open Source Technology Center in Shanghai, 2011. First proof that you could combine Node.js + Chromium to build desktop apps with web technologies. Electron's direct ancestor.

**Monaco editor** — Created by Erich Gamma (co-author of *Design Patterns*, former Eclipse lead) at Microsoft Zurich, 2011. A browser-based code editor component. Became VS Code's editing brain. Still used today inside Azure DevOps and the TypeScript Playground.

### Generation 1 — Parents (living in the GitHub neighborhood)

**Electron ("Atom Shell")** — Created by Cheng Zhao at GitHub in 2013, originally as the runtime specifically for Atom. Combines Chromium (rendering) + Node.js (system access) into a cross-platform desktop framework. Renamed "Electron" in 2015. Now maintained by the OpenJS Foundation.

**Atom** — Conceived by Chris Wanstrath (GitHub co-founder) in 2008 as "Atomicity," built from 2011 onward with Nathan Sobo. The "hackable text editor" — fully customizable via HTML, CSS, and JavaScript. Public beta February 2014, open-sourced May 2014, version 1.0 June 2015. Discontinued December 15, 2022.

Electron and Atom are the **parents** — together they proved that a web-technology-based desktop editor could work at scale. Electron was literally extracted from Atom's guts and became its own project.

### Generation 2 — The Child

**Visual Studio Code** — Announced April 2015, open-sourced November 2015. VS Code is the child of both family lines: it runs on **Electron** (the Atom family's runtime) but uses **Monaco** (Microsoft's editor core) as its brain. Internally code-named "Project Ticino." It was a *failed browser editor* (Visual Studio Online, ~3,000 users) that pivoted to the desktop via Electron — a web app that became a desktop app.

Erich Gamma's key insight from Eclipse: keep the editor core lightweight, run everything else in separate processes. This made VS Code fast where Atom was slow, and VS Code overtook Atom by 2018.

### Generation 3 — Grandchildren (VS Code's children = forks)

All of these are **forks of VS Code** — they clone VS Code's codebase and layer AI capabilities on top. They inherit VS Code's extension system, keybindings, and settings. That makes them **children**, not siblings.

| Child | Vendor | Year | What it adds |
|---|---|---|---|
| **Cursor** | Anysphere | 2023 | Composer multi-file edits, Background Agents, inline diffs |
| **Windsurf** | Cognition (ex-Codeium) | 2024 | Cascade autonomous agent, SWE-grep code retrieval |
| **Antigravity** | Google | 2025 | Manager View for parallel agents, Browser Sub-Agent |
| **Trae** | ByteDance | 2025 | Builder mode, AI-first editing |
| **Kiro** | AWS | 2025 | Spec-driven development, structured agent workflows |
| **Void** | Community | 2024 | Privacy-first, local models (development paused early 2026) |
| **VS Codium** | Community | 2018 | Identical to VS Code but with telemetry removed (de-Microsofted) |

---

## VS Code's Siblings (NOT children)

These share the same parent (**Electron**) but are *not* forked from VS Code. They have their own independent codebases:

| Sibling | What it is |
|---|---|
| GitHub Desktop | Git GUI client |
| Slack | Team messaging |
| Discord | Community chat |
| Obsidian | Note-taking / knowledge base |
| Figma Desktop | Design tool |
| Microsoft Teams v1 | Video conferencing (v2 moved off Electron) |
| 1Password | Password manager |

These are all "Electron apps" — same runtime DNA, completely different applications.

---

## Atom's Other Heirs (not VS Code's children)

When Atom was discontinued in December 2022, two projects carried its legacy forward — but neither is a VS Code child:

**Zed** — Nathan Sobo (Atom's co-creator) called it "the spiritual successor to Atom." But Sobo rejected Electron entirely and rebuilt from scratch in Rust with GPU-accelerated rendering. Zed is Atom's heir in *philosophy*, not in code.

**Pulsar** — A direct community fork of Atom's codebase. Same Electron runtime, same extension system, maintained by volunteers. Pulsar is Atom's heir in *code*, not in direction.

---

## The Family Tree in One Diagram

```
node-webkit (NW.js)                    Monaco editor
Roger Wang, Intel, 2011                Erich Gamma, MS, 2011
        |                                      |
        | fork/rewrite                         |
        v                                      |
┌─── GitHub (neighborhood) ────┐               |
│                              │               |
│  Electron  +  Atom           │               |
│  (runtime)    (editor)       │               |
│  Cheng Zhao   Wanstrath/Sobo │               |
│                              │               |
└──────────────────────────────┘               |
        |                                      |
        | runtime body             editor brain|
        v                                      v
    ┌──────────────────────────────────────────────┐
    │           Visual Studio Code                 │
    │    Electron body + Monaco brain, 2015        │
    └──────────────────────────────────────────────┘
                        |
          ┌────────┬────┴────┬────────┬────────┐
          v        v         v        v        v
       Cursor  Windsurf Antigravity  Trae    Kiro
       (2023)   (2024)    (2025)   (2025)   (2025)

       All forks = all children of VS Code
```

---

## Why This Matters for PowerShell Developers

Understanding this tree helps you make practical decisions. When you pick an editor for PowerShell work, you're choosing a spot in this family tree. Cursor, Windsurf, and Antigravity all inherit VS Code's PowerShell extension, terminal integration, and settings — because they're children, not strangers. Your `settings.json`, your keybindings, your PowerShell profile integration — it all transfers because the DNA is the same.

Zed, on the other hand, is a different species entirely (Rust-native, no VS Code extensions). It's fast, but you're starting from scratch with PowerShell tooling.

---

## Quick Quiz for Students

1. Cursor is a ______ of VS Code. *(child — it's a fork)*
2. Slack is a ______ of VS Code. *(sibling — same Electron parent, not a fork)*
3. Zed is a ______ of Atom. *(spiritual successor — new codebase, same creator)*
4. Electron was originally called ______. *(Atom Shell)*
5. Who created node-webkit? *(Roger Wang, Intel)*
6. Who created Monaco editor? *(Erich Gamma, Microsoft)*
7. What two things does VS Code combine? *(Electron runtime + Monaco editor core)*
