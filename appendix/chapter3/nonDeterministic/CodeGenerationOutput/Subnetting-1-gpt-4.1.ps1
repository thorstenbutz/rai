<#
.SYNOPSIS
    Gets all usable IPv4 host addresses in a given subnet.

.DESCRIPTION
    This advanced function returns all IPv4 host addresses from a specified subnet and CIDR prefix length,
    excluding the network and broadcast addresses by default. Use -IncludeNetwork to include those boundaries.
    The function validates input, ensures boundary alignment, and generates addresses via bitwise arithmetic.

.EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24
    # Returns all usable host addresses in 192.168.10.0/24.

.EXAMPLE
    @{SubnetAddress='10.0.0.0'; PrefixLength=30} | Get-SubnetHostAddress
    # Example of pipeline input using property names.

.EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '172.16.16.0' -PrefixLength 20 -IncludeNetwork
    # Includes both network and broadcast addresses in the result.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHostAddress {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )
    begin {}
    process {
        # Validate IPv4 format
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]([System.Net.IPAddress]$null))) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }
        $ipv4Bytes = $SubnetAddress -split '\.' | ForEach-Object { [byte]$_ }
        if ($ipv4Bytes.Count -ne 4) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }
        # Convert subnet address to [uint32] for bitwise math
        $subnetUint = [uint32]($ipv4Bytes[0] -shl 24 -bor $ipv4Bytes[1] -shl 16 -bor $ipv4Bytes[2] -shl 8 -bor $ipv4Bytes[3])
        # Create subnet mask
        $mask = if ($PrefixLength -eq 0) { [uint32]0 } else { (([uint32]0xFFFFFFFF -shr (32 - $PrefixLength)) -shl (32 - $PrefixLength)) }
        # Check network boundary (bitwise)
        if (($subnetUint -band $mask) -ne $subnetUint) {
            throw "SubnetAddress '$SubnetAddress' does not match the prefix length /$PrefixLength network boundary."
        }
        # Calculate broadcast address
        $broadcastUint = $subnetUint -bor (-bnot $mask -band 0xFFFFFFFF) # mask wildcards
        # Count total host addresses (subtract 2 for network/broadcast when possible)
        $totalHosts = [math]::Pow(2, 32 - $PrefixLength)
        $hosts = @()
        $hostStart = $subnetUint
        $hostEnd = $broadcastUint
        if (-not $IncludeNetwork) {
            if ($totalHosts -gt 2) {
                $hostStart++       # Skip network
                $hostEnd--         # Skip broadcast
            } else {
                # /31 or /32 has no usable hosts
                return @()
            }
        }
        for ($ip = $hostStart; $ip -le $hostEnd; $ip++) {
            # Convert each host back to dotted decimal string
            $octet1 = ($ip -shr 24) -band 0xFF
            $octet2 = ($ip -shr 16) -band 0xFF
            $octet3 = ($ip -shr 8) -band 0xFF
            $octet4 = $ip -band 0xFF
            $address = [System.Net.IPAddress]::new(@($octet1, $octet2, $octet3, $octet4)).ToString()
            $hosts += $address
        }
        return $hosts
    }
    end {}
}
