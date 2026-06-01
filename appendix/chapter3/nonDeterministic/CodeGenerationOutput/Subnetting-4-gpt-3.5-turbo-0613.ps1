<#
.SYNOPSIS
    Generates a list of usable IP addresses within a specified IPv4 subnet.
.DESCRIPTION
    This advanced function performs subnet calculations, validating the CIDR prefix length and returning the valid host addresses. It can also include network and broadcast addresses if specified.
.PARAMETER SubnetAddress
    The IPv4 subnet address in CIDR notation (e.g., 192.168.1.0).
.PARAMETER PrefixLength
    The CIDR prefix length (0-32) indicating the subnet mask.
.PARAMETER IncludeNetwork
    Switch to indicate whether to include the network and broadcast addresses in the output.
.EXAMPLE
    Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns all usable IP addresses in the subnet 192.168.1.0/24.
.EXAMPLE
    '192.168.1.0','10.0.0.0' | Get-SubnetHosts -PrefixLength 24

    Returns usable IP addresses for both subnets provided in the pipeline.
.EXAMPLE
    Get-SubnetHosts -SubnetAddress '10.0.0.0' -PrefixLength 8 -IncludeNetwork

    Returns all usable IP addresses including the network address for 10.0.0.0/8.
.LINK
    https://tools.ietf.org/html/rfc950
    https://tools.ietf.org/html/rfc1878
    https://tools.ietf.org/html/rfc4632
#>

function Get-SubnetHosts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [string]$SubnetAddress,
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [int]$PrefixLength,
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 address
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        # Validate CIDR range (0-32)
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "Prefix length must be between 0 and 32"
        }

        # Convert subnet address to uint32 for bitwise operations
        $ipBytes = [System.Net.IPAddress]::Parse($SubnetAddress).GetAddressBytes()
        $subnetMask = [uint32]0 -bor ($PrefixLength -gt 0 ? ((-shl (32 - $PrefixLength) -band 0xFFFFFFFF)) : 0)

        # Calculate network address
        $networkAddress = [uint32]($ipBytes[0]) -shl 24 -bor [uint32]($ipBytes[1]) -shl 16 -bor [uint32]($ipBytes[2]) -shl 8 -bor [uint32]($ipBytes[3])
        $networkAddress = $networkAddress -band $subnetMask

        # Calculate broadcast address
        $broadcastAddress = $networkAddress -bor (-bnot $subnetMask)

        # Calculate usable addresses
        $firstUsable = $networkAddress + 1
        $lastUsable = $broadcastAddress - 1

        # Prepare output list
        $ipList = @()
        for ($ip = $firstUsable; $ip -le $lastUsable; $ip++) {
            $ipList += [System.Net.IPAddress]::new($ip).ToString()
        }

        # Include network and broadcast if requested
        if ($IncludeNetwork) {
            $ipList = ,([System.Net.IPAddress]::new($networkAddress).ToString()) + $ipList + ,([System.Net.IPAddress]::new($broadcastAddress).ToString())
        }

        return $ipList
    }
}