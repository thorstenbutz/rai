function Get-IPv4SubnetRange {
<#
.SYNOPSIS
    Enumerates the usable IPv4 host addresses contained within a subnet.

.DESCRIPTION
    Get-IPv4SubnetRange accepts an IPv4 network address and a CIDR prefix
    length (0-32) and returns the list of usable host addresses as
    [string[]]. By default the network and broadcast addresses are
    excluded (RFC 950 / RFC 1878). When the -IncludeNetwork switch is
    supplied the network address is prepended and the broadcast address
    is appended to the returned collection.

    The function validates that:
        * the supplied subnet string is a syntactically valid IPv4 address
        * the prefix length is in the range 0..32
        * the supplied address sits exactly on the subnet boundary that
          the prefix length describes (i.e. no host bits are set)

    All subnet arithmetic is performed with [uint32] operands to avoid
    sign-extension artefacts that occur when bitwise operators are
    applied to signed 32-bit integers in PowerShell.

.PARAMETER Subnet
    The IPv4 network (subnet) address in dotted-quad notation, e.g.
    '192.168.10.0'. Must sit on the boundary implied by -PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length (number of network bits), 0-32 inclusive.

.PARAMETER IncludeNetwork
    Include the network address (prepended) and the broadcast address
    (appended) in the returned [string[]]. Also addressable through the
    alias 'IncludeBoundaries'.

.EXAMPLE
    PS> Get-IPv4SubnetRange -Subnet '192.168.1.0' -PrefixLength 30

    Returns the two usable host addresses 192.168.1.1 and 192.168.1.2.

.EXAMPLE
    PS> [pscustomobject]@{ Subnet = '10.0.0.0'; PrefixLength = 29 } |
            Get-IPv4SubnetRange

    Demonstrates pipeline binding by property name; emits the six usable
    hosts inside the /29 block.

.EXAMPLE
    PS> Get-IPv4SubnetRange -Subnet '172.16.4.0' -PrefixLength 30 -IncludeBoundaries

    Returns 172.16.4.0, 172.16.4.1, 172.16.4.2, 172.16.4.3 — the network
    address, both usable hosts, and the broadcast address.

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
                   ValueFromPipelineByPropertyName)]
        [string] $Subnet,

        [Parameter(Mandatory,
                   ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int] $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('IncludeBoundaries')]
        [switch] $IncludeNetwork
    )

    begin {
        # Local helper: convert dotted-quad string -> [uint32] in host byte order.
        function ConvertTo-UInt32Address {
            param([System.Net.IPAddress] $Address)

            # GetAddressBytes() returns network byte order (big-endian).
            $bytes = $Address.GetAddressBytes()
            if ([System.BitConverter]::IsLittleEndian) {
                [array]::Reverse($bytes)                       # normalise to host order
            }
            return [System.BitConverter]::ToUInt32($bytes, 0)  # -> [uint32]
        }

        # Local helper: convert [uint32] (host order) -> [System.Net.IPAddress].
        function ConvertFrom-UInt32Address {
            param([uint32] $Value)

            $bytes = [System.BitConverter]::GetBytes($Value)
            if ([System.BitConverter]::IsLittleEndian) {
                [array]::Reverse($bytes)                       # back to network order
            }
            return [System.Net.IPAddress]::new($bytes)
        }
    }

    process {
        # ---- Validate IPv4 syntax ------------------------------------------------
        $parsed = $null
        if (-not [System.Net.IPAddress]::TryParse($Subnet, [ref] $parsed) -or
            $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Subnet '$Subnet' is not a valid IPv4 address."
        }

        # ---- Build the subnet mask as a [uint32] --------------------------------
        # A /n mask has the top n bits set. We construct it by left-shifting an
        # all-ones [uint32] (UInt32.MaxValue) by (32 - n). The /0 case is special
        # because shifts of 32 on a 32-bit integer are undefined in .NET.
        [uint32] $allOnes = [uint32]::MaxValue                       # 0xFFFFFFFF, no bare hex
        if ($PrefixLength -eq 0) {
            [uint32] $mask = [uint32] 0                              # /0 -> mask 0.0.0.0
        }
        else {
            [uint32] $shift = [uint32] (32 - $PrefixLength)          # host-bit count
            [uint32] $mask  = [uint32] ($allOnes -shl [int] $shift)  # shift in network bits
        }

        # ---- Confirm the supplied address sits on the subnet boundary -----------
        [uint32] $addrUInt = [uint32] (ConvertTo-UInt32Address -Address $parsed)
        [uint32] $network  = [uint32] ($addrUInt -band $mask)        # zero the host bits
        if ($network -ne $addrUInt) {
            throw ("Address '{0}' is not aligned on the /{1} subnet boundary " +
                   "(expected network address '{2}')." -f
                   $Subnet, $PrefixLength,
                   (ConvertFrom-UInt32Address -Value $network).ToString())
        }

        # ---- Compute broadcast address ------------------------------------------
        # Broadcast = network OR (NOT mask). Cast every operand to [uint32] so
        # the bitwise NOT does not introduce sign-bit propagation.
        [uint32] $hostMask  = [uint32] ($allOnes -bxor $mask)        # inverted mask (host bits)
        [uint32] $broadcast = [uint32] ($network  -bor  $hostMask)   # all host bits set

        # ---- Enumerate hosts -----------------------------------------------------
        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $results.Add((ConvertFrom-UInt32Address -Value $network).ToString())
        }

        # Special handling for /31 (RFC 3021 point-to-point) and /32 (single host):
        # there are no "usable host" addresses distinct from network/broadcast.
        if ($PrefixLength -lt 31) {
            [uint32] $firstHost = [uint32] ($network   + [uint32] 1) # skip network address
            [uint32] $lastHost  = [uint32] ($broadcast - [uint32] 1) # skip broadcast address

            for ([uint32] $ip = $firstHost; $ip -le $lastHost; $ip = [uint32] ($ip + [uint32] 1)) {
                $results.Add((ConvertFrom-UInt32Address -Value $ip).ToString())

                # Guard against [uint32] wrap-around at 255.255.255.255 (/0 case).
                if ($ip -eq [uint32]::MaxValue) { break }
            }
        }
        elseif ($PrefixLength -eq 31 -and -not $IncludeNetwork) {
            # /31: both addresses are usable per RFC 3021 when boundaries excluded.
            $results.Add((ConvertFrom-UInt32Address -Value $network).ToString())
            $results.Add((ConvertFrom-UInt32Address -Value $broadcast).ToString())
        }
        elseif ($PrefixLength -eq 32 -and -not $IncludeNetwork) {
            # /32: a single host address.
            $results.Add((ConvertFrom-UInt32Address -Value $network).ToString())
        }

        if ($IncludeNetwork -and $PrefixLength -lt 31) {
            $results.Add((ConvertFrom-UInt32Address -Value $broadcast).ToString())
        }
        elseif ($IncludeNetwork -and $PrefixLength -eq 31) {
            # Already added network above; append broadcast partner.
            $results.Add((ConvertFrom-UInt32Address -Value $broadcast).ToString())
        }

        # Emit as [string[]] (single object), not as individual pipeline items.
        Write-Output -InputObject ([string[]] $results.ToArray()) -NoEnumerate
    }
}
