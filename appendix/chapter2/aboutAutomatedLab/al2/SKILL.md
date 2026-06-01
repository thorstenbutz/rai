---
name: automatedlab-author
description: Author, review, or troubleshoot AutomatedLab (AL) PowerShell lab definition scripts that target Hyper-V, Azure, or VMware. Use this skill whenever the user mentions AutomatedLab, AL, lab-as-code, `New-LabDefinition`, `Add-LabMachineDefinition`, lab roles like `RootDC`/`FirstChildDC`/`CaRoot`/`SQLServer*`/`WindowsAdminCenter`, custom roles under `LabSources\CustomRoles`, or asks to spin up Active Directory / PKI / SQL / Exchange / SCCM / RDS labs in PowerShell. Trigger this skill even if the user just says "make me a lab with a DC and a SQL server" or pastes an existing AL script asking for review — the skill knows which roles exist, which combinations are illegal, and how the framework behaves differently on Azure (notably SQL deploying as a Managed Instance by default). Also use it for questions about AL's role enum (`[AutomatedLab.Roles]`), custom-role authoring patterns (`HostStart.ps1` / `<RoleName>.ps1` / `HostEnd.ps1`), and the differences between built-in roles and `Get-LabPostInstallationActivity -CustomRole`.
---

# AutomatedLab Author

Help the user write, review, or fix **AutomatedLab** (AL) PowerShell scripts. AL is a provisioning framework for Hyper-V, Azure, and VMware — the user describes a lab in PowerShell and AL builds it.

## When to apply this skill

Apply for any of these signals, even when the user does not explicitly say "AutomatedLab":

- Mention of AL, AutomatedLab, `automatedlab.org`, `Install-Module AutomatedLab`.
- Use of any AL cmdlet: `New-LabDefinition`, `Add-LabMachineDefinition`, `Add-LabDomainDefinition`, `Add-LabVirtualNetworkDefinition`, `Add-LabIsoImageDefinition`, `Set-LabInstallationCredential`, `Install-Lab`, `Show-LabDeploymentSummary`, `Invoke-LabCommand`, `Get-LabMachineRoleDefinition`, `Get-LabPostInstallationActivity`.
- Request to "build a lab", "spin up a domain", "create a PKI lab", "deploy SCCM in a lab", phrased in PowerShell terms.
- Any reference to AL roles such as `RootDC`, `FirstChildDC`, `DC`, `CaRoot`, `CaSubordinate`, `WebServer`, `SQLServer2019`, `SQLServer2022`, `Routing`, `WindowsAdminCenter`, `AzDevOps`.
- A pasted AL script the user wants reviewed or extended.

Do not apply this skill for unrelated lab tools (Vagrant, Terraform, Packer, Bicep) unless the user explicitly compares them with AL.

## Core mental model

1. **A lab is a PowerShell script**, typically saved as a `.ps1`, that:
   1. Creates a lab definition (`New-LabDefinition`).
   2. Defines virtual networks, domains, ISO images, credentials.
   3. Adds machines with `Add-LabMachineDefinition` — each one tagged with zero or more **roles**.
   4. Calls `Install-Lab` to actually build everything.
   5. Optionally runs `Show-LabDeploymentSummary` and post-install commands via `Invoke-LabCommand`.
2. **Roles** are values of the `[AutomatedLab.Roles]` `[Flags]` enum. Multiple roles can be combined: `-Roles RootDC, Routing`.
3. **Per-role customization** uses `Get-LabMachineRoleDefinition -Role <name> -Properties @{ ... }` instead of passing the bare role name.
4. **Custom roles** (out-of-band, not in the enum) live in `$labSources\CustomRoles\<RoleName>\` and are attached via `Get-LabPostInstallationActivity -CustomRole <RoleName>`.
5. **The same script targets Hyper-V or Azure** — the engine is selected in `New-LabDefinition -DefaultVirtualizationEngine HyperV|Azure|VMWare`. Most roles are engine-agnostic; the ones that aren't are listed in `references/azure-differences.md`.

## How to help the user

### Building a new lab from a description

When the user describes what they want (e.g. "a domain with a CA and a web server"):

1. **Pick the right roles**. Consult `references/role-catalog.md` for the full inventory and category.
2. **Validate role combinations**. Mutually exclusive roles must not be on the same machine — examples in `references/role-catalog.md` (e.g. `RootDC` ↔ `FirstChildDC`, multiple SQL major versions on one host).
3. **Choose the engine**. If the user mentions Azure, the cloud, a subscription, or a CSP, default to Azure. Otherwise default to Hyper-V. State the choice and why.
4. **Write the script** following the template in `references/script-template.md`. Always include:
   - `New-LabDefinition` with an explicit `-Name` and `-DefaultVirtualizationEngine`.
   - At least one `Add-LabVirtualNetworkDefinition` (for Hyper-V; for Azure AL creates the VNet automatically but it is good practice to be explicit).
   - `Set-LabInstallationCredential -Username Install -Password Somepass1` (or whatever the user prefers — flag weak defaults).
   - `Add-LabDomainDefinition` if any domain-joined machine is in the lab.
   - One `Add-LabMachineDefinition` per VM, with explicit `-OperatingSystem`, `-Roles`, `-Memory`, and (Hyper-V) `-IpAddress`.
   - `Install-Lab` and `Show-LabDeploymentSummary` at the end.
5. **Annotate the script** with comments explaining each role and any non-obvious choice. The user is often an instructor — clear prose pays off.
6. **Flag Azure caveats inline** when targeting Azure. The most important one — *SQL deploys as a Managed Instance by default* — is easy to miss. See `references/azure-differences.md`.

### Reviewing an existing AL script

When the user pastes a script:

1. Verify every role is in the current enum (`references/role-catalog.md`). If a role like `Exchange2013/2016/2019` is used as a built-in, point out that those have moved to **Custom Roles** (`Get-LabPostInstallationActivity -CustomRole Exchange2019`).
2. Check engine-specific issues — see `references/azure-differences.md`.
3. Check the OS string — `Get-LabAvailableOperatingSystem` is the source of truth at runtime; common typos: `Windows Server 2022 Datacenter` vs. `Windows Server 2022 Datacenter (Desktop Experience)`.
4. Look for missing `Set-LabInstallationCredential`, missing ISO definitions for product roles (SQL/SharePoint/Exchange), and missing `-IpAddress` on Hyper-V networks where AL would otherwise auto-pick.
5. Suggest moving anything not covered by built-in roles into a **custom role** rather than ad-hoc `Invoke-LabCommand` blocks — the custom-role pattern is reusable and works offline.

### Authoring a custom role

If the user wants something that no built-in role covers, use the pattern in `references/custom-roles.md`. Always create the three-file scaffold (`HostStart.ps1`, `<RoleName>.ps1`, `HostEnd.ps1`) even when only one is strictly needed — keeps the role parameter validation working consistently and makes the role easier to evolve.

## Output style

- Always output a complete, runnable `.ps1`. Do not output skeletal fragments unless the user explicitly asks for one.
- Use `$PSDefaultParameterValues` for repeated parameters across many `Add-LabMachineDefinition` calls — this is the idiomatic AL style.
- Comment generously, especially around role choices and Azure caveats.
- Suggest a sensible filename (e.g. `Lab-PKI-TwoTier.ps1`).
- After the script, state the prerequisites the user needs on the host (ISO files in `$labSources\ISOs`, Hyper-V or `Connect-AzAccount` for Azure, AL module installed via `Install-Module AutomatedLab`).
- Do **not** invent role names. If unsure, point at `[enum]::GetValues([AutomatedLab.Roles])` or the catalog reference.

## Reference files

Read the relevant reference file before answering — they encode hard-won details that change between AL versions:

- `references/role-catalog.md` — complete list of built-in roles, mutual-exclusion rules, owning module and `Install-Lab*` cmdlet.
- `references/azure-differences.md` — every place AL behaves differently on Azure vs. Hyper-V, with the concrete role properties that are affected.
- `references/custom-roles.md` — anatomy of a custom role, the three-file pattern, parameter splatting, discovery cmdlets, and the list of custom roles AL ships with.
- `references/script-template.md` — annotated boilerplate for a typical AL lab definition, both Hyper-V and Azure variants.

## A small reminder about scope

AutomatedLab is a **lab** framework — not for production. Mention this when a user appears to be planning production use. Defaults like `Somepass1` and disabled UAC make labs convenient and production-unsafe.
