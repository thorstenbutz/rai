<#
.SYNOPSIS
    Generates a list of usable IP addresses in a given IPv4 subnet.
.DESCRIPTION
    This function takes an IPv4 subnet address and CIDR prefix length, validates them,
    and returns the list of usable host IP addresses in the subnet.
    It can optionally include the network and broadcast addresses in the output.
    The function ensures that input values are valid and adhere to the CIDR notation.
    
    .LINK
    https://tools.ietf.org/html/rfc950
    https://tools.ietf.org/html/rfc1878
    https://tools.ietf.org/html/rfc4632
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string]$SubnetAddress,

    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [int]$CidrPrefixLength,

    [switch]$IncludeNetwork
)

process {
    # Validate CIDR prefix length
    if ($CidrPrefixLength -lt 0 -or $CidrPrefixLength -gt 32) {
        throw "CIDR prefix length must be between 0 and 32."
    }

    # Validate IPv4 address
    try {
        $subnet = [System.Net.IPAddress]::Parse($SubnetAddress)
    } catch {
        throw "Invalid IPv4 address format." 
    }

    # Calculate network and broadcast addresses
    $ipBytes = $subnet.GetAddressBytes() 
    # Convert IP address to uint32 for bitwise operations
    [uint32]$subnetUInt = [BitConverter]::ToUInt32($ipBytes, 0)
    # Calculate the number of addresses in the range
    $numAddresses = [uint32]::pow(2, (32 - $CidrPrefixLength))
    # Calculate network address (subnet address)
    [uint32]$networkAddress = $subnetUInt -band (-bnot ([uint32]::pow(2, $CidrPrefixLength) - 1))
    # Calculate broadcast address
    [uint32]$broadcastAddress = $networkAddress + $numAddresses - 1

    $ips = @()

    # Generate usable IP addresses
    for ($i = 1; $i -lt ($numAddresses - 1); $i++) {
        # Get the current address by adding to the network address
        $currentIpUInt = $networkAddress + $i
        $ips += [System.Net.IPAddress]::Parse([BitConverter]::GetBytes($currentIpUInt))
    }

    # Include network and broadcast addresses based on switch
    if ($IncludeNetwork) {
        $ips = @([System.Net.IPAddress]::Parse([BitConverter]::GetBytes($networkAddress))) + $ips + @([System.Net.IPAddress]::Parse([BitConverter]::GetBytes($broadcastAddress)))
    }

    # Return the final array of IP addresses as strings
    return $ips | ForEach-Object { $_.ToString() }
}