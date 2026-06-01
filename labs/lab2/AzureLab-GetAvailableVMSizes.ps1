#Requires -Version 7
#Requires -Modules Az.Compute

## AzureLab-GetAvailableVMSizes.ps1
## D-series VM availability and quota status across 3 regions near Frankfurt

param(
    [switch] $ShowQuota
)

## ── Config ───────────────────────────────────────────────────────────────────
$regions = [ordered]@{
    WestEurope         = 'westeurope'         ## Amsterdam      ~500 km
    GermanyWestCentral = 'germanywestcentral' ## Frankfurt       closest
    SwitzerlandNorth   = 'switzerlandnorth'   ## Zurich          ~200 km
}

$sizeGlob = 'Standard_D*'
$minCpu   = 2
$maxCpu   = 8

## ── Output ───────────────────────────────────────────────────────────────────
foreach ($region in $regions.GetEnumerator()) {

    if ($ShowQuota) {
        ## Regional vCPU quota and D-series family quotas
        Get-AzVMUsage -Location $region.Value |
            Where-Object { $_.Name.Value -eq 'cores' -or $_.Name.Value -like '*standard_d*' } |
            ForEach-Object {
                [pscustomobject]@{
                    Region    = $region.Key
                    Quota     = $_.Name.LocalizedValue
                    Used      = $_.CurrentValue
                    Limit     = $_.Limit
                    Available = $_.Limit - $_.CurrentValue
                }
            }
    }
    else {
        ## Available D-series SKUs not restricted for this subscription
        Get-AzComputeResourceSku -Location $region.Value |
            Where-Object { $_.ResourceType -eq 'virtualMachines' -and $_.Name -like $sizeGlob } |
            Where-Object { -not ($_.Restrictions | Where-Object { $_.ReasonCode -eq 'NotAvailableForSubscription' }) } |
            ForEach-Object {
                $cpus = [int]   ($_.Capabilities | Where-Object Name -EQ 'vCPUs').Value
                $mem  = [double]($_.Capabilities | Where-Object Name -EQ 'MemoryGB').Value
                if ($cpus -ge $minCpu -and $cpus -le $maxCpu) {
                    [pscustomobject]@{
                        Region = $region.Key
                        VMSize = $_.Name
                        vCPU   = $cpus
                        MemGB  = [math]::Round($mem, 0)
                    }
                }
            }
    }
}
