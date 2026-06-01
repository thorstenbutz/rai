# AutomatedLab Script Templates

Annotated boilerplate for typical AL labs. Adapt these — don't hand them to the user as-is unless they fit the request exactly.

## 1. Minimum viable lab (Hyper-V, single domain, single client)

```powershell
$labName = 'SmallLab'

New-LabDefinition -Name $labName -DefaultVirtualizationEngine HyperV
Add-LabVirtualNetworkDefinition -Name $labName -AddressSpace 192.168.50.0/24

Set-LabInstallationCredential -Username Install -Password Somepass1
Add-LabDomainDefinition -Name contoso.com -AdminUser Install -AdminPassword Somepass1

$PSDefaultParameterValues = @{
    'Add-LabMachineDefinition:Network'         = $labName
    'Add-LabMachineDefinition:DomainName'      = 'contoso.com'
    'Add-LabMachineDefinition:Memory'          = 2GB
    'Add-LabMachineDefinition:OperatingSystem' = 'Windows Server 2022 Datacenter (Desktop Experience)'
}

Add-LabMachineDefinition -Name DC01    -IpAddress 192.168.50.10 -Roles RootDC
Add-LabMachineDefinition -Name CLIENT1 -IpAddress 192.168.50.50 `
    -OperatingSystem 'Windows 11 Enterprise'

Install-Lab
Show-LabDeploymentSummary -Detailed
```

## 2. PKI two-tier lab (Hyper-V)

```powershell
$labName = 'PkiLab'

New-LabDefinition -Name $labName -DefaultVirtualizationEngine HyperV
Add-LabVirtualNetworkDefinition -Name $labName -AddressSpace 192.168.60.0/24

Set-LabInstallationCredential -Username Install -Password Somepass1
Add-LabDomainDefinition -Name contoso.com -AdminUser Install -AdminPassword Somepass1

$PSDefaultParameterValues = @{
    'Add-LabMachineDefinition:Network'         = $labName
    'Add-LabMachineDefinition:DomainName'      = 'contoso.com'
    'Add-LabMachineDefinition:Memory'          = 2GB
    'Add-LabMachineDefinition:OperatingSystem' = 'Windows Server 2022 Datacenter (Desktop Experience)'
}

# Standalone offline Root CA (workgroup), not domain-joined
Add-LabMachineDefinition -Name CA-ROOT -IpAddress 192.168.60.10 `
    -DomainName '' -Roles CaRoot

Add-LabMachineDefinition -Name DC01     -IpAddress 192.168.60.11 -Roles RootDC
Add-LabMachineDefinition -Name CA-SUB01 -IpAddress 192.168.60.12 -Roles CaSubordinate
Add-LabMachineDefinition -Name WEB01    -IpAddress 192.168.60.20 -Roles WebServer

Install-Lab
Enable-LabCertificateAutoenrollment -Computer -User
Show-LabDeploymentSummary -Detailed
```

## 3. SQL on Azure — explicit IaaS path

This template forces the SQL-on-VM path on Azure rather than letting AL deploy a Managed Instance.

```powershell
$labName = 'AzureSqlIaaS'

New-LabDefinition -Name $labName -DefaultVirtualizationEngine Azure

Add-LabAzureSubscription -SubscriptionName '<your-subscription>' `
    -DefaultLocationName 'westeurope' `
    -DefaultResourceGroupName "$labName-RG"

Set-LabInstallationCredential -Username Install -Password 'P@ssw0rd!2026'
Add-LabDomainDefinition -Name contoso.com -AdminUser Install -AdminPassword 'P@ssw0rd!2026'

$PSDefaultParameterValues = @{
    'Add-LabMachineDefinition:DomainName'      = 'contoso.com'
    'Add-LabMachineDefinition:Memory'          = 4GB
    'Add-LabMachineDefinition:OperatingSystem' = 'Windows Server 2022 Datacenter (Desktop Experience)'
}

Add-LabMachineDefinition -Name DC01 -Roles RootDC

# Force IaaS+ISO path by specifying a custom service account
$sqlRole = Get-LabMachineRoleDefinition -Role SQLServer2022 -Properties @{
    SqlServerServiceAccount = 'contoso\SqlSvc'
    Features                = 'SQL,Tools'
}
Add-LabMachineDefinition -Name SQL01 -Memory 8GB -Roles $sqlRole

Install-Lab
Show-LabDeploymentSummary -Detailed

# Cost guard — never forget on Azure
Enable-LWAzureAutoShutdown -ComputerName (Get-LabVM) -Time '20:00' `
    -TimeZone 'W. Europe Standard Time'
```

## 4. Internet-facing Hyper-V lab (RRAS router)

```powershell
$labName = 'InternetLab'

New-LabDefinition -Name $labName -DefaultVirtualizationEngine HyperV

# Internal network
Add-LabVirtualNetworkDefinition -Name $labName -AddressSpace 192.168.70.0/24
# External switch (must already exist on host, or be created here with -HyperVProperties)
Add-LabVirtualNetworkDefinition -Name 'Default Switch' `
    -HyperVProperties @{ SwitchType = 'External'; AdapterName = 'Ethernet' }

Set-LabInstallationCredential -Username Install -Password Somepass1
Add-LabDomainDefinition -Name contoso.com -AdminUser Install -AdminPassword Somepass1

$dcAdapters  = @()
$dcAdapters += New-LabNetworkAdapterDefinition -VirtualSwitch $labName -Ipv4Address 192.168.70.10
$dcAdapters += New-LabNetworkAdapterDefinition -VirtualSwitch 'Default Switch' -UseDhcp

# RootDC + Routing on the same VM = the lab's internet gateway
Add-LabMachineDefinition -Name DC01 -Memory 4GB -DomainName contoso.com `
    -OperatingSystem 'Windows Server 2022 Datacenter (Desktop Experience)' `
    -NetworkAdapter $dcAdapters -Roles RootDC, Routing

Add-LabMachineDefinition -Name CLIENT1 -Memory 2GB -DomainName contoso.com `
    -OperatingSystem 'Windows 11 Enterprise' `
    -Network $labName -IpAddress 192.168.70.50

Install-Lab
Show-LabDeploymentSummary -Detailed
```

## 5. Custom-role consumption (Exchange via post-install activity)

```powershell
$labName = 'ExchangeLab'

New-LabDefinition -Name $labName -DefaultVirtualizationEngine HyperV
Add-LabVirtualNetworkDefinition -Name $labName -AddressSpace 192.168.80.0/24

Set-LabInstallationCredential -Username Install -Password Somepass1
Add-LabDomainDefinition -Name contoso.com -AdminUser Install -AdminPassword Somepass1

$PSDefaultParameterValues = @{
    'Add-LabMachineDefinition:Network'         = $labName
    'Add-LabMachineDefinition:DomainName'      = 'contoso.com'
    'Add-LabMachineDefinition:OperatingSystem' = 'Windows Server 2022 Datacenter (Desktop Experience)'
}

Add-LabMachineDefinition -Name DC01 -Memory 2GB -IpAddress 192.168.80.10 -Roles RootDC

# Exchange is no longer a built-in role — use the custom-role mechanism
$exchangeRole = Get-LabPostInstallationActivity -CustomRole Exchange2019 -Properties @{
    OrganizationName = 'Contoso'
}
Add-LabMachineDefinition -Name EX01 -Memory 12GB -IpAddress 192.168.80.20 `
    -PostInstallationActivity $exchangeRole

Install-Lab
Show-LabDeploymentSummary -Detailed
```

## Common pitfalls when adapting these templates

- The `-OperatingSystem` string must match exactly what `Get-LabAvailableOperatingSystem` returns. `Windows Server 2022 Datacenter` and `Windows Server 2022 Datacenter (Desktop Experience)` are different SKUs.
- For Hyper-V labs, AL needs the OS ISO in `$labSources\ISOs`. For Azure labs the OS comes from the Azure Marketplace, but product ISOs (SQL fallback, SharePoint, custom-role binaries) still need to be in lab sources and synced via `Sync-LabAzureLabSources`.
- `$labSources` is a magic variable AL exposes after `Import-Module AutomatedLab` — point at it rather than hard-coding `C:\LabSources`.
- Do not put two SQL major versions on the same VM, do not combine `RootDC` with `FirstChildDC`, and do not assume `DHCP` or `Routing` will do anything useful on Azure.
