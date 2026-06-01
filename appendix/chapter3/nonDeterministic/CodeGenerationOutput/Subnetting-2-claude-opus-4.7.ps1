function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates host IPv4 addresses inside a given subnet.

.DESCRIPTION
    Given an IPv4 network address and a CIDR prefix length, Get-IPv4SubnetHost
    returns every usable host address in the subnet as a [string[]]. By default
    the network address and the directed-broadcast address are excluded, in
    accordance with RFC 950 host-counting conventions.

    When the -IncludeNetwork switch is supplied, the network address is
    prepended and the broadcast address is appended to the same output array,
    yielding the full enumeration of the subnet.

    The function validates the IPv4 literal, the CIDR range (0-32), and that
    the supplied address lies exactly on the subnet boundary (i.e. the host
    bits are all zero). All arithmetic is performed in unsigned 32-bit space
    via explicit [uint32] casts, with no bare hex literals and no use of
    "-bnot 0".

    All parameters accept ValueFromPipelineByPropertyName, allowing objects
    with Subnet / PrefixLength properties to flow in through the pipeline.

.PARAMETER Subnet
    The IPv4 network address in dotted-quad notation (e.g. '10.0.0.0').
    Must equal the network address derived from itself and PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length, an integer in the inclusive range 0-32.

.PARAMETER IncludeNetwork
    If specified, prepends the network address and appends the broadcast
    address to the returned [string[]].

.EXAMPLE
    PS> Get-IPv4SubnetHost -Subnet '192.168.1.0' -PrefixLength 29

    Returns the six host addresses 192.168.1.1 .. 192.168.1.6.

.EXAMPLE
    PS> [pscustomobject]@{ Subnet = '10.20.30.0'; PrefixLength = 30 } |
            Get-IPv4SubnetHost

    Demonstrates pipeline binding by property name; emits 10.20.30.1 and
    10.20.30.2.

.EXAMPLE
    PS> Get-IPv4SubnetHost -Subnet '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns all four addresses (network, two hosts, broadcast):
    172.16.0.0, 172.16.0.1, 172.16.0.2, 172.16.0.3.

.LINK
    https://www.rfc-editor.org/rfc/rfc950   # Internet Standard Subnetting Procedure
.LINK
    https://www.rfc-editor.org/rfc/rfc1878  # Variable Length Subnet Table For IPv4
.LINK
    https://www.rfc-editor.org/rfc/rfc4632  # Classless Inter-domain Routing (CIDR)
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory,
                   Position = 0,
                   ValueFromPipelineByPropertyName)]
        [string] $Subnet,

        [Parameter(Mandatory,
                   Position = 1,
                   ValueFromPipelineByPropertyName)]
        [int] $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('IncludeBoundaries')]
        [switch] $IncludeNetwork
    )

    process {
        # --- Validate CIDR prefix range (RFC 4632) -----------------------------
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range; must be 0-32."
        }

        # --- Validate IPv4 literal --------------------------------------------
        $parsed = $null
        if (-not [System.Net.IPAddress]::TryParse($Subnet, [ref] $parsed) -or
            $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Subnet '$Subnet' is not a valid IPv4 address."
        }

        # Convert dotted-quad to a host-order [uint32]. GetAddressBytes() returns
        # bytes in network order (big-endian); reverse them on little-endian hosts.
        $bytes = $parsed.GetAddressBytes()
        if ([System.BitConverter]::IsLittleEndian) {
            [array]::Reverse($bytes)
        }
        [uint32] $addrInt = [System.BitConverter]::ToUInt32($bytes, 0)

        # --- Build the subnet mask without using bare hex or -bnot 0 ----------
        # All-ones 32-bit value derived arithmetically: (2^32 - 1).
        [uint32] $allOnes = [uint32]([Math]::Pow(2, 32) - 1)

        if ($PrefixLength -eq 0) {
            # A /0 mask is 0.0.0.0; shifting by 32 is undefined in .NET, so
            # handle it explicitly.
            [uint32] $mask = [uint32] 0
        }
        else {
            # Mask = allOnes shifted left by (32 - prefix) host bits, keeping
            # the upper $PrefixLength bits set.
            [uint32] $hostBits = [uint32] (32 - $PrefixLength)
            [uint32] $mask     = [uint32] ([uint32] $allOnes -shl [int] $hostBits)
        }

        # --- Derive network + broadcast and validate boundary -----------------
        [uint32] $network   = [uint32] ([uint32] $addrInt -band [uint32] $mask)           # zero out host bits
        [uint32] $hostMask  = [uint32] ([uint32] $allOnes -bxor [uint32] $mask)           # inverse of mask (no -bnot)
        [uint32] $broadcast = [uint32] ([uint32] $network -bor  [uint32] $hostMask)       # set all host bits

        if ([uint32] $addrInt -ne [uint32] $network) {
            throw ("Subnet '{0}/{1}' is not on a subnet boundary; expected network address '{2}'." -f
                   $Subnet, $PrefixLength, (ConvertFrom-UInt32ToIPString $network))
        }

        # --- Enumerate hosts ---------------------------------------------------
        $result = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $result.Add( (ConvertFrom-UInt32ToIPString $network) )
        }

        # Special cases per RFC 950 / RFC 3021:
        #   /32 -> single address, no hosts in the classic sense
        #   /31 -> point-to-point link, both addresses are usable (RFC 3021)
        if ($PrefixLength -le 30) {
            # First host = network + 1; last host = broadcast - 1.
            [uint32] $firstHost = [uint32] ([uint32] $network   + [uint32] 1)
            [uint32] $lastHost  = [uint32] ([uint32] $broadcast - [uint32] 1)

            for ([uint32] $i = $firstHost; $i -le $lastHost; $i++) {
                $result.Add( (ConvertFrom-UInt32ToIPString $i) )
                if ($i -eq $lastHost) { break }   # guard against uint32 wrap at 0xFFFFFFFF
            }
        }
        elseif ($PrefixLength -eq 31) {
            # RFC 3021: both addresses are valid host addresses.
            $result.Add( (ConvertFrom-UInt32ToIPString $network) )
            $result.Add( (ConvertFrom-UInt32ToIPString $broadcast) )
        }
        elseif ($PrefixLength -eq 32 -and -not $IncludeNetwork) {
            # /32 - the single address is itself the "host".
            $result.Add( (ConvertFrom-UInt32ToIPString $network) )
        }

        if ($IncludeNetwork -and $PrefixLength -le 30) {
            $result.Add( (ConvertFrom-UInt32ToIPString $broadcast) )
        }

        # Emit as a single [string[]] (note the comma to prevent unrolling).
        ,[string[]] $result.ToArray()
    }
}

function ConvertFrom-UInt32ToIPString {
    # Internal helper: turn a host-order [uint32] back into dotted-quad text
    # via [System.Net.IPAddress].ToString(), as required by the spec.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [uint32] $Value
    )

    $bytes = [System.BitConverter]::GetBytes([uint32] $Value)
    if ([System.BitConverter]::IsLittleEndian) {
        [array]::Reverse($bytes)   # back to network byte order
    }
    return ([System.Net.IPAddress]::new($bytes)).ToString()
}
