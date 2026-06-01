function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates the usable host IPv4 addresses contained in a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost takes an IPv4 subnet (network) address together with a
    CIDR prefix length (0-32) and returns every usable host address inside
    that subnet as an ordered [string[]]. The network address and the directed
    broadcast address are excluded by default (RFC 950 / RFC 1812 semantics).

    When the -IncludeNetwork switch is supplied, the network address is
    prepended to the output and the directed broadcast address is appended,
    yielding the full enumeration of the address block.

    The function validates that:
        * the supplied address parses as a legal IPv4 address,
        * the CIDR prefix length is in the inclusive range 0-32,
        * the supplied address actually sits on the subnet boundary
          implied by the prefix length (i.e. host bits are zero).

    Any failed validation terminates the function with a throw.

    All bitwise arithmetic is performed on operands explicitly cast to
    [uint32] so that PowerShell's default signed-integer widening cannot
    introduce sign-extension artefacts. No bare hex literals and no
    `-bnot 0` shortcuts are used; the all-ones mask is built from the
    documented constant [uint32]::MaxValue.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet in dotted-decimal form
    (for example '192.168.1.0'). Must lie on the prefix boundary.

.PARAMETER PrefixLength
    The CIDR prefix length (0-32) describing the subnet mask.

.PARAMETER IncludeNetwork
    If specified, prepend the network address and append the broadcast
    address to the returned [string[]]. Aliased as 'IncludeBoundaries'.

.EXAMPLE
    PS> Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

    Returns the two usable host addresses of the /30 subnet:
        192.168.1.1
        192.168.1.2

.EXAMPLE
    PS> [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } |
            Get-IPv4SubnetHost

    Demonstrates pipeline binding by property name. Returns the six usable
    host addresses 10.0.0.1 .. 10.0.0.6.

.EXAMPLE
    PS> Get-IPv4SubnetHost -SubnetAddress '172.16.5.0' -PrefixLength 29 -IncludeBoundaries

    Returns all eight addresses of the /29 block, with the network address
    (172.16.5.0) first and the broadcast address (172.16.5.7) last.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950

.LINK
    https://datatracker.ietf.org/doc/html/rfc1878

.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true,
                   ValueFromPipelineByPropertyName = $true,
                   Position = 0)]
        [string] $SubnetAddress,

        [Parameter(Mandatory = $true,
                   ValueFromPipelineByPropertyName = $true,
                   Position = 1)]
        [ValidateRange(0, 32)]
        [int] $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('IncludeBoundaries')]
        [switch] $IncludeNetwork
    )

    process {
        # ---- 1. Validate the IPv4 literal -----------------------------------
        $parsed = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsed) -or
            $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # ---- 2. Convert the dotted-decimal address to a host-order uint32 ---
        # GetAddressBytes() returns the four octets in network byte order
        # (MSB first). We reverse them on little-endian hosts so that
        # BitConverter yields a numerically meaningful uint32.
        $bytes = $parsed.GetAddressBytes()
        if ([System.BitConverter]::IsLittleEndian) {
            [array]::Reverse($bytes)
        }
        [uint32] $address = [System.BitConverter]::ToUInt32($bytes, 0)

        # ---- 3. Build the subnet mask as a uint32 ---------------------------
        # The mask has $PrefixLength leading 1-bits followed by (32-prefix) 0-bits.
        # Special-case /0 because shifting a uint32 by 32 is undefined in .NET.
        if ($PrefixLength -eq 0) {
            [uint32] $mask = [uint32] 0                                   # /0 -> 0.0.0.0
        }
        else {
            # All-ones constant, then left-shift to clear the host bits.
            [uint32] $mask = [uint32]([uint32]::MaxValue) -shl [int](32 - $PrefixLength)
        }

        # ---- 4. Verify the address lies on the subnet boundary --------------
        # network = address AND mask; if address != network the host bits are non-zero.
        [uint32] $network = [uint32] $address -band [uint32] $mask        # mask off host bits
        if ([uint32] $network -ne [uint32] $address) {
            throw ("SubnetAddress '{0}' is not aligned to a /{1} boundary (expected '{2}')." -f
                   $SubnetAddress, $PrefixLength, (ConvertTo-DottedQuad $network))
        }

        # ---- 5. Compute the broadcast address -------------------------------
        # broadcast = network OR (NOT mask); the inverted mask exposes the host bits.
        [uint32] $hostMask  = [uint32](-bnot ([uint32] $mask))             # invert the network mask
        [uint32] $broadcast = [uint32] $network -bor [uint32] $hostMask    # set every host bit

        # ---- 6. Enumerate usable hosts --------------------------------------
        # /31 (RFC 3021) and /32 have no "usable host" range in the classical
        # RFC 950 sense, so the host list is empty for those prefixes.
        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            $results.Add( (ConvertTo-DottedQuad $network) ) | Out-Null
        }

        if ($PrefixLength -le 30) {
            # First usable = network + 1, last usable = broadcast - 1.
            [uint32] $first = [uint32] $network   + [uint32] 1
            [uint32] $last  = [uint32] $broadcast - [uint32] 1

            for ([uint32] $ip = $first; $ip -le $last; $ip = [uint32] $ip + [uint32] 1) {
                $results.Add( (ConvertTo-DottedQuad $ip) ) | Out-Null

                # Guard against the theoretical wrap when $last == uint32 max
                # (cannot happen for prefix >= 1, but defensive nonetheless).
                if ([uint32] $ip -eq [uint32]::MaxValue) { break }
            }
        }

        if ($IncludeNetwork) {
            $results.Add( (ConvertTo-DottedQuad $broadcast) ) | Out-Null
        }

        # Force [string[]] return type, even for a single-element result.
        return [string[]] $results.ToArray()
    }
}

function ConvertTo-DottedQuad {
    # Internal helper: turn a host-order uint32 into an IPv4 dotted-quad
    # string via [System.Net.IPAddress].ToString(), per the task contract.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [uint32] $Value
    )

    # Re-serialise to network byte order before constructing the IPAddress.
    $bytes = [System.BitConverter]::GetBytes([uint32] $Value)
    if ([System.BitConverter]::IsLittleEndian) {
        [array]::Reverse($bytes)
    }
    return ([System.Net.IPAddress]::new($bytes)).ToString()
}
