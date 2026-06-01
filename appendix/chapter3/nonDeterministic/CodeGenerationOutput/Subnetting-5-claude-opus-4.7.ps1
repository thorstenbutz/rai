function Get-IPv4SubnetHostAddress {
<#
.SYNOPSIS
    Enumerates usable IPv4 host addresses within a subnet defined by a network
    address and CIDR prefix length.

.DESCRIPTION
    Get-IPv4SubnetHostAddress accepts an IPv4 network address and a CIDR prefix
    length (0-32) and returns the set of usable host addresses contained in
    that subnet, excluding the network and broadcast addresses.

    The function validates that:
        * The supplied address is a syntactically valid IPv4 address.
        * The CIDR prefix length is in the inclusive range 0-32.
        * The supplied address aligns with the subnet boundary implied by the
          prefix length (i.e. all host bits are zero).

    When the -IncludeNetwork switch is specified, the network address is
    prepended and the broadcast address is appended to the returned
    [string[]] collection.

    Parameters accept values from the pipeline by property name, so objects
    exposing 'IPAddress' and 'PrefixLength' properties can be piped directly.

.PARAMETER IPAddress
    The IPv4 network (subnet) address in dotted-quad notation, e.g. '192.168.1.0'.

.PARAMETER PrefixLength
    The CIDR prefix length (0-32) describing the subnet mask.

.PARAMETER IncludeNetwork
    When supplied, the network address is prepended and the broadcast address
    is appended to the output collection.

.EXAMPLE
    PS> Get-IPv4SubnetHostAddress -IPAddress '192.168.1.0' -PrefixLength 29

    Returns the six usable host addresses inside 192.168.1.0/29.

.EXAMPLE
    PS> [pscustomobject]@{ IPAddress = '10.0.0.0'; PrefixLength = 30 } |
            Get-IPv4SubnetHostAddress

    Demonstrates pipeline binding by property name, returning the two usable
    hosts of 10.0.0.0/30.

.EXAMPLE
    PS> Get-IPv4SubnetHostAddress -IPAddress '172.16.4.0' -PrefixLength 28 -IncludeNetwork

    Returns the network address (172.16.4.0), all 14 usable hosts, and the
    broadcast address (172.16.4.15) as a single [string[]] collection.

.OUTPUTS
    System.String[]

.LINK
    https://www.rfc-editor.org/rfc/rfc950   # Internet Standard Subnetting Procedure

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  # Variable Length Subnet Table for IPv4

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  # Classless Inter-domain Routing (CIDR)
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory,
                   Position = 0,
                   ValueFromPipelineByPropertyName)]
        [string] $IPAddress,

        [Parameter(Mandatory,
                   Position = 1,
                   ValueFromPipelineByPropertyName)]
        [int] $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch] $IncludeNetwork
    )

    begin {
        # Convert a dotted-quad string to a [uint32] in host byte order.
        function ConvertTo-UInt32Address {
            param([System.Net.IPAddress] $Address)

            # GetAddressBytes returns network byte order (big-endian);
            # reverse on little-endian hosts so BitConverter yields the
            # numeric value we expect for bitwise math.
            $bytes = $Address.GetAddressBytes()
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($bytes)
            }
            return [System.BitConverter]::ToUInt32($bytes, 0)
        }

        # Convert a [uint32] (host byte order) back to an [IPAddress].
        function ConvertFrom-UInt32Address {
            param([uint32] $Value)

            $bytes = [System.BitConverter]::GetBytes($Value)
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($bytes)
            }
            return [System.Net.IPAddress]::new($bytes)
        }
    }

    process {
        # --- CIDR prefix length validation ---------------------------------
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is outside the valid CIDR range 0-32 (RFC 4632)."
        }

        # --- IPv4 syntactic validation -------------------------------------
        $parsed = $null
        if (-not [System.Net.IPAddress]::TryParse($IPAddress, [ref] $parsed) -or
            $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "IPAddress '$IPAddress' is not a valid IPv4 address."
        }

        # Numeric form of the supplied address for bitwise operations.
        [uint32] $addrUInt = ConvertTo-UInt32Address -Address $parsed

        # --- Build the subnet mask as a [uint32] ---------------------------
        # A /0 mask is all zeros; otherwise shift an all-ones uint32 left by
        # (32 - prefix) bit positions to clear the host bits.
        [uint32] $maxUInt = [uint32]::MaxValue
        if ($PrefixLength -eq 0) {
            [uint32] $mask = [uint32] 0
        }
        else {
            # Shift count cast to [int]; result re-cast to [uint32] to satisfy
            # the "all operands as [uint32]" rule and avoid any [int64] widening.
            [uint32] $mask = [uint32] ($maxUInt -shl [int](32 - $PrefixLength))
        }

        # --- Subnet boundary check -----------------------------------------
        # Network bits of the address must equal the address itself, i.e. the
        # host portion must be zero: (addr AND mask) == addr.
        if (([uint32] ($addrUInt -band $mask)) -ne $addrUInt) {
            $expected = ConvertFrom-UInt32Address -Value ([uint32] ($addrUInt -band $mask))
            throw "IPAddress '$IPAddress' is not aligned to a /$PrefixLength subnet boundary (expected network '$($expected.ToString())')."
        }

        # --- Derive wildcard, network and broadcast addresses --------------
        # Wildcard is the bitwise complement of the mask, computed as
        # MaxValue XOR mask so we never use -bnot 0 or bare hex literals.
        [uint32] $wildcard  = [uint32] ($maxUInt -bxor $mask)
        [uint32] $network   = [uint32] ($addrUInt -band $mask)          # network address
        [uint32] $broadcast = [uint32] ($network  -bor  $wildcard)      # broadcast address

        # --- Assemble output ----------------------------------------------
        $result = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            # Prepend the network address (RFC 950 §2.1).
            $result.Add((ConvertFrom-UInt32Address -Value $network).ToString())
        }

        # Usable hosts lie strictly between network+1 and broadcast-1.
        # For /31 (RFC 3021) and /32 there are no such hosts; skip the loop.
        if ($broadcast -gt ([uint32] ($network + [uint32] 1))) {
            [uint32] $first = [uint32] ($network   + [uint32] 1)
            [uint32] $last  = [uint32] ($broadcast - [uint32] 1)

            for ([uint32] $i = $first; $i -le $last; $i = [uint32] ($i + [uint32] 1)) {
                $result.Add((ConvertFrom-UInt32Address -Value $i).ToString())

                # Guard against [uint32] overflow wrap when $last is MaxValue.
                if ($i -eq $last) { break }
            }
        }

        if ($IncludeNetwork) {
            # Append the broadcast address (RFC 919 / RFC 950).
            $result.Add((ConvertFrom-UInt32Address -Value $broadcast).ToString())
        }

        # Emit as [string[]] to honour the declared OutputType.
        return ,([string[]] $result.ToArray())
    }
}
