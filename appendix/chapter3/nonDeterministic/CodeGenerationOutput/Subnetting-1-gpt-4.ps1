<#
.SYNOPSIS
    Returns all usable host IP addresses in an IPv4 subnet.
.DESCRIPTION
    Computes the hosts in a given IPv4 subnet using bitwise math and returns their string representations. Optionally includes the network and broadcast addresses using the -IncludeNetwork switch. Validates that the address, prefix, and network boundary are correct.
.EXAMPLE
    Get-SubnetHost -SubnetAddress 192.168.10.0 -PrefixLength 24
    Returns all host IPs in 192.168.10.0/24, excluding network and broadcast.
.EXAMPLE
    @{ SubnetAddress = '10.5.0.0'; PrefixLength = 16 } | Get-SubnetHost
    Demonstrates property name pipeline input.
.EXAMPLE
    Get-SubnetHost -SubnetAddress 172.20.15.0 -PrefixLength 28 -IncludeNetwork
    Returns all hosts in 172.20.15.0/28, including network/broadcast addresses.
.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?:25[0-5]|2[0-4]\d|1?\d\d?)\.(?:25[0-5]|2[0-4]\d|1?\d\d?)\.(?:25[0-5]|2[0-4]\d|1?\d\d?)\.(?:25[0-5]|2[0-4]\d|1?\d\d?)$')]
        [string] $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int] $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch] $IncludeNetwork
    )

    process {
        # Helper: IPv4 string to [uint32]
        function ConvertTo-UInt32Ip ($ip) {
            $parts = $ip -split '\.' | ForEach-Object {[uint32]$_}
            return ($parts[0] -shl 24) -bor ($parts[1] -shl 16) -bor ($parts[2] -shl 8) -bor $parts[3]
        }
        # Helper: [uint32] to IPv4
        function ConvertFrom-UInt32Ip ([uint32]$ip) {
            return ([System.Net.IPAddress] $ip).ToString()
        }
        
        $subnetUInt  = ConvertTo-UInt32Ip $SubnetAddress
        $maskUInt    = if ($PrefixLength -eq 0) { 0 } else { ([uint32]0xFFFFFFFF) -shr (32 - $PrefixLength) -shl (32 - $PrefixLength) }
        # bitwise: create subnet mask by shifting ones left and right

        if ($maskUInt -eq 0 -and $PrefixLength -ne 0) { throw 'Invalid mask calculation.' }

        # Ensure address matches subnet boundary
        if (($subnetUInt -band $maskUInt) -ne $subnetUInt) { throw 'Subnet address is not on the network boundary.' }

        $hostCount = [uint32](2 ** (32 - $PrefixLength))
        if ($hostCount -lt 1) { throw 'Invalid subnet host count.' }

        $first = $subnetUInt
        $last  = $subnetUInt + $hostCount - 1
        
        $hosts = @()
        $startIdx = 1
        $endIdx = $hostCount - 2
        if ($PrefixLength -eq 32) {
            # Single host, same as network address
            $hosts = @(ConvertFrom-UInt32Ip $subnetUInt)
        } elseif ($PrefixLength -eq 31) {
            # Only two addresses, usable for point-to-point
            $hosts = @(ConvertFrom-UInt32Ip $subnetUInt, (ConvertFrom-UInt32Ip $last))
        } else {
            for ($i = $startIdx; $i -le $endIdx; $i++) {
                $ipVal = $subnetUInt + [uint32]$i
                $hosts += ConvertFrom-UInt32Ip $ipVal
            }
        }
        if ($IncludeNetwork.IsPresent) {
            # Prepend network, append broadcast
            $hosts = @(ConvertFrom-UInt32Ip $first) + $hosts + @(ConvertFrom-UInt32Ip $last)
        }
        $hosts
    }
}