function Get-Ipv4SubnetHostAddress {
    <#
    .SYNOPSIS
    Gets the host IPv4 addresses for a subnet defined by a subnet boundary address and CIDR prefix length.

    .DESCRIPTION
    Computes the usable host addresses for an IPv4 subnet using CIDR notation.

    The function validates:
    - The CIDR prefix length is between 0 and 32.
    - The IPv4 address is syntactically valid.
    - The IPv4 address provided is the subnet boundary (network) address for the given prefix.

    By default, the function returns only host addresses (excluding network and broadcast).
    Use -IncludeNetwork to include the network address (prepended) and broadcast address (appended)
    in the returned [string[]].

    Implementation notes:
    - Subnet math is performed with [uint32] operands only.
    - No bare hex literals are used.

    .EXAMPLE
    Get-Ipv4SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24

    Returns the usable host addresses for 192.168.10.0/24 (192.168.10.1 through 192.168.10.254).

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-Ipv4SubnetHostAddress

    Demonstrates pipeline input by property name. Returns 10.0.0.1 and 10.0.0.2.

    .EXAMPLE
    Get-Ipv4SubnetHostAddress -SubnetAddress '172.16.0.0' -PrefixLength 16 -IncludeNetwork

    Returns the host addresses for 172.16.0.0/16 plus includes the network address first and the
    broadcast address last.

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter()]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Precompute constants as [uint32] (no bare hex literals).
        $Script:Uint32Max = [uint32][int64]::MaxValue  # Int64::MaxValue == 0x7FFFFFFFFFFFFFFF; cast yields 0xFFFFFFFF
        $Script:ShiftMask = [uint32]31
    }

    process {
        # Parse and validate IPv4 address.
        $ip = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ip)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }

        if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address is not IPv4: '$SubnetAddress'."
        }

        # Convert to [uint32] (network byte order -> host-independent for our own bitwise representation).
        $ipBytes = $ip.GetAddressBytes()
        if ($ipBytes.Count -ne 4) {
            throw "Invalid IPv4 address bytes for '$SubnetAddress'."
        }

        # Assemble IPv4 into a [uint32] big-endian value.
        # Bitwise subnet-math line: shift-and-or each octet into a 32-bit value.
        $ipUint32 = (
            ([uint32]$ipBytes[0] -shl 24) -bor
            ([uint32]$ipBytes[1] -shl 16) -bor
            ([uint32]$ipBytes[2] -shl 8)  -bor
            ([uint32]$ipBytes[3])
        )

        # Build subnet mask for PrefixLength.
        # Bitwise subnet-math line: prefix 0 => 0; prefix 32 => all-ones; otherwise leftmost PrefixLength bits set.
        [uint32]$mask = 0
        if ($PrefixLength -eq 0) {
            $mask = [uint32]0
        }
        elseif ($PrefixLength -eq 32) {
            $mask = $Script:Uint32Max
        }
        else {
            # Use only [uint32] for operands; avoid bare hex.
            $hostBits = [uint32](32 - $PrefixLength)
            # Bitwise subnet-math line: all-ones shifted left by hostBits yields the mask.
            $mask = ($Script:Uint32Max -shl [int]$hostBits)
        }

        # Compute network and broadcast.
        # Bitwise subnet-math line: network = ip & mask.
        $networkUint32 = ([uint32]$ipUint32 -band [uint32]$mask)

        # Bitwise subnet-math line: inverseMask = (~mask) as uint32 (no -bnot 0); use XOR with all-ones.
        $inverseMask = ([uint32]$mask -bxor $Script:Uint32Max)

        # Bitwise subnet-math line: broadcast = network | inverseMask.
        $broadcastUint32 = ([uint32]$networkUint32 -bor [uint32]$inverseMask)

        # Validate that the provided address is the subnet boundary (network address).
        if ([uint32]$ipUint32 -ne [uint32]$networkUint32) {
            $networkString = [System.Net.IPAddress]::new([byte[]]@(
                [byte]([uint32]$networkUint32 -shr 24),
                [byte](([uint32]$networkUint32 -shr 16) -band 255),
                [byte](([uint32]$networkUint32 -shr 8)  -band 255),
                [byte]([uint32]$networkUint32 -band 255)
            )).ToString()

            throw "SubnetAddress '$SubnetAddress' is not on the subnet boundary for /$PrefixLength. Expected network address: $networkString."
        }

        # Determine host range.
        $results = New-Object System.Collections.Generic.List[string]

        # Convert uint32 -> IPAddress string helper.
        $toIpString = {
            param([uint32]$Value)

            # Bitwise subnet-math line: extract bytes by shifting and masking.
            $bytes = [byte[]]@(
                [byte]([uint32]$Value -shr 24),
                [byte](([uint32]$Value -shr 16) -band 255),
                [byte](([uint32]$Value -shr 8)  -band 255),
                [byte]([uint32]$Value -band 255)
            )

            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add((& $toIpString -Value $networkUint32))
        }

        # For /31 and /32 there are no usable host addresses (RFC 950 host model).
        # /0 also has too many addresses to enumerate; treat like other masks but it will be enormous.
        # We will still generate based on numeric range; callers should avoid overly large subnets.
        if ($PrefixLength -le 30) {
            # Bitwise subnet-math line: firstHost = network + 1; lastHost = broadcast - 1.
            $firstHost = [uint32]($networkUint32 + 1)
            $lastHost = [uint32]($broadcastUint32 - 1)

            for ([uint32]$i = [uint32]$firstHost; $i -le [uint32]$lastHost; $i = [uint32]($i + 1)) {
                $results.Add((& $toIpString -Value $i))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add((& $toIpString -Value $broadcastUint32))
        }

        # Return [string[]].
        $results.ToArray()
    }
}
