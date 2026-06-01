<#
.SYNOPSIS
   Generates a list of usable host IPs in a given IPv4 subnet.
.DESCRIPTION
   This function takes an IPv4 subnet address and CIDR prefix length as input,
   validates them, and returns all host addresses in the subnet, excluding the
   network and broadcast addresses. Optionally, it can include the network and
   broadcast addresses in the output.
.EXAMPLE
   # Get all usable hosts in the subnet 192.168.1.0/24
   Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24

.EXAMPLE
   # Get all usable hosts using pipeline
   '192.168.1.0' | Get-SubnetHosts -PrefixLength 24

.EXAMPLE
   # Get all hosts including the network and broadcast addresses
   Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24 -IncludeNetwork

.LINK
   https://tools.ietf.org/html/rfc950  
   https://tools.ietf.org/html/rfc1878  
   https://tools.ietf.org/html/rfc4632
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string]$SubnetAddress,
    [Parameter(Position = 1, Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [int]$PrefixLength,
    [switch]$IncludeNetwork
)

begin {
    function Test-ValidCIDR {
        param([int]$CIDR)
        if ($CIDR -lt 0 -or $CIDR -gt 32) {
            throw "CIDR prefix length must be between 0 and 32."
        }
    }

    function Test-ValidIPv4 {
        param([string]$IPAddress)
        if (-not [System.Net.IPAddress]::TryParse($IPAddress, [ref]$null)) {
            throw "Invalid IPv4 address: $IPAddress"
        }
    }
}

process {
    # Validate CIDR
    Test-ValidCIDR -CIDR $PrefixLength
    # Validate IPv4 Address
    Test-ValidIPv4 -IPAddress $SubnetAddress

    # Convert subnet address to uint32 for bitwise operations
    $subnet = [System.Net.IPAddress]::Parse($SubnetAddress).GetAddressBytes()
    $subnetUInt32 = [uint32]($subnet[0] -shl 24) -bor ([uint32]($subnet[1] -shl 16)) -bor ([uint32]($subnet[2] -shl 8)) -bor [uint32]$subnet[3]

    # Calculate subnet mask
    $mask = -bnot (0xFFFFFFFF -shr $PrefixLength)
    $networkAddress = $subnetUInt32 -band $mask
    $broadcastAddress = $networkAddress -bor -bnot $mask

    # Initialize hosts list
    $hosts = @()

    # Loop through all possible host addresses
    for ($i = 1; $i -lt ([math]::Pow(2, (32 - $PrefixLength)) - 2); $i++) {
        $hostAddress = $networkAddress + $i
        $hosts += [System.Net.IPAddress]::Parse([System.Net.IPAddress]::HostToNetworkOrder([uint32]$hostAddress).ToString()).ToString()
    }

    # Include network and broadcast addresses if the switch is on
    if ($IncludeNetwork) {
        $hosts = ,([System.Net.IPAddress]::Parse([System.Net.IPAddress]::HostToNetworkOrder([uint32]$networkAddress).ToString()).ToString()) + $hosts + ,([System.Net.IPAddress]::Parse([System.Net.IPAddress]::HostToNetworkOrder([uint32]$broadcastAddress).ToString()).ToString())
    }

    return $hosts
}