<#
.SYNOPSIS
    Enumerates hosts in an IPv4 subnet.

.DESCRIPTION
    Returns an array of string representations of all usable host IP addresses in a specified IPv4 subnet, according to the provided subnet address and CIDR prefix length.
    Validates parameters rigorously, including network/boundary checks, and supports optional inclusion of network and broadcast addresses.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.10.0' -CidrPrefix 24
    # Returns all usable host IPs in 192.168.10.0/24

.EXAMPLE
    @{SubnetAddress='10.0.0.0';CidrPrefix=22} | Get-SubnetHost
    # Demonstrates pipeline by property name.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.32.0' -CidrPrefix 20 -IncludeNetwork
    # Returns all IPs including the network and broadcast.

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
        [ValidatePattern('^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$')]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$CidrPrefix,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )
    process {
        # Validate IPv4 address octets
        $octets = $SubnetAddress -split '\.'
        if ($octets.Length -ne 4 -or $octets | Where-Object { $_ -gt 255 -or $_ -lt 0 }) {
            throw "Invalid IPv4 address format."
        }
        
        # Convert CIDR prefix to mask (as uint32)
        $mask = ([uint32]0xFFFFFFFF) -shl (32 - $CidrPrefix) -shr (32 - $CidrPrefix)
        # Inline comment: ^ forms subnet mask by shifting out host bits.

        # Get subnet address as uint32
        $ipNum = ($octets | ForEach-Object {$i = 24 - ($_ * 8); [uint32]([byte]$_) -shl $i} | Measure-Object -Sum).Sum
        $ipNum = $null
        $ipNum = [uint32]( ($octets[0] -as [byte]) -shl 24 `
                        -bor (($octets[1] -as [byte]) -shl 16) `
                        -bor (($octets[2] -as [byte]) -shl 8) `
                        -bor ($octets[3] -as [byte]) )
        
        # Inline comment: ^ Builds IP int from octets, bitwise.

        # Calculate network base
        $network = $ipNum -band $mask
        # Inline: Applies mask to ip to get network address

        # Confirm subnet address is network boundary
        if ($ipNum -ne $network) {
            throw "SubnetAddress is not the network boundary for this mask."
        }

        # Determine address range
        $hostBits = 32 - $CidrPrefix
        $total = [uint32](1 -shl $hostBits)
        $total = [uint32](0x1 -shl $hostBits)
        $total = [uint32][math]::Pow(2,$hostBits)
        # Inline: Number of addresses in /CIDR
        $broadcast = $network + $total - 1
        # Inline: Broadcast is last address in subnet

        # Compose all host IPs
        $rangeStart = if ($hostBits -ne 0) { $network + 1 } else { $network }
        $rangeEnd   = if ($hostBits -ne 0) { $broadcast - 1 } else { $broadcast }
        $hosts = @()
        for ($i = $rangeStart; $i -le $rangeEnd; $i++) {
            $hosts += [System.Net.IPAddress]::new($i).ToString()
        }
        
        if ($IncludeNetwork) {
            $networkStr = [System.Net.IPAddress]::new($network).ToString()
            $broadcastStr = [System.Net.IPAddress]::new($broadcast).ToString()
            $hosts = ,$networkStr + $hosts + $broadcastStr
        }

        return $hosts
    }
}
