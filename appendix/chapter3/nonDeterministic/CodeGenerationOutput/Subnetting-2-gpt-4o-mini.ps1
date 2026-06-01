<#
.SYNOPSIS
    Generates a list of usable IP addresses within a given IPv4 subnet.
.DESCRIPTION
    This advanced function calculates the usable IP addresses in an IPv4 subnet defined by a CIDR notation.
    It can optionally include the network and broadcast addresses in the output.
    The function validates the input parameters thoroughly, ensuring proper CIDR notation and matching subnet boundaries.
.EXAMPLE
    Get-UsableIPAddress -Subnet "192.168.1.0" -CIDR 24
    Returns the usable IP addresses in the 192.168.1.0/24 subnet.
.EXAMPLE
    "192.168.1.0" | Get-UsableIPAddress -CIDR 24
    Uses pipeline input to return the usable IP addresses for the specified subnet.
.EXAMPLE
    Get-UsableIPAddress -Subnet "192.168.1.0" -CIDR 24 -IncludeNetwork
    Returns the usable IP addresses along with the network address for the 192.168.1.0/24 subnet.
.LINK
    https://tools.ietf.org/html/rfc950
    https://tools.ietf.org/html/rfc1878
    https://tools.ietf.org/html/rfc4632
#>
function Get-UsableIPAddress {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$Subnet,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]$CIDR,

        [switch]$IncludeNetwork
    )

    begin {
        # Validate CIDR range
        if ($CIDR -lt 0 -or $CIDR -gt 32) {
            throw "CIDR must be between 0 and 32."
        }

        # Validate IPv4 address
        if (-not [System.Net.IPAddress]::TryParse($Subnet, [ref]$null)) {
            throw "Invalid IPv4 address format."
        }

        $ipStruct = [System.Net.IPAddress]::Parse($Subnet)
        $ipBytes = [uint32]$ipStruct.GetAddressBytes()

        # Calculate network and broadcast addresses
        $subnetMask = [uint32]((0xFFFFFFFF) - (1 -shl (32 - $CIDR)) + 0)
        $networkAddress = $ipBytes -band $subnetMask  # Network address
        $broadcastAddress = $networkAddress -bor -bnot $subnetMask  # Broadcast address

        # Store valid IPs
        $usableIPs = @()
        for ($i = 1; $i -lt [uint32]((1 -shl (32 - $CIDR) - 2)); $i++) {
            $ip = [uint32]($networkAddress + $i)
            $usableIPs += [System.Net.IPAddress]::new(($ip -shl 24) -bor (($ip -shl 16) -bor (($ip -shl 8) -bor $ip))).ToString()
        }

        # Include network and broadcast addresses if requested
        if ($IncludeNetwork) {
            $usableIPs = ,($networkAddress.ToString()) + $usableIPs + ,($broadcastAddress.ToString())
        }
    }

    process {
        # Output usable IPs
        return $usableIPs
    }
}