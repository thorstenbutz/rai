# Lab 3: A SKILL for AutomatedLab

> [!NOTE]
> **This lab is primarily intended as homework.** It will likely not fit into the 90-minute slot — treat it as a 30–60 minute take-home exercise. Everything you need is in this repository, and the payoff (an Agent that auto-invokes *your* workflow) is worth the evening.

## Prerequisites

You should use an *aigentic IDE* in this lab — VS Code + GitHub Copilot, Cursor,
Windsurf, Antigravity, or whatever you prefer.

We assume you have already cloned the workshop repository. Open the local copy
in your aigentic IDE and navigate to the **`lab3`** folder.

You will reuse the artifact you produced in **Lab 2, Step 4**: the extracted
`CreateCA.ps1` script (a Certificate Authority install lifted out of
AutomatedLab). If you did not finish Lab 2, grab any AutomatedLab workflow
script you have — the technique is identical.

> [!IMPORTANT]
> **Required flow — this lab depends on Lab 2, Step 4.** Lab 3 wraps the
> `CreateCA.ps1` artifact you extracted in **Lab 2, Step 4**; that step is the
> input to this whole exercise. The dependency surfaces again in **Step 4**
> (the Skill body points at that script) and **Step 7**. If you skipped Lab 2,
> Step 4, do it first — or substitute any AutomatedLab workflow script before
> you continue.

---

## The goal

In Lab 2 you used an Agent to *extract* a focused capability from AutomatedLab.
A script is a one-off. In Lab 3 you turn that one-off into a **Skill** — an
on-demand `SKILL.md` the Agent loads **by its description alone**, without you
ever naming it.

> [!IMPORTANT]
> **Success is not "the steps run."** Success is the moment the Agent *chooses*
> your Skill from its description when you only stated an intent — e.g. you type
> *"add a certificate authority to my lab VM"* and the Agent loads your Skill
> unprompted. That is when the workflow becomes yours.

Use the shipped exemplar as scaffolding, not a template to copy blindly:
[`appendix/chapter2/aboutAutomatedLab/al2/SKILL.md`](../../appendix/chapter2/aboutAutomatedLab/al2/SKILL.md).

---

## Step 1: Decide the one workflow

A good Skill does **one** thing well. Pick a single AutomatedLab workflow to
package. The recommended choice ties Lab 3 back to Lab 2:

- [ ] **Recommended:** *Deploy a Certificate Authority on an existing VM* —
      wrap your `CreateCA.ps1` from Lab 2.
- [ ] *Alternative:* any AL workflow you know well (promote a domain controller,
      add a web server, join a machine to a domain).

Write one sentence describing what the Skill does and who would trigger it. You
will reuse that sentence in Step 3.

---

## Step 2: Scaffold the Skill

A Skill is a folder containing a `SKILL.md` plus any reference files it points
to. Create the scaffold inside the `lab3` folder.

- [ ] Create a folder, e.g. `automatedlab-ca/`.
- [ ] Add an empty `SKILL.md` with YAML front matter and the two mandatory keys:

```markdown
---
name: automatedlab-ca
description: <you will write this in Step 3 — it is the most important line>
---

# Deploy a Certificate Authority with AutomatedLab

<the body goes here — Step 4>
```

- [ ] Copy your `CreateCA.ps1` from Lab 2 into the folder (or a `references/`
      subfolder). The Skill will point at it instead of inlining the whole
      script.

> [!TIP]
> Ask your Agent for help: *"Scaffold a SKILL.md for an AutomatedLab CA
> workflow following the structure of
> `appendix/chapter2/aboutAutomatedLab/al2/SKILL.md`."* Reviewing what it produces is
> part of the lesson.

---

## Step 3: Write the description (the trigger)

The `description` is where ~90% of a Skill's quality lives. It is the **trigger**
the Agent matches against the user's intent. A thin description means a Skill
that never fires.

- [ ] Pack the description with phrases a user would actually type — *"install
      CA"*, *"deploy certificate authority"*, *"add ADCS to a lab VM"*, *"PKI in
      a lab"*.
- [ ] Name the concrete cmdlets and role names that signal this workflow
      (`CaRoot`, `CaSubordinate`, `Install-LabCA`, `Get-LabIssuingCA`).
- [ ] State explicitly when **not** to use it, so the Agent does not over-trigger.

---

## Step 4: Write a lean body (progressive disclosure)

Remember the Lab 1 lesson: every line the Agent loads is rented
Context Window. Keep the **body short** and push detail into reference files.

- [ ] In `SKILL.md`, write only: *when to apply*, the *core steps*, and the
      *output style*.
- [ ] Move the long detail (the full `CreateCA.ps1`, role parameters, Azure
      caveats) into a reference file the body links to — e.g.
      `references/create-ca.ps1` and `references/notes.md`.
- [ ] Point the body at your Lab 2 script so the Skill reuses real, tested code:

```markdown
## Steps
1. Confirm the target VM exists and is reachable.
2. Run the CA install — see `references/create-ca.ps1`.
3. Verify with `Get-LabIssuingCA`.

For role properties and Azure differences, read `references/notes.md`.
```

> [!NOTE]
> *Point, don't dump.* A bloated Skill body is paid for on every load. This is
> the same cost discipline from Lab 1 showing up in Skill design.

---

## Step 5: Invoke by intent only (the real test)

This is the experiment that proves the Skill works.

- [ ] Make sure your aigentic IDE can see the Skill (drop the folder where your
      tool discovers Skills, or open it in the workspace).
- [ ] Open a **fresh** chat so no context leaks from your authoring session.
- [ ] State only an **intent** — never the Skill's name:
      *"I need a certificate authority on `fra-sv1` in my lab."*
- [ ] Watch whether the Agent **loads your Skill on its own**.

- [ ] ✅ It fired → success. Note which phrase triggered it.
- [ ] ❌ It did not → go to Step 6.

---

## Step 6: Iterate — you are debugging a description

If the Skill did not fire, you are not debugging code — you are debugging the
description. Two or three rounds usually does it.

- [ ] Add the exact phrasing you used in Step 5 to the `description` triggers.
- [ ] Remove ambiguity that might match a *different* Skill.
- [ ] Trim the body if it grew — shorter bodies load more reliably.
- [ ] Re-run Step 5 in a fresh chat. Repeat until it fires from intent alone.

---

## Step 7: Stretch goals *(if time permits!)*

- [ ] Add a second, differently-worded trigger phrase and watch selection
      improve.
- [ ] Point the Skill's references at the *actual* `CreateCA.ps1` you extracted
      in Lab 2 — closing the loop across all three labs.
- [ ] Author a **second** Skill for a different AL workflow and confirm the Agent
      picks the *right one* from two competing descriptions.
- [ ] Ask the Agent to critique your own Skill: *"Review this SKILL.md — is the
      description specific enough to trigger reliably without over-triggering?"*

---

## Verification

You are done when **all** of these are true:

- [ ] The Agent loads your Skill from a fresh chat using **intent only**.
- [ ] The `SKILL.md` body is lean; detail lives in reference files.
- [ ] The Skill reuses your Lab 2 `CreateCA.ps1` rather than re-deriving it.
- [ ] You can explain *why* a given phrase triggers the Skill.

---

<details>
<summary>💡 Hint: example prompts</summary>

- Scaffold a `SKILL.md` for an AutomatedLab CA workflow, following the structure
  of `appendix/chapter2/aboutAutomatedLab/al2/SKILL.md`. Keep the body short and move
  detail into a `references/` folder.
- Here is my `CreateCA.ps1` from Lab 2. Write a `description` for a Skill that
  wraps it, packed with the phrases a user would type to ask for a certificate
  authority in a lab.
- Review this `SKILL.md`: is the description specific enough to auto-trigger on
  intent without over-triggering on unrelated requests?
- I asked for "a certificate authority on `fra-sv1`" and the Skill did not load.
  What triggers should I add to the description?

</details>

---

## Further reading

Want to take the topic further on your own? Start here.

### Authoring Skills

- [Anthropic — Agent Skills (engineering blog)](https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills)
  — the canonical write-up of *why* Skills exist and the progressive-disclosure
  philosophy behind them.
- [Anthropic — Agent Skills documentation](https://docs.claude.com/en/docs/agents-and-tools/agent-skills/overview)
  — the `SKILL.md` format, front-matter fields, and bundled resources.
- [VS Code — Customize Copilot (instructions, prompts, modes)](https://code.visualstudio.com/docs/copilot/copilot-customization)
  — how an aigentic IDE discovers and applies Skills, instructions, and custom
  chat modes.
- [GitHub Copilot — about customizing responses](https://docs.github.com/en/copilot/customizing-copilot)
  — the Copilot-specific view of the same mechanisms.

### The exemplar in this repository

- [`appendix/chapter2/aboutAutomatedLab/al2/SKILL.md`](../../appendix/chapter2/aboutAutomatedLab/al2/SKILL.md)
  — a reference-grade, multi-file Skill. Study its `description` (dense with
  triggers) and how the body *points* at `references/*.md` instead of inlining
  detail.

### AutomatedLab (the workflow you are wrapping)

- [AutomatedLab documentation](https://automatedlab.org/) — the official site.
- [AutomatedLab on GitHub](https://github.com/AutomatedLab/AutomatedLab) — source
  code; the same repository you mined in Lab 2.
- [Certificate Authority roles (`CaRoot` / `CaSubordinate`)](https://automatedlab.org/en/latest/Wiki/Roles/certificateauthority/)
  — the built-in CA roles your extracted `CreateCA.ps1` is derived from.

### Background concepts

- [Progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/)
  — the UX principle behind a lean Skill body: reveal detail only on demand.
- [Prompt engineering overview (Anthropic)](https://docs.claude.com/en/docs/build-with-claude/prompt-engineering/overview)
  — writing the kind of precise, trigger-rich language a good `description` needs.

> [!TIP]
> The fastest way to learn Skill design is to read three or four well-written
> `SKILL.md` files and notice what their descriptions have in common. Treat the
> AL2 exemplar above as your first sample.
