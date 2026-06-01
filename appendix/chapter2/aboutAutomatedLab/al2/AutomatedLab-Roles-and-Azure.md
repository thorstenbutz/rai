# AutomatedLab — Roles, Custom Roles, and the Azure Reality

*A reference document for IT instructors and PowerShell professionals.*

---

## 1. About AutomatedLab

AutomatedLab (AL) is an open-source PowerShell framework for spinning up complex Windows/Linux lab environments — from a single VM to multi-forest, multi-product topologies — on **Hyper-V**, **Azure**, or **VMware**. The promise is simple: *describe the lab in PowerShell, get a running lab*. Active Directory, PKI, SQL, SCCM, RDS, ADFS and many other roles are deployed automatically, with no manual GUI work and with PSRemoting/CredSSP plumbing taken care of.

### Roots

AL grew out of Microsoft Premier Field Engineering work in Germany around 2013 — engineers needed disposable, reproducible labs to reproduce customer issues. The repository was opened on GitHub in 2016 (under the MIT license) and has been continuously developed since, with a steady release cadence on the PowerShell Gallery. The original target was Hyper-V; Azure support was layered on later through a worker abstraction (the `LW*` cmdlets), and Linux/macOS hosts are supported when targeting Azure.

### The two main authors

Both authors are German PowerShell veterans, deeply involved in the international PowerShell community (PSConfEU, DSC Community, PowerShell.org Podcast).

| | |
|---|---|
| <img src="https://sessionize.com/image/d861-400o400o2-68-e824-4772-b796-2a30ff3bd593.e6ed3555-1d59-4c21-bba4-fd650c4a4e41.jpg" alt="Raimund Andree" width="160"> | **[Raimund Andrée](https://sessionize.com/raimund-andree)** — Premier Field Engineer at Microsoft Germany. PowerShell since 2008. Original author of AutomatedLab and `NTFSSecurity`; long-time evangelist for DSC and the Microsoft *Release Pipeline Model*. GitHub: [@raandree](https://github.com/raandree). |
| <img src="https://sessionize.com/image/35bc-400o400o2-9fUjZ4LsYX7XD3G35vWCP2.png" alt="Jan-Hendrik Peters" width="160"> | **[Jan-Hendrik Peters](https://sessionize.com/jhp/)** — Cloud Engineer at SWK AG, based in Krefeld, Germany. Formerly Microsoft Premier Field Engineer / Cloud Solution Architect. Co-maintainer of AutomatedLab, regular PSConfEU speaker with talks like *AutomatedLab — Basics*, *AutomatedLab — Expert*, and the inevitable *BrauerShell — Brewing beer with PowerShell and Azure IoT*. Author of *PowerShell Core 6.2 Cookbook*. GitHub: [@nyanhp](https://github.com/nyanhp). |

Authoritative source for the framework: <https://github.com/AutomatedLab/AutomatedLab> · Docs: <https://automatedlab.org/en/latest/>.

---

## 2. How roles work in source

A *role* is a tag attached to a VM definition that triggers an installation routine after the OS is up. In code, the role list is a C# **`[Flags]` enum `AutomatedLab.Roles`** compiled into the AL .NET DLL. Because it is a flags enum, multiple roles can be combined bitwise (`-Roles RootDC, Routing`).

The framework is split into a number of nested PowerShell modules, each owning a category of roles:

```
AutomatedLab.psd1
├─ AutomatedLabADDS.psm1      (RootDC, FirstChildDC, DC, ADDS)
├─ AutomatedLabADCS.psm1      (CaRoot, CaSubordinate)
├─ AutomatedLabADFS.psm1      (ADFS, ADFSWAP, ADFSProxy)
├─ AutomatedLabSQL.psm1       (SQLServer2008…SQLServer2025)
├─ AutomatedLabSharePoint.psm1
├─ AutomatedLabFailover.psm1  (FailoverStorage, FailoverNode)
├─ AutomatedLabHyperV.psm1
├─ AutomatedLabRouting.psm1   (Routing, DHCP plumbing)
├─ AutomatedLabTfs.psm1       (Tfs2015..Tfs2018, TfsBuildWorker, AzDevOps)
├─ AutomatedLabWac.psm1       (WindowsAdminCenter)
├─ AutomatedLabAzure.psm1     (Azure provisioning)
├─ AutomatedLabHybrid.psm1    (HyperV ↔ Azure connections)
└─ AutomatedLabWorker / LW*   (per-engine VM provisioning: LWHyperV, LWAzure, LWVMWare)
```

Each role's install logic typically lives in an `Install-Lab*` cmdlet (`Install-LabRootDcs`, `Install-LabSqlServers`, `Install-LabAdfs`, `Install-LabConfigurationManager`, …) that runs over PSRemoting/CredSSP. The hypervisor-specific work (creating the VM, attaching disks, networking) is isolated in the **Worker** layer (`LW`-prefixed cmdlets). This is why the same role definition deploys to Hyper-V or Azure transparently — *most of the time*. Section 4 lists the cases where it does not.

The complete enum can be inspected at runtime:

```powershell
[enum]::GetValues([AutomatedLab.Roles])
```

---

## 3. Role inventory

The table below combines the published role list (<https://automatedlab.org/en/latest/Wiki/Roles/roles/>) with the implementation module and the Azure-specific behavior observed in the AL source and docs.

| Role | Category | Implementation module / cmdlet | Hyper-V | Azure behavior / caveat |
|---|---|---|---|---|
| `RootDC` | AD DS | `AutomatedLabADDS` / `Install-LabRootDcs` | ✅ | ✅ Same — IaaS VM, dcpromo over remoting |
| `FirstChildDC` | AD DS | `AutomatedLabADDS` / `Install-LabFirstChildDcs` | ✅ | ✅ Same |
| `DC` | AD DS | `AutomatedLabADDS` / `Install-LabDcs` | ✅ | ✅ Same — additional DC for an existing domain |
| `ADDS` | AD DS (legacy alias) | `AutomatedLabADDS` | ✅ | ✅ |
| `CaRoot` | PKI | `AutomatedLabADCS` / `Install-LWLabCAServers` | ✅ | ✅ Same |
| `CaSubordinate` | PKI | `AutomatedLabADCS` | ✅ | ✅ Same |
| `ADFS` | Federation | `AutomatedLabADFS` / `Install-LabAdfs` | ✅ | ✅ |
| `ADFSWAP` / `ADFSProxy` | Federation | `Install-LabAdfsProxy` | ✅ | ✅ |
| `FileServer` | Infra | core | ✅ | ✅ |
| `WebServer` | Infra | core (IIS Windows feature) | ✅ | ✅ |
| `DHCP` | Infra | core | ✅ | ⚠️ Deployed but irrelevant — **Azure VNet provides DHCP itself**; a guest DHCP server cannot hand out leases |
| `Routing` | Infra | `AutomatedLabRouting` / `Install-LabRouting` (RRAS/NAT) | ✅ | ⚠️ **Largely irrelevant on Azure** — replace with VNet, UDRs, NAT Gateway. NIC must have IP forwarding enabled if used |
| `HyperV` | Virtualization | `Install-LabHyperV` | ✅ | ⚠️ **Requires nested-virt-capable Azure SKU** (Dv3/Dv4/Dv5/Ev-series, etc.) |
| `FailoverStorage` | Clustering | `AutomatedLabFailover` / `Install-LabFailoverCluster` | ✅ iSCSI target | ⚠️ Azure path uses **Azure Shared Disks**, not iSCSI — separate sample script (`Failover Clustering 3 MultipleNetworksAzure.ps1`) |
| `FailoverNode` | Clustering | `Install-LabFailoverCluster` | ✅ | ✅ via Shared Disks |
| `SQLServer2008` … `SQLServer2025` | Database | `AutomatedLabSQL` / `Install-LabSqlServers` | ✅ IaaS install from ISO | ⚠️ **Most significant Azure deviation: a Managed Instance is deployed by default**. AL falls back to IaaS+ISO only if role properties (e.g. custom service accounts) make MI impossible. ISO must be present in `$LabSources` on Azure |
| `DSCPullServer` | DSC | `AutomatedLabDsc` / `Install-LabDscPullServer` | ✅ | ✅ |
| `SharePoint2013` / `2016` / `2019` | Apps | `AutomatedLabSharePoint` | ✅ | ✅ binaries only; no farm provisioning — pair with `SharePointDsc` via `Invoke-LabDscConfiguration` |
| `Office2013` / `Office2016` | Apps | `AutomatedLabOffice` / `Install-LabOffice201x` | ✅ | ✅ |
| `VisualStudio2013` / `VisualStudio2015` | Dev tools | core | ✅ | ✅ |
| `Tfs2015` / `Tfs2017` / `Tfs2018` | DevOps | `AutomatedLabTfs` / `Install-LabTeamFoundationEnvironment` | ✅ | ✅ |
| `TfsBuildWorker` | DevOps | `Install-LabBuildWorker` | ✅ | ✅ |
| `AzDevOps` | DevOps | `Install-LabTeamFoundationEnvironment` | ✅ | ✅ ⚠️ **This is Azure DevOps Server (on-prem), not the cloud SaaS** — frequent point of confusion |
| `Orchestrator2012` | System Center (legacy) | core | ✅ | ✅ |
| `ScomManagement` / `ScomConsole` / `ScomGateway` / `ScomReporting` / `ScomWebConsole` | SCOM 2019 | `Install-LabScom` | ✅ | ✅ |
| `Scvmm2016` / `Scvmm2019` / `Scvmm2022` | SCVMM | `AutomatedLabScvmm` / `Install-LabScvmm` | ✅ | ✅ |
| `ConfigurationManager` | MEMCM / SCCM | `Install-LabConfigurationManager` | ✅ | ✅ |
| `DynamicsFull` / `DynamicsFrontend` / `DynamicsBackend` / `DynamicsAdmin` | Dynamics 365 | `Install-LabDynamics` | ✅ | ✅ |
| `RemoteDesktopConnectionBroker` / `Gateway` / `Licensing` / `SessionHost` / `VirtualizationHost` / `WebAccess` | RDS | `Install-LabRemoteDesktopServices` | ✅ | ✅ (incl. HTML5 web client) |
| `WindowsAdminCenter` | Mgmt | `AutomatedLabWac` / `Install-LabWindowsAdminCenter` | ✅ | ✅ |

**Notes on the inventory**

* **Exchange** is *no longer a built-in role*. In older versions (≤ 5.20) the enum included `Exchange2013`/`2016`/`2019`. These were moved to *custom roles* and are now invoked via `Get-LabPostInstallationActivity -CustomRole Exchange2019`. The generic SfB project (`SfBAutomatedLab`) takes the same approach for Skype for Business.
* The complete authoritative role enum at any moment: `[enum]::GetValues([AutomatedLab.Roles])`.

---

## 4. Azure: where AutomatedLab really differs

Most roles deploy *identically* on Hyper-V and Azure — the OS install differs (image vs. ISO+Sysprep), but the role install is the same PSRemoting workflow. The exceptions matter, especially in a teaching context:

1. **SQL → PaaS by default**
   The biggest deviation. Assigning any `SQLServerXXXX` role on Azure provisions an **Azure SQL Managed Instance** by default. AL only falls back to a normal IaaS VM with SQL installed from ISO if the role properties prevent MI (e.g. specific service accounts, custom features). Students often miss this and look in the wrong resource for their SQL endpoint.

2. **`Routing` and `DHCP`**
   These belong to a Hyper-V mental model where the lab supplies its own L3/L4 plumbing. On Azure the platform owns DHCP and routing — these roles are essentially no-ops on cloud labs. Equivalents are VNets, subnets, UDRs, and NAT Gateway, configured via `Add-LabVirtualNetworkDefinition` and the Azure provisioning layer, not by assigning roles to a guest.

3. **`HyperV` role on Azure**
   Works only on **nested-virtualization-capable VM sizes** (Dv3/Dv4/Dv5/Ev-series, etc.). Common gotcha for ConfigMgr OSD labs and nested failover clusters.

4. **Failover clustering**
   On Hyper-V, `FailoverStorage` builds an iSCSI target VM. On Azure the equivalent topology uses **Azure Shared Disks** — there is a dedicated sample (`Failover Clustering 3 MultipleNetworksAzure.ps1`) reflecting that.

5. **`AzDevOps`**
   Installs the on-prem **Azure DevOps Server** (the artist formerly known as TFS) on a VM. It is *not* the Azure DevOps Services SaaS. Worth flagging in lectures.

6. **`Orchestrator2012` / older System Center bits**
   Still in the enum but unmaintained on modern Azure SKUs — treat as legacy.

7. **Linux/macOS hosts**
   AL on Linux or macOS supports Azure as the only target (KVM/libvirt is on the roadmap). Hyper-V obviously requires Windows.

---

## 5. Custom roles

When the built-in enum doesn't cover a product (Exchange, MDT, ProGet, SharePoint farms, custom corporate stack), AutomatedLab offers the **CustomRole** mechanism — this is now the canonical extension point.

### Mechanics

A custom role is a folder under `$labSources\CustomRoles\<RoleName>` containing up to three scripts:

| File | Where it runs | When it runs |
|---|---|---|
| `HostStart.ps1` | On the *lab host* | Before the VM is touched — typical use: download installers/binaries on a host with internet access for offline labs |
| `<RoleName>.ps1` | On the *target VM* (over PSRemoting) | After OS install — the actual role installation |
| `HostEnd.ps1` | On the lab host | After the VM-side script has finished — cleanup, post-config |

### Usage

```powershell
$role = Get-LabPostInstallationActivity -CustomRole Exchange2019 -Properties @{
    OrganizationName = 'Contoso'
}
Add-LabMachineDefinition -Name EX01 -Memory 8GB -DomainName contoso.com `
    -Roles RootDC -PostInstallationActivity $role
```

AL splats the `Properties` hashtable as parameters into all three scripts, validates that mandatory parameters are supplied, and copies the entire role folder onto the VM at deployment time, so the `<RoleName>.ps1` can call helper scripts via `& $PSScriptRoot\Init.ps1` and similar patterns.

### Discovery

```powershell
Get-LabSnippet -Type CustomRole                      # list available custom roles
Get-LabSnippet -Type CustomRole -Name Exchange* -Syntax  # show parameters
```

### Built-in custom roles shipped with AL

* `DemoCustomRole` — minimal example showing parameter handling and the three-script pattern
* `MDT` — Microsoft Deployment Toolkit server (Host-side only)
* `ProGet5` — Inedo ProGet (private NuGet/Chocolatey gallery)
* `Exchange2013` / `Exchange2016` / `Exchange2019` — moved here from the built-in enum

A custom role that proves itself in the wild can graduate to a built-in role; the inverse migration (Exchange) also happens when the maintenance burden of keeping a vendor product working with current AL exceeds what the team can sustain.

---

## 6. References

* GitHub repository: <https://github.com/AutomatedLab/AutomatedLab>
* Documentation site: <https://automatedlab.org/en/latest/>
* Roles overview: <https://automatedlab.org/en/latest/Wiki/Roles/roles/>
* SQL role (Azure MI behavior): <https://automatedlab.org/en/latest/Wiki/Roles/sql/>
* Custom roles: <https://automatedlab.org/en/latest/Wiki/Advanced/customroles/>
* Active Directory roles: <https://automatedlab.org/en/latest/Wiki/Roles/activedirectory/>
* PowerShell Gallery: <https://www.powershellgallery.com/packages/AutomatedLab/>
* Raimund Andrée (Sessionize): <https://sessionize.com/raimund-andree>
* Jan-Hendrik Peters (Sessionize): <https://sessionize.com/jhp/>

---

*Document compiled for IT instruction use. License of AutomatedLab itself: MIT.*
