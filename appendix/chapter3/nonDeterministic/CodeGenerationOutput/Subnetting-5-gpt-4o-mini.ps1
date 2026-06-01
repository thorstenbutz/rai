<#
.SYNOPSIS
    Generates a list of usable IP addresses in a given IPv4 subnet.
.DESCRIPTION
    This advanced function takes an IPv4 subnet address and CIDR prefix length,
    validates them, and returns an array of usable IP addresses. It can also
    include the network and broadcast addresses based on the -IncludeNetwork switch.
.EXAMPLE
    Get-UsableIPAddresses -Subnet 192.168.1.0 -PrefixLength 24
    Returns the usable IP addresses in the 192.168.1.0/24 subnet.

.EXAMPLE
    "192.168.1.0" | Get-UsableIPAddresses -PrefixLength 24
    Demonstrates the pipeline functionality by passing the subnet as input.

.EXAMPLE
    Get-UsableIPAddresses -Subnet 192.168.1.0 -PrefixLength 24 -IncludeNetwork
    Includes the network and broadcast addresses in the output.
.LINK
    https://tools.ietf.org/html/rfc950
    https://tools.ietf.org/html/rfc1878
    https://tools.ietf.org/html/rfc4632
#>

[CmdletBinding()]
function Get-UsableIPAddresses {
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string] $Subnet,
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int] $PrefixLength,
        [switch] $IncludeNetwork
    )

    # Validate CIDR Prefix Length
    if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
        throw "CIDR prefix length must be between 0 and 32."
    }

    # Validate that the input is a valid IPv4 address
    if ([System.Net.IPAddress]::TryParse($Subnet, [ref]$null) -eq $false) {
        throw "Invalid IPv4 address format.";
    }

    # Convert subnet address to uint32
    $subnetIP = [System.Net.IPAddress]::Parse($Subnet)
    [uint32]$subnetUint = [BitConverter]::ToUInt32($subnetIP.GetAddressBytes(), 0)

    # Calculate the network address and broadcast address
    $networkMask = -bnot (0xffffffff -shl (32 - $PrefixLength)) # Network mask
    $networkAddress = $subnetUint -band $networkMask # Network address
    $broadcastAddress = $networkAddress -bor -bnot $networkMask # Broadcast address

    # Create collection for usable IP addresses
    $usableIPs = @()

    # Generate usable IP addresses between network and broadcast
    for ($ip = $networkAddress + 1; $ip -lt $broadcastAddress; $ip++) {
        $usableIPs += [System.Net.IPAddress]::new([BitConverter]::GetBytes($ip)).ToString()
    }

    # Include network and broadcast address if the switch is set
    if ($IncludeNetwork) {
        $usableIPs = ,([System.Net.IPAddress]::new([BitConverter]::GetBytes($networkAddress)).ToString()) + $usableIPs + ,([System.Net.IPAddress]::new([BitConverter]::GetBytes($broadcastAddress)).ToString())
    }

    # Return the usable IP addresses
    return $usableIPs
}