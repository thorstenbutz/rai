# AutomatedLab on Azure: differences vs. Hyper-V

Most AL roles deploy identically on Hyper-V and Azure — the role install logic runs over PSRemoting either way. The cases below are where Azure deviates and where mistakes are most common in instructional material.

## 1. SQL Server: Managed Instance by default — biggest deviation

When any `SQLServerXXXX` role is assigned on an Azure lab:

- **Default behavior:** AL provisions an **Azure SQL Managed Instance** instead of a SQL VM. This is the single most surprising Azure behavior in AL.
- **Fallback to IaaS VM:** AL only deploys a normal IaaS VM with SQL on it when role properties make MI impossible — for example:
  - Custom service accounts in `Properties`.
  - Specific `Features` combinations not supported by MI.
- **ISO required for fallback path:** the SQL ISO must be present in `$LabSources\ISOs` on the Azure side (synchronized via `Sync-LabAzureLabSources`) for the IaaS fallback to work.

When teaching or demonstrating, always state explicitly which path the script takes. Students looking for a SQL VM and finding only an MI in the resource group is a classic trap.

```powershell
# Forces the IaaS VM path on Azure by specifying a service account
$role = Get-LabMachineRoleDefinition -Role SQLServer2022 -Properties @{
    SqlServerServiceAccount = 'contoso\SqlSvc'
    Features = 'SQL,Tools'
}
Add-LabMachineDefinition -Name SQL01 -Memory 8GB -Roles $role -DomainName contoso.com
```

## 2. `Routing` and `DHCP` — irrelevant on Azure

These roles assume a Hyper-V mental model where the lab itself supplies L3 plumbing.

- `DHCP` — Azure's VNet provides DHCP for VMs. A guest DHCP server cannot hand out leases to Azure-controlled NICs.
- `Routing` — RRAS/NAT inside a guest is replaced by VNet design (subnets, UDRs, NAT Gateway, peerings). The role can be installed but does nothing useful.

For "internet-facing" topologies on Azure, configure the VNet via `Add-LabVirtualNetworkDefinition` and rely on Azure's outbound networking rather than a routing VM.

## 3. `HyperV` role on Azure — needs nested-virt SKU

The `HyperV` role only works on Azure VM sizes that support nested virtualization. Practical list:

- `Dv3`, `Dsv3`, `Dv4`, `Dsv4`, `Dv5`, `Dsv5` and Ev-equivalent series.
- Older sizes (`A`, `Dv2`) do not work.

Common need: ConfigMgr OSD labs and nested failover clusters. Set the SKU explicitly via `Add-LabMachineDefinition -AzureProperties @{ RoleSize = 'Standard_D8s_v5' }`.

## 4. Failover clustering: shared disks vs. iSCSI

| | Hyper-V | Azure |
|---|---|---|
| Shared storage primitive | iSCSI target VM (the `FailoverStorage` role) | Azure Shared Disks |
| Reference sample | `Failover Clustering 2 (Shared Storage).ps1` | `Failover Clustering 3 MultipleNetworksAzure.ps1` |

The `FailoverStorage` role is *defined* on Azure but the storage attachment path is different — follow the Azure-specific sample.

## 5. `AzDevOps` is the on-prem product

The `AzDevOps` role installs **Azure DevOps Server** — the successor to TFS, deployed on a Windows VM. It is NOT the Azure DevOps Services SaaS at `dev.azure.com`. Consider clarifying this verbally whenever the role appears in a script.

## 6. Linux/macOS lab hosts target Azure only

- AL on Linux/macOS host requires Azure as the virtualization engine (no Hyper-V available).
- KVM/libvirt support is on the roadmap but not yet present at time of writing.
- Windows Hyper-V hosts can target Hyper-V, Azure, or VMware.

## 7. Auto-shutdown and cost guards

Azure-specific cmdlets that have no Hyper-V equivalent:

- `Enable-LWAzureAutoShutdown` / `Disable-LWAzureAutoShutdown`
- `Enable-LabAzureJitAccess` / `Request-LabAzureJitAccess`
- `Sync-LabAzureLabSources` / `Get-LabAzureLabSourcesContent`

For instructional Azure labs, recommend setting auto-shutdown unconditionally:

```powershell
Enable-LWAzureAutoShutdown -ComputerName (Get-LabVM) -Time '20:00' -TimeZone 'W. Europe Standard Time'
```

## 8. Subscription and location plumbing

Always include these calls before `Install-Lab` for an Azure lab:

```powershell
Add-LabAzureSubscription -SubscriptionName '<your subscription>' `
    -DefaultLocationName 'westeurope' `
    -DefaultResourceGroupName "$labName-RG"
```

`westeurope` is sensible from continental Europe; pick the closest Azure region to the lab host to minimize sync time of the lab sources.

## 9. ISOs on Azure

Hyper-V reads ISOs from the local `$labSources\ISOs`. Azure expects them in the lab sources storage account, populated via `Sync-LabAzureLabSources`. If a role needs media (SQL fallback path, SharePoint, Exchange custom role), make sure the user has run `Sync-LabAzureLabSources` after copying ISOs into the local `$labSources`.

## 10. What works the same on both

For reassurance — these roles have no Azure-specific quirks:

- `RootDC`, `FirstChildDC`, `DC`
- `CaRoot`, `CaSubordinate`
- `WebServer`, `FileServer`
- `WindowsAdminCenter`
- `RemoteDesktop*`
- `ADFS`, `ADFSProxy`
- `ConfigurationManager` (MEMCM)
- `DSCPullServer`

If the user's lab uses only roles from this list, no Azure-specific warnings are needed beyond subscription setup, location, and auto-shutdown.
