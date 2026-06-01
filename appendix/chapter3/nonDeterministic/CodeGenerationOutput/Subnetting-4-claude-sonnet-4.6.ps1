function Get-IPv4SubnetHostRange {
<#
.SYNOPSIS
    Enumerates all host IP addresses within an IPv4 subnet, with optional inclusion
    of the network and broadcast boundary addresses.

.DESCRIPTION
    Get-IPv4SubnetHostRange accepts an IPv4 subnet address and a CIDR prefix length,
    validates that the address lies on the correct subnet boundary, and returns an
    ordered [string[]] of every usable host address in that subnet (i.e. excluding
    the network address and the broadcast address).

    When the -IncludeNetwork switch is supplied, the network address is prepended and
    the broadcast address is appended to the same output array, giving the full
    contiguous range from network to broadcast.

    All subnet arithmetic is performed with explicit [uint32] casts and bitwise
    operators to avoid sign-extension artefacts that arise with [int32].

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet (e.g. '192.168.10.0').
    Must be a syntactically valid IPv4 address and must fall exactly on the subnet
    boundary implied by PrefixLength (i.e. host bits must all be zero).

.PARAMETER PrefixLength
    The CIDR prefix length, an integer in the range 0–32 inclusive.
    /31 and /32 subnets are supported; they return an empty host array unless
    -IncludeNetwork is specified (RFC 3021 point-to-point /31 semantics are NOT
    applied — boundary addresses are always excluded from the host list).

.PARAMETER IncludeNetwork
    When present, the network (all host-bits zero) and broadcast (all host-bits one)
    addresses are prepended and appended respectively to the returned array.

.EXAMPLE
    Get-IPv4SubnetHostRange -SubnetAddress '10.0.0.0' -PrefixLength 29

    Returns the six usable host addresses in the 10.0.0.0/29 subnet:
        10.0.0.1
        10.0.0.2
        10.0.0.3
        10.0.0.4
        10.0.0.5
        10.0.0.6

.EXAMPLE
    Get-IPv4SubnetHostRange -SubnetAddress '192.168.1.0' -PrefixLength 30 -IncludeNetwork

    Returns all four addresses in 192.168.1.0/30, including network and broadcast:
        192.168.1.0
        192.168.1.1
        192.168.1.2
        192.168.1.3

.EXAMPLE
    # Pipeline use — objects whose properties match parameter names are bound automatically.
    [PSCustomObject]@{ SubnetAddress = '172.16.0.0'; PrefixLength = 28 },
    [PSCustomObject]@{ SubnetAddress = '10.10.10.0'; PrefixLength = 30 } |
        Get-IPv4SubnetHostRange |
        Measure-Object |
        Select-Object -ExpandProperty Count

    Returns 14 (14 hosts across both subnets: /28 yields 14, /30 yields 2).

.INPUTS
    PSCustomObject
        Any object with SubnetAddress [string] and PrefixLength [int] properties
        can be piped directly to this function.

.OUTPUTS
    System.String[]
        An array of IPv4 address strings, one per line, ordered from lowest to
        highest. When -IncludeNetwork is used the first element is the network
        address and the last element is the broadcast address.

.LINK
    https://www.rfc-editor.org/rfc/rfc950   (Internet Standard Subnetting Procedure)

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  (Variable Length Subnet Table For IPv4)

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  (Classless Inter-Domain Routing — CIDR)
#>

    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        # IPv4 dotted-decimal network address string
        [Parameter(
            Mandatory                       = $true,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage                     = 'IPv4 subnet address, e.g. 192.168.1.0'
        )]
        [string] $SubnetAddress,

        # CIDR notation prefix length, 0–32 inclusive
        [Parameter(
            Mandatory                       = $true,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage                     = 'CIDR prefix length (0–32)'
        )]
        [int] $PrefixLength,

        # When set, prepend network address and append broadcast address to output
        [Parameter()]
        [switch] $IncludeNetwork
    )

    process {

        #region --- Input validation ---------------------------------------------------

        # 1. Validate CIDR prefix length is within the legal 0–32 range.
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range. Must be 0–32."
        }

        # 2. Validate that SubnetAddress is a syntactically legal IPv4 address.
        $parsedIP = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedIP)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }
        if ($parsedIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address."
        }

        # 3. Convert the dotted-decimal address bytes to a [uint32] in network (big-endian)
        #    byte order so that bitwise arithmetic maps correctly to the address space.
        #    GetAddressBytes() always returns big-endian; shift each octet into position.
        [byte[]] $addrBytes = $parsedIP.GetAddressBytes()
        [uint32] $ipUint    = ([uint32]$addrBytes[0] -shl 24) -bor  # most-significant octet
                              ([uint32]$addrBytes[1] -shl 16) -bor  # second octet
                              ([uint32]$addrBytes[2] -shl  8) -bor  # third octet
                              ([uint32]$addrBytes[3])                # least-significant octet

        # 4. Build the subnet mask from the prefix length.
        #    For a /N mask all N high bits are 1; the remaining (32-N) low bits are 0.
        #    Special-case /0: shifting a [uint32] by 32 is undefined in .NET (gives 0
        #    on some paths), so handle it explicitly to yield an all-zeros mask.
        if ($PrefixLength -eq 0) {
            [uint32] $mask = [uint32] 0
        }
        else {
            # Left-shift 1 by (32 - PrefixLength) to get the host-count, then subtract 1
            # for the host mask, then XOR with the all-ones uint32 for the network mask.
            # Equivalently: shift the all-ones value RIGHT and then LEFT — but to avoid
            # relying on sign-fill we derive the mask via the host-bit count directly.
            [uint32] $hostBits = [uint32](32 - $PrefixLength)
            # Host mask: 2^hostBits - 1  (all host-bit positions set to 1)
            [uint32] $hostMask = ([uint32]1 -shl $hostBits) - [uint32]1   # e.g. /29 → 0x00000007
            # Network mask: bitwise complement of host mask within uint32 arithmetic.
            # Avoid bare -bnot (returns [int]); XOR with the explicit all-ones constant.
            [uint32] $allOnes  = [uint32]0xFFFFFFFF                        # 32 bits all set
            [uint32] $mask     = $allOnes -bxor $hostMask                  # e.g. /29 → 0xFFFFFFF8
        }

        # 5. Derive the network address by ANDing the IP with the mask.
        #    If the input address has host bits set, it does not lie on a subnet boundary.
        [uint32] $networkUint = $ipUint -band $mask   # zero out host bits

        if ($networkUint -ne $ipUint) {
            # The supplied address has host bits set — not a valid network address.
            throw ("SubnetAddress '$SubnetAddress' does not lie on the /$PrefixLength " +
                   "subnet boundary. Expected network address: " +
                   ([System.Net.IPAddress]::new($networkUint)).ToString() +
                   " — check that host bits are all zero.")
        }

        #endregion

        #region --- Address enumeration -----------------------------------------------

        # Broadcast address: set all host bits to 1 by ORing the network address
        # with the host mask.
        [uint32] $broadcastUint = $networkUint -bor $hostMask   # e.g. 10.0.0.0 | 0x07 → 10.0.0.7

        # Collect output into a generic list for efficient appending.
        $result = [System.Collections.Generic.List[string]]::new()

        # Optionally prepend the network address (all host bits = 0).
        if ($IncludeNetwork) {
            $result.Add( (IPUintToString -Value $networkUint) )
        }

        # Enumerate host addresses: from (network + 1) up to (broadcast - 1) inclusive.
        # For /31 or /32 there are no host addresses; the loop body simply never executes.
        [uint32] $firstHost = $networkUint   + [uint32]1   # first usable host
        [uint32] $lastHost  = $broadcastUint - [uint32]1   # last  usable host

        # Guard: only iterate when firstHost <= lastHost (prevents wrap-around on /32).
        if ($firstHost -le $lastHost) {
            for ([uint32] $current = $firstHost; $current -le $lastHost; $current++) {
                $result.Add( (IPUintToString -Value $current) )
                # Prevent infinite loop if $lastHost is [uint32]::MaxValue (only possible
                # on a /0 with IncludeNetwork, where broadcast = 255.255.255.255 and
                # lastHost = 255.255.255.254 — safe, but guard anyway).
                if ($current -eq [uint32]::MaxValue) { break }
            }
        }

        # Optionally append the broadcast address (all host bits = 1).
        if ($IncludeNetwork) {
            $result.Add( (IPUintToString -Value $broadcastUint) )
        }

        #endregion

        # Emit the completed array. Cast to [string[]] to honour [OutputType].
        , [string[]] $result.ToArray()
    }
}

#region --- Private helper -------------------------------------------------------------
# Converts a [uint32] host-order IP integer back to a dotted-decimal string.
# Placed outside the function body so it is not re-defined on every process block
# invocation, but kept in the same file scope.
function IPUintToString {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)] [uint32] $Value
    )
    # Reconstruct four octets by masking and shifting, then hand off to
    # [System.Net.IPAddress] for canonical dotted-decimal formatting.
    [byte[]] $bytes = @(
        [byte](($Value -shr 24) -band [uint32]0xFF),   # most-significant octet
        [byte](($Value -shr 16) -band [uint32]0xFF),
        [byte](($Value -shr  8) -band [uint32]0xFF),
        [byte]( $Value          -band [uint32]0xFF)    # least-significant octet
    )
    return [System.Net.IPAddress]::new($bytes).ToString()
}
#endregion
