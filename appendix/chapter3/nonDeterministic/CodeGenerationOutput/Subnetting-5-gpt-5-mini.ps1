function Get-SubnetHosts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$IPv4,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, Position = 1)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter()]
        [switch]$IncludeNetwork
    )

    <#
    .SYNOPSIS
    Enumerates IPv4 host addresses for a given subnet (CIDR).

    .DESCRIPTION
    Get-SubnetHosts calculates the host addresses inside an IPv4 subnet given a subnet address and CIDR prefix length.
    The function validates the IPv4 input, verifies the prefix is within 0..32 and ensures the provided IPv4 address
    is the network boundary for the specified prefix. It returns an array of IPv4 strings (System.Net.IPAddress::ToString()).
    By default the returned list contains only host addresses (network and broadcast are excluded). Use -IncludeNetwork
    to include the network address as the first element and the broadcast address as the last element.

    .LINK
    https://tools.ietf.org/html/rfc950
    https://tools.ietf.org/html/rfc1878
    https://tools.ietf.org/html/rfc4632

    .EXAMPLE
    # Basic usage: list hosts for 192.0.2.0/29
    Get-SubnetHosts -IPv4 '192.0.2.0' -PrefixLength 29

    .EXAMPLE
    # Pipeline by property name: objects with IPv4 and PrefixLength properties
    @{ IPv4 = '198.51.100.0'; PrefixLength = 30 } | Get-SubnetHosts

    .EXAMPLE
    # Include the network and broadcast addresses in the same returned array
    Get-SubnetHosts -IPv4 '203.0.113.0' -PrefixLength 29 -IncludeNetwork
    #
    # The function follows PowerShell 5.1+ conventions and MS-approved verb usage (Get-*).
    #>

    begin {
        # Helper: convert dotted-quad string to uint32 (network byte order)
        function Convert-IPv4ToUInt32 {
            param([string]$addrStr)
            [System.Net.IPAddress] $ip
            if (-not [System.Net.IPAddress]::TryParse($addrStr, [ref]$ip)) {
                throw "Invalid IPv4 address format: '$addrStr'"
            }
            if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
                throw "Address is not IPv4: '$addrStr'"
            }

            $bytes = $ip.GetAddressBytes()
            # Compose uint32 from bytes in network (big-endian) order
            $u0 = [uint32]$bytes[0]
            $u1 = [uint32]$bytes[1]
            $u2 = [uint32]$bytes[2]
            $u3 = [uint32]$bytes[3]

            # shift/OR to build 32-bit value (cast operands to [uint32])
            $val = ([uint32]$u0 -shl ([uint32]24)) -bor
                   ([uint32]$u1 -shl ([uint32]16)) -bor
                   ([uint32]$u2 -shl ([uint32]8))  -bor
                   ([uint32]$u3)

            return [uint32]$val
        }

        # Helper: convert uint32 (network byte order) to IPv4 string via IPAddress
        function Convert-UInt32ToIPv4String {
            param([uint32]$val)
            # Extract bytes (cast operands to [uint32]) and mask with decimal 255
            $b0 = [byte](([uint32]($val -shr ([uint32]24))) -band ([uint32]255))
            $b1 = [byte](([uint32]($val -shr ([uint32]16))) -band ([uint32]255))
            $b2 = [byte](([uint32]($val -shr ([uint32]8)))  -band ([uint32]255))
            $b3 = [byte](([uint32]$val)                        -band ([uint32]255))

            $addr = [System.Net.IPAddress]::new([byte[]]($b0,$b1,$b2,$b3))
            return $addr.ToString()
        }
    }

    process {
        # Validate prefix (attribute ValidateRange enforces 0..32) but ensure integer semantics
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength must be between 0 and 32 (received: $PrefixLength)"
        }

        # Parse and validate IPv4, convert to uint32
        $addrUInt = Convert-IPv4ToUInt32 -addrStr $IPv4

        # Compute netmask as uint32. We avoid bare hex literals and -bnot 0.
        if ($PrefixLength -eq 0) {
            $netmask = [uint32]0
        }
        else {
            # Create p ones: (2^p - 1) then shift left by (32 - p) to place them in high-order bits
            # Cast operands to [uint32] for bitwise ops
            $ones = [uint32]([math]::Pow(2, [uint32]$PrefixLength) - 1)
            # Shift left to form the netmask (high-order bits set)
            $netmask = [uint32]($ones -shl ([uint32](32 - $PrefixLength)))  # bitwise: ones << (32-p)
        }

        # Host mask = (2^32 - 1) - netmask; avoiding -bnot and hex literals
        $allOnes = [uint32]([math]::Pow(2,32) - 1)
        $hostmask = [uint32]($allOnes - $netmask)  # bitwise complement of netmask within 32 bits

        # Verify that the provided IPv4 is the subnet/network boundary: addr & netmask == addr
        $networkUInt = [uint32]($addrUInt -band $netmask)  # bitwise AND to compute network base
        if ($networkUInt -ne $addrUInt) {
            throw "Provided IPv4 address '$IPv4' is not the network boundary for prefix /$PrefixLength"
        }

        # Compute broadcast = network + hostmask
        $broadcastUInt = [uint32]($networkUInt + $hostmask)  # addition within 32-bit

        # Compute host start/end excluding network and broadcast
        # For prefixes >=31 there are no host addresses under the 'exclude network and broadcast' rule
        if ($PrefixLength -ge 31) {
            $hosts = @()
        }
        else {
            $firstHost = [uint32]($networkUInt + [uint32]1)
            $lastHost  = [uint32]($broadcastUInt - [uint32]1)

            $count = [uint32]([uint64]$lastHost - [uint64]$firstHost + 1)
            $hosts = New-Object System.Collections.Generic.List[string] ($count)

            for ($u = $firstHost; $u -le $lastHost; $u = [uint32]($u + [uint32]1)) {
                $hosts.Add((Convert-UInt32ToIPv4String -val $u))
            }
        }

        # If IncludeNetwork switch specified, prepend network and append broadcast in same array
        if ($IncludeNetwork) {
            $outList = New-Object System.Collections.Generic.List[string]
            $outList.Add((Convert-UInt32ToIPv4String -val $networkUInt))
            $hosts | ForEach-Object { $outList.Add($_) }
            $outList.Add((Convert-UInt32ToIPv4String -val $broadcastUInt))

            # Output as string[]
            ,($outList.ToArray())
        }
        else {
            # Output hosts-only as string[]
            ,($hosts.ToArray())
        }
    }
}

# End of script
