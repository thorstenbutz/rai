<#
.SYNOPSIS
   Generate a list of usable IP addresses in a given subnet.
.DESCRIPTION
   This function takes an IPv4 subnet address and CIDR prefix length and returns a list of all usable host addresses in that subnet, with options to include the network and broadcast addresses.
   Validates input parameters to ensure the CIDR range is correct and the address matches the subnet boundaries.
.EXAMPLE
   Get-UsableIPAddresses -Subnet 192.168.1.0 -PrefixLength 24
   # Returns usable IP addresses in the 192.168.1.0/24 subnet.
.EXAMPLE
   "192.168.1.0" | Get-UsableIPAddresses -PrefixLength 24
   # Demonstrates pipelining with the subnet address specified.
.EXAMPLE
   Get-UsableIPAddresses -Subnet 192.168.1.0 -PrefixLength 24 -IncludeNetwork
   # Returns usable addresses along with the network and broadcast addresses.
.LINK
   https://tools.ietf.org/html/rfc950 
   https://tools.ietf.org/html/rfc1878 
   https://tools.ietf.org/html/rfc4632
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
    [ValidatePattern('^(?:25[0-5]|(2[0-4][0-9])|(1[0-9][0-9]?)|([1-9]?[0-9]))((\.(?!$)|\.$)(?:25[0-5]|(2[0-4][0-9])|(1[0-9][0-9]?)|([1-9]?[0-9])){3})$')]
    [string]$Subnet,

    [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
    [ValidateRange(0,32)]
    [int]$PrefixLength,

    [switch]$IncludeNetwork
)

process {
    # Convert subnet address to uint32
    $subnetIP = [System.Net.IPAddress]::Parse($Subnet)
    $subnetUint = [BitConverter]::ToUInt32($subnetIP.GetAddressBytes(), 0)

    # Calculate the mask and usable range
    $mask = 0xFFFFFFFF << (32 - $PrefixLength)
    $networkUint = $subnetUint -band $mask
    $broadcastUint = $subnetUint -bor -bnot $mask

    # Validate that the subnet address is within the range of the mask
    if (($subnetUint -band -bnot $mask) -ne 0) {
        throw "Subnet address does not match prefix length." 
    }

    # Create a collection to hold the IP addresses
    [System.Collections.Generic.List[string]]$usableIPs = New-Object System.Collections.Generic.List[string]

    # Calculate range of usable host addresses
    for ($i = 1; $i -lt ([math]::Pow(2, (32 - $PrefixLength)) - 1); $i++) {
        $hostUint = $networkUint + $i
        $usableIPs.Add([System.Net.IPAddress]::Parse([BitConverter]::GetBytes($hostUint)).ToString())
    }

    # Include network and broadcast addresses if the switch is set
    if ($IncludeNetwork) {
        $usableIPs.Insert(0, [System.Net.IPAddress]::Parse([BitConverter]::GetBytes($networkUint)).ToString())
        $usableIPs.Add([System.Net.IPAddress]::Parse([BitConverter]::GetBytes($broadcastUint)).ToString())
    }

    return $usableIPs
}