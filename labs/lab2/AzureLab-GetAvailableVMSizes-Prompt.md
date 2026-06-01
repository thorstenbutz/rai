# Role
PowerShell and Azure expert, existing Azure subscription, user is logged in

# Task
Create a script "AzureLab-GetAvailableVMSizes.ps1" that queries VM size availability
and vCPU quota status across 3 Azure regions near Frankfurt/Germany:
- westeurope (Amsterdam, ~500 km)
- germanywestcentral (Frankfurt, closest)
- switzerlandnorth (Zurich,  ~200 km)

# Requirements

## Script style
- Align to PowerShell best practices and the project PowerShell ruleset
- Use variables for regions, size filter, and CPU range
- Output plain PSCustomObjects — no Format-Table inside the script
- Short, concise comments in clear, modern English

## VM sizes (default mode)
- Use Get-AzComputeResourceSku -Location to retrieve available SKUs
  (Get-AzVMSize -Location is removed in recent Az.Compute versions)
- Filter to D-series general purpose: Standard_D*, 2–8 vCPUs
- Exclude sizes flagged NotAvailableForSubscription in Restrictions
- Extract vCPU and MemGB from the Capabilities list
- Output per size: Region, VMSize, vCPU, MemGB

## Quota mode (-ShowQuota switch)
- Add a [switch] parameter -ShowQuota
- When set, query Get-AzVMUsage -Location instead of SKUs
- Filter to total regional vCPUs (Name.Value eq 'cores') and
  D-series family entries (Name.Value like '*standard_d*')
- Output per quota entry: Region, Quota, Used, Limit, Available

## Output behaviour
- Default (no switch): emit VM size objects only
- -ShowQuota: emit quota objects only
- Both modes produce the same pipeline-friendly PSCustomObject arrays
  so the caller can pipe to Where-Object, Sort-Object, Export-Csv, etc.
