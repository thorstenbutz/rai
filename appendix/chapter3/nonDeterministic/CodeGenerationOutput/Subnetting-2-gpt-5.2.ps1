function Get-IPv4SubnetHostAddress {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a subnet.

    .DESCRIPTION
    Given an IPv4 subnet (network) address and CIDR prefix length, this advanced function calculates
    the address range using uint32 bitwise math and returns host addresses only (excluding network
    and broadcast). If -IncludeNetwork is specified, the network address is prepended and the
    broadcast address is appended to the same output array.

    Input is validated to ensure:
      * Prefix length is in the range 0..32
      * IPv4 address is valid
      * The supplied address is on the subnet boundary for the given prefix

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24

    Returns all host addresses in 192.168.10.0/24 (192.168.10.1 through 192.168.10.254).

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHostAddress

    Demonstrates pipeline binding by property name.

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '10.0.0.0' -PrefixLength 30 -IncludeNetwork

    Returns: 10.0.0.0, 10.0.0.1, 10.0.0.2, 10.0.0.3 (includes network and broadcast boundaries).

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>

    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]
        $IncludeNetwork
    )

    begin {
        # No begin initialization required.
    }

    process {
        $ip = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ip)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }

        if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address is not IPv4: '$SubnetAddress'."
        }

        # Convert IPv4 dotted quad to uint32 (network order) for bitwise math.
        $bytes = $ip.GetAddressBytes()
        $ipUInt32 = (
            ([uint32]$bytes[0] -shl 24) -bor
            ([uint32]$bytes[1] -shl 16) -bor
            ([uint32]$bytes[2] -shl 8)  -bor
            ([uint32]$bytes[3])
        )

        # Build the subnet mask: leading PrefixLength bits are 1, remaining are 0.
        $allOnes = [uint32]::MaxValue  # 0xFFFFFFFF without a hex literal
        $hostBits = [uint32](32 - $PrefixLength)

        # Shift right then left to avoid -bnot and avoid bare hex literals; stays within uint32.
        $mask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        elseif ($PrefixLength -eq 32) {
            $allOnes
        }
        else {
            # Example: /24 -> hostBits=8 -> (Max >> 8) << 8 = 255.255.255.0
            [uint32](($allOnes -shr [int]$hostBits) -shl [int]$hostBits)
        }

        # Validate subnet boundary: network = ip & mask must equal the provided address.
        $networkUInt32 = [uint32]($ipUInt32 -band $mask) # AND to zero host bits
        if ($networkUInt32 -ne $ipUInt32) {
            throw "Address '$SubnetAddress' is not a subnet boundary for /$PrefixLength."
        }

        # Compute broadcast: network | (~mask) using XOR with all-ones (no -bnot).
        $wildcard = [uint32]($mask -bxor $allOnes)             # wildcard mask (host bits = 1)
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $wildcard) # OR to set host bits

        # Determine host range (exclude network and broadcast).
        $start = [uint32]0
        $end = [uint32]0

        if ($PrefixLength -ge 31) {
            # /31 and /32 have no traditional usable host addresses under the "exclude network/broadcast" rule.
            $start = [uint32]1
            $end = [uint32]0
        }
        else {
            $start = [uint32]($networkUInt32 + [uint32]1)
            $end = [uint32]($broadcastUInt32 - [uint32]1)
        }

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $results.Add([System.Net.IPAddress]::new([byte[]]@(
                [byte]($networkUInt32 -shr 24),
                [byte]($networkUInt32 -shr 16),
                [byte]($networkUInt32 -shr 8),
                [byte]($networkUInt32)
            )).ToString())
        }

        for ($current = $start; $current -le $end; $current = [uint32]($current + [uint32]1)) {
            # Convert uint32 back to IPv4 dotted quad.
            $results.Add([System.Net.IPAddress]::new([byte[]]@(
                [byte]($current -shr 24),
                [byte]($current -shr 16),
                [byte]($current -shr 8),
                [byte]($current)
            )).ToString())
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add([System.Net.IPAddress]::new([byte[]]@(
                [byte]($broadcastUInt32 -shr 24),
                [byte]($broadcastUInt32 -shr 16),
                [byte]($broadcastUInt32 -shr 8),
                [byte]($broadcastUInt32)
            )).ToString())
        }

        # Emit as a string array (per OutputType).
        $results.ToArray()
    }
}
