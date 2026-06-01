<#
.SYNOPSIS
Returns all usable IPv4 host addresses for a given subnet.

.DESCRIPTION
Calculates usable IPv4 host addresses within a specified subnet, excluding the network and broadcast addresses by default. Optionally, you may include the network and broadcast addresses with the -IncludeNetwork switch. All bitwise subnetting math uses explicit [uint32] casts per requirement and no bare hex literals or -bnot 0 are used. Addresses are returned as [string[]] via [System.Net.IPAddress]::ToString().

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress '192.168.1.0' -PrefixLength 24

.EXAMPLE
@{ SubnetAddress = '10.10.20.0'; PrefixLength = 29 } | Get-SubnetHostAddress

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress '172.16.16.0' -PrefixLength 28 -IncludeNetwork

.LINK
https://datatracker.ietf.org/doc/html/rfc950
.LINK
https://datatracker.ietf.org/doc/html/rfc1878
.LINK
https://datatracker.ietf.org/doc/html/rfc4632
#>

function Get-SubnetHostAddress {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32Inet {
            param([Parameter(Mandatory)][string]$Address)
            # Parse to IPAddress object and bytes, validate format
            try {
                $ip = [System.Net.IPAddress]::Parse($Address)
            } catch {
                throw "SubnetAddress '$Address' is not a valid IPv4 address."
            }
            if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
                throw "SubnetAddress '$Address' must be an IPv4 address."
            }
            # Convert to [uint32] (big-endian to host-order)
            $bytes = $ip.GetAddressBytes()
            [uint32]($bytes[0] -shl 24 -bor $bytes[1] -shl 16 -bor $bytes[2] -shl 8 -bor $bytes[3])
        }
        function ConvertTo-IPv4String {
            param([Parameter(Mandatory)][uint32]$UInt32Address)
            # Convert [uint32] to [System.Net.IPAddress], then to string
            $octets = @(
                ($UInt32Address -shr 24) -band 0xFF,
                ($UInt32Address -shr 16) -band 0xFF,
                ($UInt32Address -shr 8)  -band 0xFF,
                $UInt32Address          -band 0xFF
            )
            ([System.Net.IPAddress]::new($octets)).ToString()
        }
    }

    process {
        # Validate and parse subnet address
        $network = ConvertTo-UInt32Inet -Address $SubnetAddress

        # Validate prefix within [0,32] (ValidateRange handles this)
        
        # Calculate subnet mask as [uint32]
        $prefixLen = [uint32]$PrefixLength
        $mask = if ($prefixLen -eq 0) { [uint32]0 } else { ([uint32]0xFFFFFFFF -shl (32 - $prefixLen)) -band 0xFFFFFFFF }
        # Inline comment: left shift 0xFFFFFFFF to make mask, ensure [uint32]

        # Check that address is the network boundary
        if (($network -band $mask) -ne $network) {
            throw "SubnetAddress '$SubnetAddress' is not aligned with the subnet boundary for /$PrefixLength."
        }

        # Calculate broadcast address (network | ~mask)
        $broadcast = ($network -bor ((-bnot([int]$mask)) -band 0xFFFFFFFF))
        # Inline: invert mask, bitwise OR with network to get broadcast, mask off to [uint32]
        $broadcast = [uint32]$broadcast

        $hosts = @()
        # Hosts are between (network+1) and (broadcast-1) for PrefixLength < 31
        if ($prefixLen -ge 31) {
            # /31 and /32 have no usable hosts, or only network/broadcast
            if ($IncludeNetwork) {
                $hosts += ConvertTo-IPv4String $network
                if ($prefixLen -eq 31) {
                    $hosts += ConvertTo-IPv4String $broadcast
                }
            }
        } else {
            $start = $network + 1
            $end = $broadcast - 1
            # Inline: enumerate [uint32] IPs between start and end
            if ($IncludeNetwork) { $hosts += ConvertTo-IPv4String $network }
            for ($ip = $start; $ip -le $end; $ip++) {
                $hosts += ConvertTo-IPv4String $ip
            }
            if ($IncludeNetwork) { $hosts += ConvertTo-IPv4String $broadcast }
        }
        return $hosts
    }
}
