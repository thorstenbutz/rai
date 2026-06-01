function Get-SubnetHostAddress {
<#
.SYNOPSIS
    Enumerates all host IP addresses within an IPv4 subnet.

.DESCRIPTION
    Given an IPv4 subnet address and a CIDR prefix length, Get-SubnetHostAddress
    calculates and returns every usable host address in that subnet as an array
    of strings, excluding the network address and broadcast address by default.

    Use the -IncludeNetwork switch to prepend the network address and append the
    broadcast address to the returned array, producing the full range of addresses
    from network through broadcast.

    All subnet boundary arithmetic is performed with bitwise operations on [uint32]
    operands to ensure correct unsigned 32-bit behaviour on all PowerShell 5.1+
    platforms.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet (e.g. '192.168.1.0').
    Must be a syntactically valid IPv4 address and must sit exactly on the subnet
    boundary implied by PrefixLength (i.e. the host bits must all be zero).

.PARAMETER PrefixLength
    The CIDR prefix length (0–32) that defines the subnet mask.
    Values outside 0–32 are rejected.

.PARAMETER IncludeNetwork
    When specified, the network address is prepended and the broadcast address is
    appended to the output array so the full address range is returned.

.EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '10.0.0.0' -PrefixLength 29

    Returns the six usable host addresses in the /29 subnet:
        10.0.0.1
        10.0.0.2
        10.0.0.3
        10.0.0.4
        10.0.0.5
        10.0.0.6

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '172.16.4.0'; PrefixLength = 30 } |
        Get-SubnetHostAddress -IncludeNetwork

    Pipes an object with matching property names and includes the network and
    broadcast addresses in the output:
        172.16.4.0
        172.16.4.1
        172.16.4.2
        172.16.4.3

.EXAMPLE
    @(
        [PSCustomObject]@{ SubnetAddress = '192.168.10.0'; PrefixLength = 28 }
        [PSCustomObject]@{ SubnetAddress = '192.168.20.0'; PrefixLength = 28 }
    ) | Get-SubnetHostAddress

    Pipes multiple subnet objects through the pipeline, returning all usable host
    addresses from each /28 subnet in sequence (14 hosts per subnet, 28 total).

.LINK
    https://www.rfc-editor.org/rfc/rfc950   (Internet Standard Subnetting Procedure)

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  (Variable Length Subnet Table For IPv4)

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  (Classless Inter-domain Routing — CIDR)
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        # IPv4 network address string, e.g. '192.168.0.0'
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $SubnetAddress,

        # CIDR prefix length in the range 0–32
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $PrefixLength,

        # Prepend network address and append broadcast address to the output
        [Parameter()]
        [switch] $IncludeNetwork
    )

    process {
        #region --- Input validation ---

        # Validate CIDR prefix length is within the legal 0–32 range
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is invalid. Value must be between 0 and 32 inclusive."
        }

        # Attempt to parse the supplied string as an IPv4 address
        $parsedIP = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedIP)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        # Reject anything that is not an IPv4 (InterNetwork) address family
        if ($parsedIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address."
        }

        #endregion

        #region --- Subnet boundary arithmetic (all operands cast to [uint32]) ---

        # Convert the 4-byte big-endian array to a host-order [uint32] integer.
        # GetAddressBytes() returns bytes in network (big-endian) order: index 0 is
        # the most-significant octet, so we shift each byte into its correct position.
        [byte[]] $octets  = $parsedIP.GetAddressBytes()
        [uint32] $ipInt   = ([uint32]$octets[0] -shl 24) -bor  # MSB → bits 31-24
                            ([uint32]$octets[1] -shl 16) -bor  # bits 23-16
                            ([uint32]$octets[2] -shl  8) -bor  # bits 15-8
                             [uint32]$octets[3]                 # LSB → bits 7-0

        # Build the subnet mask: shift the all-ones 32-bit value right by the number
        # of host bits, then cast back to [uint32] to keep unsigned semantics.
        # For a /24 this gives 0xFFFFFF00; for /0 the mask is 0x00000000.
        [uint32] $hostBits = [uint32](32 - $PrefixLength)
        [uint32] $mask     = if ($PrefixLength -eq 0) {
                                 [uint32]0                              # /0 — no network bits
                             } else {
                                 # Left-shift 1 into the sign bit position then subtract 1
                                 # to form a run of $PrefixLength ones, then shift to MSB end.
                                 # Equivalent to: all-ones >> hostBits, done unsigned.
                                 [uint32](([uint32]::MaxValue) -shl $hostBits)
                             }

        # Derive the network address by ANDing the IP with the mask.
        # Any host bits in the supplied address are zeroed here.
        [uint32] $networkInt   = $ipInt -band $mask   # host bits → 0

        # Derive broadcast by ORing the network address with the inverted mask
        # (the host-bits mask).  We compute the host mask as the bitwise complement
        # of $mask, constrained to 32 bits via -band [uint32]::MaxValue.
        [uint32] $hostMask     = $mask -bxor [uint32]::MaxValue   # invert all 32 bits
        [uint32] $broadcastInt = $networkInt -bor $hostMask        # host bits → 1

        # Verify the caller-supplied address lies exactly on the subnet boundary,
        # i.e. the host portion of the address must be all zeros.
        if ($ipInt -ne $networkInt) {
            throw (
                "SubnetAddress '$SubnetAddress' does not lie on the /$PrefixLength " +
                "subnet boundary. The network address for this prefix is " +
                "'$(ConvertTo-DottedDecimal $networkInt)'."
            )
        }

        #endregion

        #region --- Address enumeration ---

        # Collect output addresses into a generic list for efficient appending
        $addressList = [System.Collections.Generic.List[string]]::new()

        # Optionally prepend the network address (first address in block)
        if ($IncludeNetwork) {
            $addressList.Add((ConvertTo-DottedDecimal $networkInt))
        }

        # Enumerate host addresses: everything strictly between network and broadcast.
        # For /31 and /32 there are no addresses in this open range; the loop body
        # simply never executes, which is the correct RFC 3021 / RFC 1122 behaviour
        # (host enumeration is left to the caller's discretion for those prefixes).
        [uint32] $current = $networkInt + [uint32]1   # first host address
        while ($current -lt $broadcastInt) {
            $addressList.Add((ConvertTo-DottedDecimal $current))
            $current = $current + [uint32]1           # advance to next host address
        }

        # Optionally append the broadcast address (last address in block)
        if ($IncludeNetwork) {
            $addressList.Add((ConvertTo-DottedDecimal $broadcastInt))
        }

        #endregion

        # Emit the result as [string[]] per the declared OutputType
        [string[]] $addressList.ToArray()
    }
}

#region --- Private helper ---

function ConvertTo-DottedDecimal {
<#
.SYNOPSIS
    Converts a [uint32] host-order IP integer to a dotted-decimal string.
#>
    param ([uint32] $IntAddress)

    # Extract each octet by masking the relevant 8 bits and shifting to the LSB end,
    # then format as the familiar dotted-decimal notation used by [System.Net.IPAddress].
    [uint32] $o1 = ($IntAddress -shr 24) -band [uint32]255   # most-significant octet
    [uint32] $o2 = ($IntAddress -shr 16) -band [uint32]255
    [uint32] $o3 = ($IntAddress -shr  8) -band [uint32]255
    [uint32] $o4 =  $IntAddress          -band [uint32]255   # least-significant octet

    # Use [System.Net.IPAddress]::new() to guarantee RFC-compliant string rendering
    [System.Net.IPAddress]::new(
        [byte[]]@([byte]$o1, [byte]$o2, [byte]$o3, [byte]$o4)
    ).ToString()
}

#endregion
