' <#
# .SYNOPSIS
# Generates a list of usable IP addresses within a given IPv4 subnet.
#
# .DESCRIPTION
# This advanced function accepts an IPv4 subnet address and a CIDR prefix length, validates them,
# and returns the usable host addresses within that subnet. The function can also include network
# and broadcast addresses in the output if specified. The function ensures input validity and is
# suitable for use within scripts and pipelines.
#
# .PARAMETER SubnetAddress
# The IPv4 subnet address in standard CIDR notation (e.g., 192.168.1.0).
#
# .PARAMETER PrefixLength
# The CIDR prefix length (0-32) specifying the size of the subnet.
#
# .PARAMETER IncludeNetwork
# Switch to include the network and broadcast addresses in the output array.
#
# .EXAMPLE
# Get-SubnetAddresses -SubnetAddress '192.168.1.0' -PrefixLength 24
# This command returns the usable addresses in the 192.168.1.0/24 subnet.
#
# .EXAMPLE
# '192.168.1.0/24' | Get-SubnetAddresses
# This command shows how to use the function with pipeline input using the full CIDR notation.
#
# .EXAMPLE
# Get-SubnetAddresses -SubnetAddress '192.168.1.0' -PrefixLength 24 -IncludeNetwork
# This command returns all addresses including the network and broadcast addresses in the subnet.
#
# .LINK
# RFC 950, RFC 1878, RFC 4632
# #>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [ValidatePattern('^((25[0-5]|(2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(25[0-5]|(2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])|\*))$')]
    [string]$SubnetAddress,

    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [ValidateRange(0, 32)]
    [int]$PrefixLength,

    [switch]$IncludeNetwork
)

begin {
    # Convert subnet address to a uint32
    [uint32]$subnetMask = (0xFFFFFFFF -shl (32 - $PrefixLength)) -band 0xFFFFFFFF
    [uint32]$subnetAddress = [System.Net.IPAddress]::Parse($SubnetAddress).GetAddressBytes()
    [uint32]$subnetAddressUint = [BitConverter]::ToUInt32($subnetAddress, 0)
    # Calculate first host address (network address + 1)
    [uint32]$firstHost = $subnetAddressUint -band $subnetMask -bor 0x1
    # Calculate last host address (broadcast address - 1)
    [uint32]$broadcastAddress = ($subnetAddressUint -bor (-bnot $subnetMask))
    [uint32]$lastHost = $broadcastAddress -band $subnetMask -bor (-0x1)
}

process {
    # Generate usable IP addresses
    $ipAddresses = @()
    for ($i = $firstHost; $i -le $lastHost; $i++) {
        # Only consider usable addresses within the range
        if ($i -ne $subnetAddressUint -and $i -ne $broadcastAddress) {
            $ipAddresses += [System.Net.IPAddress]::new($i)
        }
    }

    # Include network and broadcast if specified
    if ($IncludeNetwork) {
        $ipAddresses = @([System.Net.IPAddress]::new($subnetAddressUint), $ipAddresses, [System.Net.IPAddress]::new($broadcastAddress))
    }

    return $ipAddresses
}
