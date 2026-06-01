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
        | fork/rewrite                          |
        v                                      |
┌─── GitHub (neighborhood) ────┐               |
│                              │               |
│  Electron  +  Atom           │               |
│  (runtime)    (editor)       │               |
│  Cheng Zhao   Wanstrath/Sobo │               |
│                              │               |
└──────────────────────────────┘               |
        |                                      |
        | runtime body              editor brain|
        v                                      v
    ┌──────────────────────────────────────────────┐
    │           Visual Studio Code                  │
    │    Electron body + Monaco brain, 2015         │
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

---

## References

### Atom — Origin & History

1. **Atom 1.0 Blog Post** (June 25, 2015). "Atom started as a side project of GitHub founder @defunkt (Chris Wanstrath) way back in mid 2008… He called it Atomicity." Official Atom blog, primary source for the Atomicity → Atom → 1.0 timeline.
   https://atom-editor.cc/blog/2015/06/25/atom-1-0

2. **Wikipedia: Atom (text editor)**. Comprehensive overview covering development history, open-source release (May 2014), Facebook's Nuclide project, Microsoft acquisition concerns, and the December 15, 2022 end-of-life announcement.
   https://en.wikipedia.org/wiki/Atom_(text_editor)

3. **The Story of Atom with Nathan Sobo** — Changelog Podcast #241. First-person account by Nathan Sobo of pitching Chris Wanstrath at GitHub's Million User Party, joining GitHub in December 2011, and the early development of Atom alongside Cory Johnson.
   https://changelog.com/podcast/241

4. **GitHub: Sunsetting Atom** (June 8, 2022). Official GitHub announcement of Atom's end-of-life, citing the decision to "prioritize technologies that enable the future of software development" (VS Code and GitHub Codespaces).
   https://github.blog/2022-06-08-sunsetting-atom/

5. **FENQ: GitHub officially announced to "scrap" the Atom editor**. Coverage of the Atom shutdown including Nat Friedman's 2018 assurances about Atom's future, Stack Overflow developer survey usage data (12.5% in 2016, 20% of web devs in 2017), and the stagnation following the Microsoft acquisition.
   https://fenq.com/github-officially-announced-to-scrap-the-atom-editor-and-the-founding-team-was-unwilling-to-say-that-it-was-rewriting-it-in-rust/

### Chris Wanstrath — Atom's Creator

6. **Wikipedia: Chris Wanstrath**. Biography of GitHub's co-founder, covering his self-taught programming background, CNET work with P.J. Hyett, and creation of Atom, Electron, Mustache, Resque, and pjax.
   https://en.wikipedia.org/wiki/Chris_Wanstrath

7. **Computer History Museum: Chris Wanstrath Profile**. Describes Wanstrath as "the inventor of the Electron development platform, the Atom text editor, and dozens of open-source projects." Also covers GitHub's growth to $300M revenue and 30M users by 2018.
   https://computerhistory.org/profile/chris-wanstrath-2/

8. **GitHub: @defunkt**. Wanstrath's GitHub profile, showing the archived atom/atom repository (61k stars), resque, hub, mustache, and other projects.
   https://github.com/defunkt

### Electron — From Atom Shell to Universal Framework

9. **Wikipedia: Electron (software framework)**. Covers Electron's history, architecture (Chromium + Node.js), rename from Atom Shell, and adoption by Slack, Discord, VS Code, and hundreds of other applications. Notes the OpenJS Foundation maintenance.
   https://en.wikipedia.org/wiki/Electron_(software_framework)

10. **10 Years of Electron** — Official Electron Blog (March 13, 2023). Retrospective covering Atom Shell's creation as an alternative to node-webkit and CEF, the rename to Electron, v1.0 in 2016, and the growth to millions of weekly npm downloads.
    https://www.electronjs.org/blog/10-years-of-electron

11. **Brainhub: What Is ElectronJS** (updated 2026). Details the creation by Cheng Zhao at GitHub, the January 2013 search for a cross-platform tool, the July 15, 2013 founding date, and the Node.js + Chromium architecture.
    https://brainhub.eu/library/what-is-electron-js

12. **Grokipedia: Electron (software framework)**. Detailed history noting the first commit on March 13, 2013, internal version 0.1.0 in July 2013, and Cheng Zhao's recruitment during an internship. Covers the fork-from-NW.js debate.
    https://grokipedia.com/page/Electron_(software_framework)

13. **SmallDiffs: What Happened to Lightweight Desktop Apps?** (January 2025). History of Electron's rise from Atom Shell in 2013, the 1.0 release in 2016, early adopters (Slack, GitKraken), and the Tauri alternative.
    https://smalldiffs.gmfoster.com/p/what-happened-to-lightweight-desktop

14. **DESOSA 2018: Electron Architecture Study** — Delft University. Academic analysis noting "Electron started as a fork of NW.js for building GitHub's Atom editor," identifying Cheng Zhao as the primary developer and single point of failure, and documenting the source code structure.
    https://delftswa.gitbooks.io/desosa2018/content/electron/chapter.html

### node-webkit / NW.js — Electron's Ancestor

15. **Roger Wang: Statement on the history of node-webkit project**. Primary source from node-webkit's creator addressing the disputed relationship with Electron, noting that "the Node integration with Chromium was done before Cheng joined the project" and that Intel copyright notices were removed in Electron.
    https://groups.google.com/g/nwjs-general/c/LIrC7zHtQdo

16. **Roger Wang — LinkedIn Profile**. Self-described as "The creator of node-webkit and NW.js project," noting the Bossie Award 2014 and recognition as an Outstanding Open Source Leader by China OSS Promotion Union.
    https://www.linkedin.com/in/rogerwang99/

17. **Smashing Magazine: Beyond The Browser — From Web Apps To Desktop Apps** (March 2017). Detailed history of node-webkit's creation in Shanghai 2011, Cheng Zhao joining as an intern, and the fork/rewrite debate. Covers the API similarities between NW.js and early Electron.
    https://www.smashingmagazine.com/2017/03/beyond-browser-web-desktop-apps/

18. **Paul Jensen: Building Cross-Platform Desktop Applications with Electron and NW.js** (Medium, 2016). Confirms NW.js was created at Intel's Open Source Technology Center, combining Node.js with Chromium's WebKit engine.
    https://medium.com/@paulbjensen/building-cross-platform-desktop-applications-with-electron-and-nw-js-e1fc93ae3bff

### Ace Editor & Bespin — The Web Editor Roots

19. **Wikipedia: Ace (editor)**. History of the Ajax.org Cloud9 Editor, its origin as the successor to Mozilla Skywriter/Bespin, and the 2010 merge at JSConf.eu Berlin. Ace was integrated into github.com in August 2011, directly triggering Wanstrath's revival of Atomicity.
    https://en.wikipedia.org/wiki/Ace_(editor)

20. **Ace Official Site** (ace.c9.io). Project homepage documenting Ace's role as the primary editor for Cloud9 IDE and successor to Mozilla Skywriter/Bespin.
    https://ace.c9.io/

21. **Replit Blog: Comparing Code Editors — Ace, CodeMirror and Monaco** (2025 update). First-person account of using all three editors in production since 2011, including the transition from Ace to Monaco and eventually CodeMirror 6.
    https://blog.replit.com/code-editors

### Monaco Editor & VS Code — Origin & History

22. **The Register: Project Ticino — Erich Gamma on VS Code past, present, and future** (January 28, 2021). Primary source. Gamma describes Monaco's ~3,000 monthly users, the 2014 pivot from browser to desktop via Electron (code-named "Ticino"), the decision to embrace open source, and the introduction of LSP in 2016.
    https://www.theregister.com/2021/01/28/erich_gamma_on_vs_code/

23. **Wikipedia: Erich Gamma**. Biography of the Gang of Four co-author, JUnit co-creator (with Kent Beck), Eclipse JDT lead, and leader of the Monaco/VS Code lab in Zürich since 2011.
    https://en.wikipedia.org/wiki/Erich_Gamma

24. **Wikipedia: Visual Studio Code**. Covers the open-source release (November 18, 2015, MIT License), the Monaco editor component shared with Azure DevOps, and the Electron/Blink foundation.
    https://en.wikipedia.org/wiki/Visual_Studio_Code

25. **VS Code Blog: VS Code Day** (April 13, 2023). Official Microsoft account of the Monaco → Monaco Workbench → Visual Studio Online → VS Code progression, with screenshots of the early Monaco Workbench running in Internet Explorer 11.
    https://code.visualstudio.com/blogs/2023/04/13/vscode-day

26. **Hanselminutes Podcast #886: The Story of Visual Studio Code with Erich Gamma and Kai Maetzel**. Interview covering the origin story, design philosophy (lightweight, extensible), culture and architecture decisions, and future direction.
    https://hanselminutes.com/886/the-story-of-visual-studio-code-with-erich-gamma-and-kai-maetzel

27. **VSCode-ApiDemos: What is VSCode**. Details Gamma's experience with Eclipse's bloat problem, the decision to keep Monaco's core lightweight with resource-heavy features in separate processes, and the 2015 port to the desktop.
    https://apidemos.com/vscode/vscode-tutorials/what-is-vscode.html

28. **TU Munich: Study of Visual Studio Code** (2020). Academic paper covering VS Code's architecture, team structure (36 members, led by Chris Dias, Erich Gamma, and Kai Maetzel), and the relationship between VS Code, Monaco, Atom, and Electron.
    https://www21.in.tum.de/teaching/osp/WS20/assets/pr-plainer-vscode.pdf

### VS Code Forks — The Grandchildren

29. **Visual Studio Magazine: What a Difference a VS Code Fork Makes — Antigravity, Cursor and Windsurf Compared** (January 2026). Hands-on comparison confirming all three are VS Code forks with distinct AI philosophies: Cursor (speed/polish), Windsurf (runtime assumptions), Antigravity (planning artifacts).
    https://visualstudiomagazine.com/articles/2026/01/26/what-a-difference-a-vs-code-fork-makes-antigravity-cursor-and-windsurf-compared.aspx

30. **DigitalApplied: Cursor vs Windsurf vs Antigravity AI IDE Comparison** (January 2026). Confirms "All VS Code Forks: All three are VS Code forks, meaning your extensions and settings transfer seamlessly." Includes SWE-bench scores and pricing comparison.
    https://www.digitalapplied.com/blog/cursor-vs-windsurf-vs-google-antigravity-ai-ide-comparison-2026

31. **DevToolReviews: VS Code vs Cursor vs Windsurf vs Zed (2026)**. Six-week production benchmarks. Confirms Cursor and Windsurf are Electron-based VS Code forks; Zed is native Rust, not a fork. Includes startup time, memory, and AI capability comparisons.
    https://www.devtoolreviews.com/reviews/cursor-vs-windsurf-vs-zed

32. **Devgent: The Ultimate AI Code Editor Comparison (2026)**. Covers all six major AI editors (VS Code, Cursor, Zed, Windsurf, Antigravity, Kiro) using a hands-on PREP framework. Confirms Antigravity requires a Google AI subscription post-preview.
    https://devgent.org/en/ai-code-editor-comparison-cursor-zed-windsurf-antigravity-kiro-developer-guide/

33. **Codecademy: Agentic IDE Comparison — Cursor vs Windsurf vs Antigravity**. Educational overview confirming "Antigravity is a VS Code fork" and comparing agentic capabilities across all three.
    https://www.codecademy.com/article/agentic-ide-comparison-cursor-vs-windsurf-vs-antigravity

34. **Morph: Cursor Alternatives (2026)**. Notes "Only Windsurf and Cursor require their own VS Code forks" and covers Void (paused), Kiro, and the broader landscape including Trae (ByteDance).
    https://www.morphllm.com/comparisons/cursor-alternatives

35. **Cyberwarzone: VSCode Fork Extension Attack** (January 2026). Security analysis of the OpenVSX namespace vulnerability affecting all VS Code forks (Cursor, Windsurf, Google Antigravity, Trae). Confirms all use OpenVSX instead of Microsoft's marketplace.
    https://cyberwarzone.com/2026/01/06/vscode-fork-extension-attack-hijacked-recommendations/

### Zed & Pulsar — Atom's Other Heirs

36. **Zed Industries: Zed Editor**. Nathan Sobo's Rust-native editor, described as the "spiritual successor" to Atom. Uses its own GPU-accelerated rendering engine and the Agent Client Protocol (ACP) for external AI agents.
    https://zed.dev/

37. **Pulsar Editor**. Community fork of Atom that continues development on the original Electron-based codebase after GitHub's December 2022 shutdown.
    https://pulsar-edit.dev/

### Microsoft Acquisition of GitHub

38. **Microsoft News: Microsoft to acquire GitHub for $7.5 billion** (June 4, 2018). Official announcement of the all-stock acquisition, noting GitHub's 28 million developers at the time.
    https://news.microsoft.com/2018/06/04/microsoft-to-acquire-github-for-7-5-billion/

### Supplementary — Broader Context

39. **FoundersToday: How Chris Wanstrath turned GitHub into a global Collaboration Platform**. Leadership profile covering the self-taught programmer's journey from Cincinnati to San Francisco, the 2008 founding with P.J. Hyett and Tom Preston-Werner, and the developer-first philosophy behind Atom and GitHub.
    https://www.founderstoday.news/the-story-about-chris-wanstrath/

40. **Brais Moure (Threads/X, November 2025)**. Developer commentary: "VS Code, Cursor, Windsurf, Google Antigravity, Trae, Kiro, Void, Zed… I love living through the Fork IDE wars. We're aware that it's impossible for all of them to survive… right?"
    https://www.threads.com/@mouredev/post/DRcYtBKihHg

---

*References verified April 2026. URLs may change; search by title if a link breaks.*
