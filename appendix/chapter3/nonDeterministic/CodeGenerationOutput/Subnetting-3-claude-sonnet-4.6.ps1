<#
.SYNOPSIS
    Enumerates all host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Get-IPv4SubnetHostAddress accepts an IPv4 subnet address and a CIDR prefix
    length, validates that the address lies on the correct subnet boundary, then
    returns every usable host address as an array of strings.  When the
    -IncludeNetwork switch is supplied the network (first) and broadcast (last)
    addresses are prepended and appended respectively to the same output array,
    matching the conventional listing order.

    All subnet arithmetic is performed with explicit [uint32] casts and bitwise
    operators so that no signed-integer wrap-around can occur on PowerShell 5.1,
    which treats integer literals as [int32] by default.

.PARAMETER SubnetAddress
    The network address of the subnet in dotted-decimal notation (e.g. 192.168.1.0).
    Must be a syntactically valid IPv4 address AND must fall exactly on the subnet
    boundary implied by PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length as an integer in the range 0–32 inclusive.

.PARAMETER IncludeNetwork
    When present, the network address is prepended and the broadcast address is
    appended to the returned array so that callers receive the full address block.

.EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '10.0.0.0' -PrefixLength 29

    Returns the six usable host addresses in the /29 block:
        10.0.0.1
        10.0.0.2
        10.0.0.3
        10.0.0.4
        10.0.0.5
        10.0.0.6

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '192.168.10.0'; PrefixLength = 24 } |
        Get-IPv4SubnetHostAddress

    Demonstrates ValueFromPipelineByPropertyName.  Pipes an object whose property
    names match the parameter names; returns the 254 host addresses of 192.168.10.0/24.

.EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns all four addresses of a point-to-point /30 block including boundaries:
        172.16.0.0   (network)
        172.16.0.1
        172.16.0.2
        172.16.0.3   (broadcast)

.LINK
    https://www.rfc-editor.org/rfc/rfc950   RFC 950  – Internet Standard Subnetting Procedure

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  RFC 1878 – Variable Length Subnet Table For IPv4

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  RFC 4632 – Classless Inter-domain Routing (CIDR)
#>
function Get-IPv4SubnetHostAddress {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        # Dotted-decimal IPv4 network address (must sit on the subnet boundary).
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $SubnetAddress,

        # CIDR prefix length 0–32.
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int] $PrefixLength,

        # Include the network address (first) and broadcast address (last) in output.
        [Parameter(ValueFromPipelineByPropertyName)]
        [switch] $IncludeNetwork
    )

    process {

        #region --- Input Validation ---------------------------------------------------

        # Attempt to parse the supplied string as an IPv4 address.
        $parsedIP = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedIP)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        # Reject anything that is not pure IPv4 (e.g. IPv6 or IPv4-mapped IPv6).
        if ($parsedIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address."
        }

        #endregion

        #region --- Subnet Boundary Arithmetic ----------------------------------------

        # Convert the parsed address bytes to a [uint32] in network (big-endian) byte
        # order.  GetAddressBytes() always returns bytes MSB-first for IPv4.
        $addrBytes = $parsedIP.GetAddressBytes()
        # Build the 32-bit host integer: shift each octet into its correct position.
        [uint32] $addrInt = (
            ([uint32] $addrBytes[0] -shl 24) -bor
            ([uint32] $addrBytes[1] -shl 16) -bor
            ([uint32] $addrBytes[2] -shl  8) -bor
            ([uint32] $addrBytes[3])
        )

        # Compute the subnet mask from the prefix length.
        # Special-case /0: shifting a [uint32] by 32 is undefined in .NET (yields 0
        # on x64), so we handle it explicitly to guarantee a zero mask.
        if ($PrefixLength -eq 0) {
            [uint32] $maskInt = [uint32] 0
        }
        else {
            # Shift the maximum [uint32] value left by the number of host bits to
            # produce a mask whose top $PrefixLength bits are 1 and the rest are 0.
            [uint32] $maskInt = ([uint32]::MaxValue -shl (32 - $PrefixLength))
        }

        # Derive the canonical network address by ANDing the supplied address with
        # the mask; if the result differs from the input the address is not on the
        # subnet boundary.
        [uint32] $networkInt = $addrInt -band $maskInt   # mask off host bits

        if ($networkInt -ne $addrInt) {
            throw ("SubnetAddress '$SubnetAddress' does not lie on the /$PrefixLength " +
                   "subnet boundary.  Expected network address: " +
                   "$( [System.Net.IPAddress]::new( [byte[]]@(" +
                   "($networkInt -shr 24) -band [uint32]0xFF," +
                   "($networkInt -shr 16) -band [uint32]0xFF," +
                   "($networkInt -shr  8) -band [uint32]0xFF," +
                   " $networkInt          -band [uint32]0xFF" +
                   ") ).ToString() ).")
        }

        # Compute the broadcast address: OR the network address with the inverted mask
        # (i.e. all host bits set to 1).  We invert by XOR-ing with MaxValue rather
        # than using -bnot, which would return [int32] and risk sign-extension.
        [uint32] $invertedMask  = $maskInt -bxor [uint32]::MaxValue   # flip all mask bits → host mask
        [uint32] $broadcastInt  = $networkInt -bor $invertedMask       # set all host bits → broadcast

        #endregion

        #region --- Address Enumeration -----------------------------------------------

        # Helper: convert a [uint32] back to a dotted-decimal string via
        # [System.Net.IPAddress] to guarantee canonical formatting.
        filter ConvertTo-DottedDecimal {
            param ([uint32] $Value)
            # Extract each octet by masking the relevant byte after right-shifting.
            $b0 = [byte] (($Value -shr 24) -band [uint32] 255)   # most-significant octet
            $b1 = [byte] (($Value -shr 16) -band [uint32] 255)
            $b2 = [byte] (($Value -shr  8) -band [uint32] 255)
            $b3 = [byte] ( $Value          -band [uint32] 255)   # least-significant octet
            return [System.Net.IPAddress]::new([byte[]] @($b0, $b1, $b2, $b3)).ToString()
        }

        # Collect output into a generic list for efficient appending.
        $result = [System.Collections.Generic.List[string]]::new()

        # Prepend network address when -IncludeNetwork is requested.
        if ($IncludeNetwork) {
            $result.Add( (ConvertTo-DottedDecimal $networkInt) )
        }

        # Enumerate host addresses: everything strictly between network and broadcast.
        # For a /32 (single host) or /31 (point-to-point per RFC 3021) there are no
        # traditional host addresses; the loop simply produces no iterations.
        [uint32] $firstHost = $networkInt + [uint32] 1   # first usable host
        [uint32] $lastHost  = $broadcastInt - [uint32] 1 # last  usable host

        # Guard: only iterate when the host range is mathematically valid.
        if ($firstHost -le $lastHost) {
            for ([uint32] $current = $firstHost; $current -le $lastHost; $current++) {
                $result.Add( (ConvertTo-DottedDecimal $current) )
            }
        }

        # Append broadcast address when -IncludeNetwork is requested.
        if ($IncludeNetwork) {
            $result.Add( (ConvertTo-DottedDecimal $broadcastInt) )
        }

        #endregion

        # Emit the list as a [string[]] to honour the declared [OutputType].
        return [string[]] $result

    } # end process
}
