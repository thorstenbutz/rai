function Get-IPv4SubnetHostAddress {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a given subnet.

    .DESCRIPTION
    Get-IPv4SubnetHostAddress calculates the network and broadcast addresses for an IPv4 subnet expressed
    as a subnet (network) address and a CIDR prefix length. It returns the usable host addresses only
    (excluding the network and broadcast addresses). Optionally, it can include the network and broadcast
    addresses at the beginning and end of the output.

    The function validates:
    - Prefix length is in the range 0..32
    - SubnetAddress is a valid IPv4 address
    - SubnetAddress is aligned to the subnet boundary for the given prefix (i.e., host bits are zero)

    All subnet math is performed using [uint32] values and bitwise operations.

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns all usable host addresses in 192.168.1.0/24 (192.168.1.1 through 192.168.1.254).

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHostAddress

    Demonstrates pipeline binding by property name. Returns usable host addresses in 10.0.0.0/30.

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '172.16.0.0' -PrefixLength 16 -IncludeNetwork

    Returns all usable host addresses, with the network address prepended and the broadcast address appended.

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
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    begin {
        # Precompute constants used in bitwise math without bare hex literals.
        $byteShift24 = 24
        $byteShift16 = 16
        $byteShift08 = 8

        $uint32AllOnes = [uint32]::MaxValue
        $uint32Zero = [uint32]0
        $uint32One = [uint32]1
    }

    process {
        # Validate and parse IPv4 address.
        $ip = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ip)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address."
        }

        $octets = $ip.GetAddressBytes()
        if ($octets.Count -ne 4) {
            throw "SubnetAddress '$SubnetAddress' does not contain 4 octets."
        }

        # Convert dotted-quad bytes to [uint32] (network byte order -> integer).
        $ipUint32 = (
            ([uint32]$octets[0] -shl $byteShift24) -bor
            ([uint32]$octets[1] -shl $byteShift16) -bor
            ([uint32]$octets[2] -shl $byteShift08) -bor
            ([uint32]$octets[3])
        )

        # Build subnet mask as [uint32] using bitwise shifts; no bare hex literals.
        # PrefixLength 0 => mask 0x00000000; PrefixLength 32 => mask 0xFFFFFFFF.
        $maskUint32 = if ($PrefixLength -eq 0) {
            $uint32Zero
        }
        elseif ($PrefixLength -eq 32) {
            $uint32AllOnes
        }
        else {
            # Left shift all-ones to create a mask, then keep it as [uint32].
            ([uint32]($uint32AllOnes -shl (32 - $PrefixLength)))
        }

        # Ensure SubnetAddress is aligned to the subnet boundary: host bits must be zero.
        # NetworkAddress = IP & Mask; alignment requires (IP == NetworkAddress).
        $networkUint32 = [uint32]($ipUint32 -band $maskUint32) # bitwise AND to derive network address
        if ($networkUint32 -ne $ipUint32) {
            $networkIp = [System.Net.IPAddress]::new([byte[]]@(
                [byte](($networkUint32 -shr $byteShift24) -band [uint32]255),
                [byte](($networkUint32 -shr $byteShift16) -band [uint32]255),
                [byte](($networkUint32 -shr $byteShift08) -band [uint32]255),
                [byte]($networkUint32 -band [uint32]255)
            ))

            throw "SubnetAddress '$SubnetAddress' is not on a subnet boundary for /$PrefixLength. Expected '$($networkIp.ToString())'."
        }

        # Wildcard mask is the bitwise NOT of the subnet mask.
        $wildcardUint32 = [uint32]($uint32AllOnes -bxor $maskUint32) # XOR with all-ones equals NOT for uint32

        # Broadcast address = Network | Wildcard.
        $broadcastUint32 = [uint32]($networkUint32 -bor $wildcardUint32) # bitwise OR to set all host bits

        # Determine first/last usable host range.
        # For /31 and /32 there are no usable hosts when excluding network/broadcast.
        if ($PrefixLength -ge 31) {
            if ($IncludeNetwork.IsPresent) {
                # Still return boundaries (which may be identical for /32).
                $networkOut = [System.Net.IPAddress]::new([byte[]]@(
                    [byte](($networkUint32 -shr $byteShift24) -band [uint32]255),
                    [byte](($networkUint32 -shr $byteShift16) -band [uint32]255),
                    [byte](($networkUint32 -shr $byteShift08) -band [uint32]255),
                    [byte]($networkUint32 -band [uint32]255)
                )).ToString()

                $broadcastOut = [System.Net.IPAddress]::new([byte[]]@(
                    [byte](($broadcastUint32 -shr $byteShift24) -band [uint32]255),
                    [byte](($broadcastUint32 -shr $byteShift16) -band [uint32]255),
                    [byte](($broadcastUint32 -shr $byteShift08) -band [uint32]255),
                    [byte]($broadcastUint32 -band [uint32]255)
                )).ToString()

                # Maintain "prepend network, append broadcast" ordering.
                return @($networkOut, $broadcastOut)
            }

            return @()
        }

        $firstHostUint32 = [uint32]($networkUint32 + $uint32One)   # first host = network + 1
        $lastHostUint32 = [uint32]($broadcastUint32 - $uint32One)  # last host  = broadcast - 1

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $results.Add(
                [System.Net.IPAddress]::new([byte[]]@(
                    [byte](($networkUint32 -shr $byteShift24) -band [uint32]255),
                    [byte](($networkUint32 -shr $byteShift16) -band [uint32]255),
                    [byte](($networkUint32 -shr $byteShift08) -band [uint32]255),
                    [byte]($networkUint32 -band [uint32]255)
                )).ToString()
            )
        }

        for ($current = $firstHostUint32; $current -le $lastHostUint32; $current = [uint32]($current + $uint32One)) {
            # Convert [uint32] back to IPv4 dotted-quad bytes.
            $results.Add(
                [System.Net.IPAddress]::new([byte[]]@(
                    [byte](($current -shr $byteShift24) -band [uint32]255),
                    [byte](($current -shr $byteShift16) -band [uint32]255),
                    [byte](($current -shr $byteShift08) -band [uint32]255),
                    [byte]($current -band [uint32]255)
                )).ToString()
            )
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add(
                [System.Net.IPAddress]::new([byte[]]@(
                    [byte](($broadcastUint32 -shr $byteShift24) -band [uint32]255),
                    [byte](($broadcastUint32 -shr $byteShift16) -band [uint32]255),
                    [byte](($broadcastUint32 -shr $byteShift08) -band [uint32]255),
                    [byte]($broadcastUint32 -band [uint32]255)
                )).ToString()
            )
        }

        return $results.ToArray()
    }
}
