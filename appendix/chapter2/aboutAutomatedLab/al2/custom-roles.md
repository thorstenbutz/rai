# AutomatedLab Custom Roles

The custom-role mechanism is AL's official extension point for products not covered by the built-in `[AutomatedLab.Roles]` enum. Use it whenever a script would otherwise rely on long sequences of `Invoke-LabCommand` and `Install-LabSoftwarePackage` calls — packaging the same logic as a custom role makes it reusable, parameterized, and offline-friendly.

## Folder layout

A custom role is a folder under `$labSources\CustomRoles\<RoleName>`. The folder name *is* the role name. Up to three scripts make up the contract:

```
$labSources\CustomRoles\MyExchange\
├── HostStart.ps1          # runs on the lab host BEFORE the VM is touched
├── MyExchange.ps1         # runs INSIDE the VM after OS install
└── HostEnd.ps1            # runs on the lab host AFTER MyExchange.ps1 finishes
```

| File | Where | When | Typical use |
|---|---|---|---|
| `HostStart.ps1` | Lab host | Before VM is provisioned | Download installers/binaries to a host with internet access for offline scenarios; create files for the VM script to consume. |
| `<RoleName>.ps1` | Target VM (over PSRemoting) | After OS install | The actual product install. Folder is copied to the VM, so it can call sibling scripts via `& $PSScriptRoot\Install.ps1`. |
| `HostEnd.ps1` | Lab host | After VM script finishes | Post-install host-side actions, cleanup, summary writing. |

All three files are optional — a minimal custom role can be just `<RoleName>.ps1`, or just `HostStart.ps1` (e.g. if the role only sets something up on the host and never touches the VM, like the bundled `MDT` role).

## Parameter contract

`Get-LabPostInstallationActivity -CustomRole <RoleName> -Properties @{ ... }` validates the hashtable against the `param()` blocks of all three scripts:

- Mandatory parameters declared in any of the three scripts must be present in `Properties`.
- Extra hashtable keys not declared in any script are an error.
- The hashtable is filtered per-script and splatted into each.

This is why the `param()` blocks of the three scripts must be kept in sync with the documented properties of the role.

Example skeleton:

```powershell
# MyExchange.ps1 (runs on the VM)
param(
    [Parameter(Mandatory)]
    [string]$OrganizationName,

    [string]$Edition = 'Standard'
)

Write-Host "Installing Exchange ($Edition) for organization $OrganizationName"
& "$PSScriptRoot\PrepareSchema.ps1" -OrganizationName $OrganizationName
& "$PSScriptRoot\InstallBinaries.ps1" -Edition $Edition
```

```powershell
# HostStart.ps1 (runs on the host)
param(
    [Parameter(Mandatory)]
    [string]$OrganizationName,

    [string]$Edition = 'Standard'
)

# Download Exchange CU if not already on the host
$cuPath = "$labSources\SoftwarePackages\ExchangeCU.iso"
if (-not (Test-Path $cuPath)) {
    Get-LabInternetFile -Uri 'https://example.com/exchange-cu.iso' -Path $cuPath
}
```

## Wiring it into a lab script

```powershell
$role = Get-LabPostInstallationActivity -CustomRole MyExchange -Properties @{
    OrganizationName = 'Contoso'
    Edition          = 'Enterprise'
}

Add-LabMachineDefinition -Name EX01 -Memory 12GB -DomainName contoso.com `
    -PostInstallationActivity $role
```

Notice that custom roles are passed via `-PostInstallationActivity`, *not* `-Roles`. They are technically a post-install activity that AL knows how to discover by name.

## Discovery cmdlets

```powershell
# List all available custom roles
Get-LabSnippet -Type CustomRole

# Show parameters of one
Get-LabSnippet -Type CustomRole -Name Exchange* -Syntax
```

Tab completion on `Get-LabPostInstallationActivity -CustomRole <Tab>` also works once `$labSources\CustomRoles` is populated.

## Custom roles AL ships with

Located under `$labSources\CustomRoles` after install:

- `DemoCustomRole` — minimal example showing the full three-script pattern with parameters.
- `MDT` — Microsoft Deployment Toolkit server. Host-side only (no `MDT.ps1`).
- `ProGet5` — Inedo ProGet (private NuGet/Chocolatey gallery). Host-side only.
- `Exchange2013` / `Exchange2016` / `Exchange2019` — Exchange Server. Was a built-in role until ~AL 5.20 and was migrated here when the maintenance burden of keeping Exchange up to date in the core enum became too high.

## Best-practice checklist when authoring a custom role

1. **Always create the three-file scaffold**, even if some files are nearly empty. Future-you will thank you when adding parameters.
2. **Declare a `param()` block in every script** — even an empty one — so the parameter contract is explicit.
3. **Idempotency** — a custom role might be re-run after a snapshot restore. `Test-Path`, `Get-Service`, `Get-ItemProperty` checks before installing avoid duplicate work and broken state.
4. **Offline first** — pull all binaries via `HostStart.ps1` so the VM doesn't need internet. AL labs are often air-gapped.
5. **Use `Write-Host` / `Write-ScreenInfo` for progress** — these surface in the AL deployment summary nicely.
6. **Don't reinvent role logic that already exists** — if the user just needs IIS, prefer the built-in `WebServer` role; reserve custom roles for products without coverage.
7. **A successful custom role is a candidate for graduation** — if the role is mature and useful to the wider community, a PR to AutomatedLab can promote it to a built-in role. The reverse migration (built-in → custom) also happens, as Exchange demonstrates.
