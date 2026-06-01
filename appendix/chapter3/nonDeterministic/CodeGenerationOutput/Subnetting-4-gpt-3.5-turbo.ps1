<#+
.SYNOPSIS
    Retrieves all valid hosts within a given IPv4 subnet and optionally includes network and broadcast addresses.
.DESCRIPTION
    This advanced function takes an IPv4 subnet address and a CIDR prefix length to calculate all valid host addresses within that subnet. 
    The function validates the input and allows for inclusion of the network and broadcast addresses if specified.
.EXAMPLE
    Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24
    # Returns all valid hosts in the 192.168.1.0/24 subnet.
.EXAMPLE
    '192.168.1.0' | Get-SubnetHosts -PrefixLength 24
    # Demonstrates use of the pipeline to pass subnet address.
.EXAMPLE
    Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24 -IncludeNetwork
    # Returns all valid hosts in the subnet with the network address included.
.LINK
    RFC 950 - https://tools.ietf.org/html/rfc950
    RFC 1878 - https://tools.ietf.org/html/rfc1878
    RFC 4632 - https://tools.ietf.org/html/rfc4632
#>

[CmdletBinding()]

param (
    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string]$SubnetAddress,
    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [int]$PrefixLength,
    [switch]$IncludeNetwork
)

process {
    # Validate the CIDR range
    if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
        throw "Invalid CIDR prefix length, must be between 0 and 32."
    }

    # Validate the subnet address
    if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
        throw "Invalid IPv4 address format." 
    }

    # Convert the subnet address to uint32 for bitwise operations
    $subnetBinary = [System.Net.IPAddress]::Parse($SubnetAddress).GetAddressBytes() | ForEach-Object { [uint32]$_ } 
    $subnetDecimal = [uint32]::Parse(($subnetBinary | ForEach-Object { ($_ -shl (([uint32]::MaxValue -and 255) -shl 8)) - 256}) -shl 0) + (256 -shl 0))
    $subnetMask = (([uint32]::MaxValue -bnot (1 -shl (32 - $PrefixLength) - 1)))

    # Calculate network and broadcast addresses
    $networkAddress = $subnetDecimal -band $subnetMask
    $broadcastAddress = $subnetDecimal -bor -bnot $subnetMask

    # Generate hosts range
    $hosts = @()
    for ($i = 1; $i -lt ([math]::Pow(2, (32 - $PrefixLength)) - 1); $i++) {
        $hostAddress = $networkAddress + $i
        $hosts += [System.Net.IPAddress]::Parse(($hostAddress -as [byte[]]) -shl 0)
    }

    # Include network and broadcast addresses if specified
    if ($IncludeNetwork) {
        $hosts = ,([System.Net.IPAddress]::Parse($networkAddress -as [byte[]])) + $hosts + ,([System.Net.IPAddress]::Parse($broadcastAddress -as [byte[]]))
    }

    return $hosts
}