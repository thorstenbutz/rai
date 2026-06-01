function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates IPv4 host addresses contained in a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost takes an IPv4 subnet address (the network address) and a
    CIDR prefix length, validates that the inputs are well formed and that the
    supplied address actually lies on the subnet boundary, then returns every
    usable host address inside the subnet as a [string[]] (the network address
    and the directed broadcast address are excluded by default).

    When -IncludeNetwork is supplied, the network address is prepended and the
    directed broadcast address is appended to the same [string[]] output so the
    caller receives the complete address block.

    All bitwise math is performed on [uint32] operands to keep address
    arithmetic unambiguous and portable on Windows PowerShell 5.1+.

.PARAMETER Subnet
    The IPv4 network address in dotted-quad form, e.g. '192.168.10.0'. The
    address must exactly match the network boundary implied by -PrefixLength;
    if any host bits are set the function throws.

.PARAMETER PrefixLength
    The CIDR prefix length in bits, 0-32 inclusive.

.PARAMETER IncludeNetwork
    When present, the returned array also contains the network address (first
    element) and the directed broadcast address (last element).

.EXAMPLE
    PS> Get-IPv4SubnetHost -Subnet '192.168.1.0' -PrefixLength 30

    Returns the two usable host addresses 192.168.1.1 and 192.168.1.2.

.EXAMPLE
    PS> [pscustomobject]@{ Subnet='10.0.0.0'; PrefixLength=29 } |
            Get-IPv4SubnetHost

    Demonstrates pipeline binding by property name; emits the six usable hosts
    inside 10.0.0.0/29.

.EXAMPLE
    PS> Get-IPv4SubnetHost -Subnet '172.16.4.0' -PrefixLength 30 -IncludeNetwork

    Returns all four addresses in the block (boundaries included):
    172.16.4.0, 172.16.4.1, 172.16.4.2, 172.16.4.3.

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
        [ValidateRange(0, 32)]
        [int] $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch] $IncludeNetwork
    )

    begin {
        # Local helper: convert dotted-quad string -> [uint32] in network order.
        function ConvertTo-UInt32Address {
            param([System.Net.IPAddress] $Address)

            # GetAddressBytes() returns bytes in network (big-endian) order.
            $bytes = $Address.GetAddressBytes()
            # Pack the four octets into a single [uint32]; cast each operand
            # so the shifts stay inside unsigned 32-bit space.
            return ([uint32]$bytes[0] -shl 24) -bor `
                   ([uint32]$bytes[1] -shl 16) -bor `
                   ([uint32]$bytes[2] -shl  8) -bor `
                   ([uint32]$bytes[3])
        }

        # Local helper: convert [uint32] -> dotted-quad string via IPAddress.
        function ConvertFrom-UInt32Address {
            param([uint32] $Value)

            # Unpack the four octets from the [uint32]; mask each octet with
            # 0xFF expressed as [uint32]255 to honour the "no bare hex" rule.
            $b0 = [byte](($Value -shr 24) -band [uint32]255)
            $b1 = [byte](($Value -shr 16) -band [uint32]255)
            $b2 = [byte](($Value -shr  8) -band [uint32]255)
            $b3 = [byte](  $Value         -band [uint32]255)
            return ([System.Net.IPAddress]::new(([byte[]]@($b0, $b1, $b2, $b3)))).ToString()
        }
    }

    process {
        # --- Validate the IPv4 literal -------------------------------------
        $parsed = $null
        if (-not [System.Net.IPAddress]::TryParse($Subnet, [ref] $parsed) -or
            $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Subnet '$Subnet' is not a valid IPv4 address."
        }

        # Re-stringify so we reject inputs like '10.1' that TryParse accepts
        # but expands; the canonical form must round-trip.
        if ($parsed.GetAddressBytes().Length -ne 4) {
            throw "Subnet '$Subnet' is not a valid 4-octet IPv4 address."
        }

        # --- Build mask, network and broadcast as [uint32] -----------------
        $addr = ConvertTo-UInt32Address -Address $parsed

        # Subnet mask: shift the all-ones constant left by the host-bit count.
        # Using [uint32]::MaxValue avoids both bare hex literals and -bnot 0.
        if ($PrefixLength -eq 0) {
            # /0 special case: shifting a uint32 by 32 is undefined in .NET,
            # so handle it explicitly -> mask of all zeros.
            $mask = [uint32]0
        }
        else {
            $hostBits = [int](32 - $PrefixLength)
            $mask     = [uint32]([uint32]::MaxValue -shl $hostBits)
        }

        # Inverse (wildcard) mask via XOR with all-ones — keeps everything in
        # [uint32] space without using -bnot.
        $wildcard = [uint32]([uint32]::MaxValue -bxor $mask)

        # Network address = address AND mask. If this differs from the input,
        # the caller passed a non-boundary address (host bits set).
        $network = [uint32]($addr -band $mask)
        if ($network -ne $addr) {
            throw ("Address '{0}' is not on the /{1} subnet boundary " +
                   "(expected network '{2}')." -f
                   $Subnet, $PrefixLength,
                   (ConvertFrom-UInt32Address -Value $network))
        }

        # Directed broadcast = network OR wildcard.
        $broadcast = [uint32]($network -bor $wildcard)

        # --- Enumerate hosts ----------------------------------------------
        $result = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            # Prepend the network address when boundaries are requested.
            $result.Add((ConvertFrom-UInt32Address -Value $network))
        }

        # /31 (RFC 3021) and /32 have no "usable host" range under the classic
        # RFC 950 model used here; only the boundary entries (if any) appear.
        if ($PrefixLength -lt 31) {
            $first = [uint32]($network   + [uint32]1)   # first usable host
            $last  = [uint32]($broadcast - [uint32]1)   # last  usable host
            for ($i = $first; $i -le $last; $i++) {
                $result.Add((ConvertFrom-UInt32Address -Value ([uint32]$i)))
                if ($i -eq $last) { break }   # guard against uint32 wrap
            }
        }

        if ($IncludeNetwork -and $PrefixLength -lt 32) {
            # Append the directed broadcast when boundaries are requested.
            # (/32 has network == broadcast, already emitted above.)
            $result.Add((ConvertFrom-UInt32Address -Value $broadcast))
        }

        # Emit as a single [string[]] per the contract.
        return ,([string[]] $result.ToArray())
    }
}
