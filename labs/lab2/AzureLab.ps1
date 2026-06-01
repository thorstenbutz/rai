#Requires -Version 7
#Requires -Modules Az.Compute, Az.Network, Az.Resources

## AzureLab-Basic.ps1 — Deploy 3 Windows VMs for the Frankfurt region

## ── Config variables ─────────────────────────────────────────────────────────
$location     = 'westeurope'
$rg           = 'rg-fra-lab'
$vnetName     = 'vnet-fra-lab'
$subnetName   = 'snet-fra-lab'
$subnetPrefix = '192.160.42.0/24'
$vnetPrefix   = '192.160.0.0/16'
$nsgName      = 'nsg-fra-lab'
$vmSize       = 'Standard_D2s_v5'

## VM list — name maps to OS image entry below
$vmNames = 'fra-dc1', 'fra-sv1', 'fra-cl1'

## Credential (plaintext — lab only)
$credential = [pscredential]::new(
    'goethe',
    (ConvertTo-SecureString -String 'Faust1808' -AsPlainText -Force)
)

## Per-VM OS images: Server for *dc1/*sv1, Windows 11 for *cl1
$images = @{
    'fra-dc1' = @{ PublisherName = 'MicrosoftWindowsServer';  Offer = 'WindowsServer'; Skus = '2022-Datacenter'; Version = 'latest' }
    'fra-sv1' = @{ PublisherName = 'MicrosoftWindowsServer';  Offer = 'WindowsServer'; Skus = '2022-Datacenter'; Version = 'latest' }
    'fra-cl1' = @{ PublisherName = 'MicrosoftWindowsDesktop'; Offer = 'windows-11';    Skus = 'win11-24h2-pro';  Version = 'latest' }
}

## ── Resource group ───────────────────────────────────────────────────────────
New-AzResourceGroup -Name $rg -Location $location

## ── NSG — allow inbound RDP ──────────────────────────────────────────────────
$nsgRuleParams = @{
    Name                     = 'Allow-RDP'
    Protocol                 = 'Tcp'
    Direction                = 'Inbound'
    Priority                 = 1000
    SourceAddressPrefix      = '*'
    SourcePortRange          = '*'
    DestinationAddressPrefix = '*'
    DestinationPortRange     = '3389'
    Access                   = 'Allow'
}
$nsgRule = New-AzNetworkSecurityRuleConfig @nsgRuleParams

$nsgParams = @{
    Name              = $nsgName
    ResourceGroupName = $rg
    Location          = $location
    SecurityRules     = $nsgRule
}
$nsg = New-AzNetworkSecurityGroup @nsgParams

## ── Virtual network + subnet ─────────────────────────────────────────────────
$subnetConfig = New-AzVirtualNetworkSubnetConfig `
    -Name $subnetName `
    -AddressPrefix $subnetPrefix `
    -NetworkSecurityGroup $nsg

$vnetParams = @{
    Name              = $vnetName
    ResourceGroupName = $rg
    Location          = $location
    AddressPrefix     = $vnetPrefix
    Subnet            = $subnetConfig
}
$vnet   = New-AzVirtualNetwork @vnetParams
$subnet = $vnet.Subnets | Where-Object -Property Name -EQ -Value $subnetName

## ── Deploy each VM ───────────────────────────────────────────────────────────
foreach ($vmName in $vmNames) {

    ## Static public IP (required for RDP from outside)
    $pipParams = @{
        Name              = "pip-$vmName"
        ResourceGroupName = $rg
        Location          = $location
        AllocationMethod  = 'Static'
        Sku               = 'Standard'
    }
    $pip = New-AzPublicIpAddress @pipParams

    ## NIC — attach to subnet and public IP
    $nicParams = @{
        Name              = "nic-$vmName"
        ResourceGroupName = $rg
        Location          = $location
        SubnetId          = $subnet.Id
        PublicIpAddressId = $pip.Id
    }
    $nic = New-AzNetworkInterface @nicParams

    ## Build VM config object step by step
    $vmConfig = New-AzVMConfig -VMName $vmName -VMSize $vmSize

    $osParams = @{
        VM               = $vmConfig
        Windows          = $true
        ComputerName     = $vmName
        Credential       = $credential
        ProvisionVMAgent = $true
        EnableAutoUpdate = $true
    }
    $vmConfig = Set-AzVMOperatingSystem @osParams
    $img      = $images[$vmName]
    $vmConfig = Set-AzVMSourceImage    -VM $vmConfig @img
    $vmConfig = Add-AzVMNetworkInterface -VM $vmConfig -Id $nic.Id
    $vmConfig = Set-AzVMOSDisk -VM $vmConfig -CreateOption 'FromImage' -StorageAccountType 'Premium_LRS'

    ## Deploy — refresh PIP afterwards to read the allocated address
    $deployParams = @{
        ResourceGroupName = $rg
        Location          = $location
        VM                = $vmConfig
    }
    New-AzVM @deployParams

    $publicIp = (Get-AzPublicIpAddress -Name "pip-$vmName" -ResourceGroupName $rg).IpAddress
    
    [PSCustomObject]@{
        'VMName'  = $vmName
        'RDPPort' = $publicIp
    }
}
