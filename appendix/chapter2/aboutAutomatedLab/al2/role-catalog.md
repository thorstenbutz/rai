# AutomatedLab Role Catalog

Complete list of built-in roles in the `[AutomatedLab.Roles]` `[Flags]` enum, the implementation module, and the `Install-Lab*` cmdlet that runs the role logic. Refer to this file when picking or validating roles in a script.

Authoritative live source at runtime: `[enum]::GetValues([AutomatedLab.Roles])`.

## Active Directory

| Role | Module | Install cmdlet | Notes |
|---|---|---|---|
| `RootDC` | `AutomatedLabADDS` | `Install-LabRootDcs` | First DC of a forest. Mutually exclusive with `FirstChildDC` on the same VM. |
| `FirstChildDC` | `AutomatedLabADDS` | `Install-LabFirstChildDcs` | Creates a child domain or new tree. Mutually exclusive with `RootDC`. |
| `DC` | `AutomatedLabADDS` | `Install-LabDcs` | Additional DC for an existing domain. Cannot be assigned without a `RootDC` or `FirstChildDC` defined elsewhere in the lab. |
| `ADDS` | `AutomatedLabADDS` | — | Legacy alias, generally not used in new scripts. |

Properties typically set via `Get-LabMachineRoleDefinition -Properties @{ ... }`:
`SiteName`, `SiteSubnet`, `DomainFunctionalLevel` (`Win2008R2`, `Win2012`, `Win2012R2`, `WinThreshold`), `ForestFunctionalLevel` (`RootDC` only), `IsReadOnly`, `ParentDomain`, `NewDomain` (`FirstChildDC`), `DatabasePath`, `LogPath`, `DsrmPassword`.

## PKI

| Role | Module | Install cmdlet |
|---|---|---|
| `CaRoot` | `AutomatedLabADCS` | `Install-LWLabCAServers` |
| `CaSubordinate` | `AutomatedLabADCS` | `Install-LWLabCAServers` |

Use `Enable-LabCertificateAutoenrollment` and `Request-LabCertificate` to issue certificates after install.

## Federation

| Role | Module | Install cmdlet |
|---|---|---|
| `ADFS` | `AutomatedLabADFS` | `Install-LabAdfs` |
| `ADFSWAP` | `AutomatedLabADFS` | `Install-LabAdfsProxy` |
| `ADFSProxy` | `AutomatedLabADFS` | `Install-LabAdfsProxy` |

## Infrastructure

| Role | Module | Notes |
|---|---|---|
| `FileServer` | core | |
| `WebServer` | core | Installs IIS via Windows feature. |
| `DHCP` | core | **Azure: irrelevant** — VNet provides DHCP. |
| `Routing` | `AutomatedLabRouting` (`Install-LabRouting`) | RRAS/NAT for Hyper-V. Combine with a 2-NIC machine and an external switch for internet-facing labs. **Azure: irrelevant** — use VNet/UDR/NAT Gateway. |
| `HyperV` | core (`Install-LabHyperV`) | **Azure: requires nested-virt-capable SKU** (Dv3+, Ev-series). |

## Failover Clustering

| Role | Module | Install cmdlet |
|---|---|---|
| `FailoverStorage` | `AutomatedLabFailover` | `Install-LabFailoverCluster` |
| `FailoverNode` | `AutomatedLabFailover` | `Install-LabFailoverCluster` |

Hyper-V uses iSCSI target on the storage VM. Azure path uses **Azure Shared Disks** (sample: `Failover Clustering 3 MultipleNetworksAzure.ps1`).

## SQL Server

| Role | Notes |
|---|---|
| `SQLServer2008` | |
| `SQLServer2008R2` | |
| `SQLServer2012` | |
| `SQLServer2014` | |
| `SQLServer2016` | |
| `SQLServer2017` | SSRS download required (`SQLServerReportingServices.exe` in `$LabSources\SoftwarePackages` for offline). |
| `SQLServer2019` | |
| `SQLServer2022` | |
| `SQLServer2025` | Newest at time of writing. |

Module: `AutomatedLabSQL` / cmdlet: `Install-LabSqlServers`.

**Two SQL major versions on the same VM is mutually exclusive.**

Properties: `Features` (e.g. `'SQL,Tools'`), `ConfigurationFile`, `InstanceName` (default `MSSQLSERVER`), service account names.

**Azure deviation (most important in this whole catalog):** assigning a SQL role on Azure deploys an **Azure SQL Managed Instance by default**. AL falls back to IaaS+ISO only if role properties prevent MI (custom service accounts, certain feature combinations). The ISO must be present in `$LabSources` on Azure for that fallback path.

## SharePoint

| Role | Notes |
|---|---|
| `SharePoint2013` | |
| `SharePoint2016` | |
| `SharePoint2019` | |

Module: `AutomatedLabSharePoint`. Installs binaries only — no farm. Pair with `SharePointDsc` and `Invoke-LabDscConfiguration` for an actual farm.

## Office

| Role |
|---|
| `Office2013` |
| `Office2016` |

`Office2019` is provisioned via the click-to-run installer in many scripts rather than a built-in role; check `Install-LabOffice201x` cmdlets for current support.

## Visual Studio

| Role |
|---|
| `VisualStudio2013` |
| `VisualStudio2015` |

Newer VS versions are typically installed via custom roles or `Install-LabSoftwarePackage`.

## DevOps / Source Control

| Role | Notes |
|---|---|
| `Tfs2015` | |
| `Tfs2017` | |
| `Tfs2018` | |
| `TfsBuildWorker` | Build agent for Tfs/AzDevOps. |
| `AzDevOps` | **Azure DevOps Server (on-prem product)**, NOT the cloud SaaS. |

Module: `AutomatedLabTfs` / cmdlet: `Install-LabTeamFoundationEnvironment`, `Install-LabBuildWorker`.

## DSC

| Role | Module |
|---|---|
| `DSCPullServer` | `AutomatedLabDsc` (`Install-LabDscPullServer`) |

## System Center

| Role | Notes |
|---|---|
| `Orchestrator2012` | Legacy. |
| `ScomManagement` | SCOM 2019 management server. |
| `ScomConsole` | |
| `ScomGateway` | |
| `ScomReporting` | |
| `ScomWebConsole` | |
| `Scvmm2016` | |
| `Scvmm2019` | |
| `Scvmm2022` | |
| `ConfigurationManager` | MEMCM/SCCM. Cmdlet: `Install-LabConfigurationManager`. |

## Dynamics 365

| Role |
|---|
| `DynamicsFull` |
| `DynamicsFrontend` |
| `DynamicsBackend` |
| `DynamicsAdmin` |

Cmdlet: `Install-LabDynamics`.

## Remote Desktop Services

| Role |
|---|
| `RemoteDesktopConnectionBroker` |
| `RemoteDesktopGateway` |
| `RemoteDesktopLicensing` |
| `RemoteDesktopSessionHost` |
| `RemoteDesktopVirtualizationHost` |
| `RemoteDesktopWebAccess` |

Cmdlet: `Install-LabRemoteDesktopServices`. Includes the HTML5 web client.

## Management

| Role | Notes |
|---|---|
| `WindowsAdminCenter` | Module `AutomatedLabWac` / cmdlet `Install-LabWindowsAdminCenter`. |

## Mutual exclusion summary

Do not assign these combinations to the same VM:

- `RootDC` + `FirstChildDC`
- Two different SQL major versions (e.g. `SQLServer2019` + `SQLServer2022`)
- Two different SharePoint major versions
- Two different SCVMM versions

Roles that *require* a partner role somewhere in the lab:

- `DC` requires either `RootDC` or `FirstChildDC` for its target domain.
- `FailoverNode` requires `FailoverStorage` (Hyper-V) or shared disks defined on Azure.
- `CaSubordinate` requires `CaRoot`.
- `ADFSProxy` / `ADFSWAP` require `ADFS`.

## Roles that have moved out of the enum

- `Exchange2013`, `Exchange2016`, `Exchange2019` — now **custom roles**. Use `Get-LabPostInstallationActivity -CustomRole Exchange2019`. See `custom-roles.md`.
- Skype for Business — was never a built-in role; lives in the separate `SfBAutomatedLab` repository.
