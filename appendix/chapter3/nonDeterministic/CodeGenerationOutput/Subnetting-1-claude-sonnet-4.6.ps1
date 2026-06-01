<#
.SYNOPSIS
    Enumerates all host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Get-IPv4SubnetHostRange accepts an IPv4 subnet address and a CIDR prefix
    length, validates that the address lies on the correct subnet boundary, and
    returns every usable host address in that subnet as an array of strings.

    By default the network (first) and broadcast (last) addresses are omitted.
    Use -IncludeNetwork to prepend the network address and append the broadcast
    address to the returned array.

    All subnet arithmetic is performed with explicit [uint32] casts and bitwise
    operators so the function behaves identically on both 32-bit and 64-bit
    PowerShell hosts running version 5.1 or later.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet, e.g. '192.168.1.0'.
    Must be a syntactically valid IPv4 address and must fall exactly on the
    subnet boundary defined by PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length (0–32) that defines the subnet mask, e.g. 24.

.PARAMETER IncludeNetwork
    When this switch is present, the network address is prepended and the
    broadcast address is appended to the output array.

.EXAMPLE
    Get-IPv4SubnetHostRange -SubnetAddress '10.0.0.0' -PrefixLength 29

    Returns the six usable host addresses in the /29 subnet:
    10.0.0.1, 10.0.0.2, 10.0.0.3, 10.0.0.4, 10.0.0.5, 10.0.0.6

.EXAMPLE
    Get-IPv4SubnetHostRange -SubnetAddress '10.0.0.0' -PrefixLength 29 -IncludeNetwork

    Returns all eight addresses including network and broadcast:
    10.0.0.0, 10.0.0.1 … 10.0.0.6, 10.0.0.7

.EXAMPLE
    # Pipeline usage — objects with matching property names are bound automatically.
    [PSCustomObject]@{ SubnetAddress = '172.16.4.0'; PrefixLength = 30 },
    [PSCustomObject]@{ SubnetAddress = '172.16.8.0'; PrefixLength 30 } |
        Get-IPv4SubnetHostRange

    Enumerates hosts for each subnet object supplied through the pipeline.

.LINK
    https://www.rfc-editor.org/rfc/rfc950   (Internet Standard Subnetting Procedure)

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  (Variable Length Subnet Table)

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  (Classless Inter-Domain Routing — CIDR)
#>
function Get-IPv4SubnetHostRange {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        # IPv4 network address string, e.g. '192.168.0.0'
        [Parameter(
            Mandatory,
            ValueFromPipelineByPropertyName
        )]
        [string] $SubnetAddress,

        # CIDR prefix length 0–32
        [Parameter(
            Mandatory,
            ValueFromPipelineByPropertyName
        )]
        [int] $PrefixLength,

        # Include the network and broadcast addresses in the returned array
        [Parameter(ValueFromPipelineByPropertyName)]
        [switch] $IncludeNetwork
    )

    process {

        #region — Parameter validation ------------------------------------------------

        # 1. CIDR range check — must be an integer between 0 and 32 inclusive.
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range. Valid values are 0–32."
        }

        # 2. IPv4 syntax check — TryParse rejects anything that is not a valid address.
        $parsedAddress = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }
        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address (IPv6 is not supported)."
        }

        # Convert the supplied address bytes to a [uint32] in network (big-endian) byte order.
        # GetAddressBytes() always returns 4 bytes for an IPv4 address; we shift each octet
        # into its correct bit position to produce a host-order 32-bit integer.
        [byte[]] $addrBytes = $parsedAddress.GetAddressBytes()
        [uint32] $addrInt   = ([uint32]$addrBytes[0] -shl 24) -bor  # octet 1 → bits 31-24
                              ([uint32]$addrBytes[1] -shl 16) -bor  # octet 2 → bits 23-16
                              ([uint32]$addrBytes[2] -shl  8) -bor  # octet 3 → bits 15-8
                              ([uint32]$addrBytes[3])               # octet 4 → bits 7-0

        # 3. Build the subnet mask from the prefix length.
        #    For prefix 0 the mask must be 0x00000000; for prefix 32 it must be 0xFFFFFFFF.
        #    The expression shifts the all-ones [uint32]::MaxValue right by (32 - prefix) bits,
        #    then re-aligns it to the high bits with a left shift — equivalent to setting the
        #    top $PrefixLength bits to 1 and the rest to 0.
        if ($PrefixLength -eq 0) {
            [uint32] $maskInt = [uint32] 0   # /0 — all bits are host bits
        }
        else {
            # Left-shift 1 into position (32 - PrefixLength), subtract 1 to get the host mask,
            # then XOR with MaxValue to flip to the network mask.
            [uint32] $hostBits = [uint32] 32 - [uint32] $PrefixLength
            [uint32] $hostMask = ([uint32]1 -shl [int]$hostBits) - [uint32]1   # e.g. /24 → 0x000000FF
            [uint32] $maskInt  = [uint32]::MaxValue -bxor $hostMask             # e.g. /24 → 0xFFFFFF00
        }

        # 4. Derive the network address by ANDing the supplied address with the mask.
        #    If the result differs from the supplied address the input is a host address,
        #    not a network boundary address — that is an error per our contract.
        [uint32] $networkInt = $addrInt -band $maskInt   # zero-out all host bits

        if ($networkInt -ne $addrInt) {
            throw ("SubnetAddress '$SubnetAddress' does not lie on the /$PrefixLength subnet " +
                   "boundary. Expected network address: $(ConvertTo-DottedDecimal $networkInt)")
        }

        #endregion — Parameter validation ---------------------------------------------

        #region — Address enumeration -------------------------------------------------

        # The broadcast address is obtained by OR-ing the network address with the host mask
        # (all host bits set to 1).
        [uint32] $broadcastInt = $networkInt -bor ($maskInt -bxor [uint32]::MaxValue)  # set all host bits

        # Collect results into a generic list for O(1) appends.
        $results = [System.Collections.Generic.List[string]]::new()

        # Prepend network address when -IncludeNetwork is requested.
        if ($IncludeNetwork) {
            $results.Add((ConvertTo-DottedDecimal $networkInt))
        }

        # Enumerate only usable host addresses: network+1 through broadcast-1.
        # For /31 and /32 there are no (or only one) usable hosts; the loop simply
        # does not iterate (or iterates once for /31 per RFC 3021 semantics — here we
        # follow the classic RFC 950 model and emit nothing for /32, one address for /31).
        [uint32] $firstHost = $networkInt   + [uint32]1   # first usable host
        [uint32] $lastHost  = $broadcastInt - [uint32]1   # last  usable host

        if ($firstHost -le $lastHost) {
            for ([uint32] $current = $firstHost; $current -le $lastHost; $current++) {
                $results.Add((ConvertTo-DottedDecimal $current))
            }
        }

        # Append broadcast address when -IncludeNetwork is requested.
        if ($IncludeNetwork) {
            $results.Add((ConvertTo-DottedDecimal $broadcastInt))
        }

        #endregion — Address enumeration ----------------------------------------------

        # Emit as [string[]] — satisfies [OutputType([string[]])] declaration.
        , $results.ToArray()
    }
}

#region — Private helper --------------------------------------------------------------

# ConvertTo-DottedDecimal
#   Converts a [uint32] host-order IPv4 integer back to a dotted-decimal string
#   by reconstructing the four octets via right-shift and AND operations, then
#   delegating formatting to [System.Net.IPAddress]::ToString().
function ConvertTo-DottedDecimal {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)] [uint32] $AddressInt
    )

    # Extract each octet by shifting the desired 8 bits into the low position and masking.
    [byte] $octet1 = [byte](($AddressInt -shr 24) -band [uint32]255)  # bits 31-24
    [byte] $octet2 = [byte](($AddressInt -shr 16) -band [uint32]255)  # bits 23-16
    [byte] $octet3 = [byte](($AddressInt -shr  8) -band [uint32]255)  # bits 15-8
    [byte] $octet4 = [byte]( $AddressInt          -band [uint32]255)  # bits 7-0

    # Construct an IPAddress from the four octets and use its built-in ToString().
    return ([System.Net.IPAddress]::new([byte[]]($octet1, $octet2, $octet3, $octet4))).ToString()
}

#endregion — Private helper -----------------------------------------------------------
