function Get-SubnetHostAddress {
<#
.SYNOPSIS
    Enumerates all host IP addresses within an IPv4 subnet.

.DESCRIPTION
    Get-SubnetHostAddress accepts an IPv4 subnet address and a CIDR prefix length,
    validates that the address lies on the correct subnet boundary, and returns a
    [string[]] of every usable host address in the subnet (excluding the network
    address and broadcast address by default).

    When the -IncludeNetwork switch is supplied the network address is prepended
    and the broadcast address is appended to the returned array so that callers
    can inspect or pass along the full range.

    All subnet arithmetic is performed with explicit [uint32] casts and bitwise
    operators so the logic is portable across Windows PowerShell 5.1 and
    PowerShell 7+.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet (e.g. '192.168.10.0').
    Must be a valid dotted-decimal IPv4 address that falls exactly on the
    boundary defined by the supplied prefix length.

.PARAMETER PrefixLength
    The CIDR prefix length as an integer in the range 0–32 (e.g. 24).
    /31 and /32 subnets are supported; they return an empty host array unless
    -IncludeNetwork is specified.

.PARAMETER IncludeNetwork
    When present, prepends the network (base) address and appends the broadcast
    address to the returned [string[]] output.

.EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '10.0.0.0' -PrefixLength 29

    Returns the six usable host addresses in the 10.0.0.0/29 subnet:
    10.0.0.1, 10.0.0.2, 10.0.0.3, 10.0.0.4, 10.0.0.5, 10.0.0.6

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '172.16.4.0'; PrefixLength = 22 } |
        Get-SubnetHostAddress -IncludeNetwork

    Pipes an object whose property names match the parameter names, returns all
    1022 host addresses for 172.16.4.0/22, prepended by 172.16.4.0 (network)
    and appended with 172.16.7.255 (broadcast).

.EXAMPLE
    @(
        [PSCustomObject]@{ SubnetAddress = '192.168.1.0';  PrefixLength = 24 }
        [PSCustomObject]@{ SubnetAddress = '192.168.2.128'; PrefixLength = 25 }
    ) | Get-SubnetHostAddress -IncludeNetwork

    Pipelines multiple subnet objects and returns the full address range
    (network + hosts + broadcast) for each subnet in sequence.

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

        # CIDR prefix length 0–32
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $PrefixLength,

        # Prepend network address and append broadcast address to output
        [Parameter()]
        [switch] $IncludeNetwork
    )

    process {

        #region ── Validate PrefixLength ──────────────────────────────────────
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range. Must be an integer between 0 and 32."
        }
        #endregion

        #region ── Validate SubnetAddress is a well-formed IPv4 address ───────
        $parsedIP = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedIP)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }
        if ($parsedIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address."
        }
        #endregion

        #region ── Convert IPv4 bytes to [uint32] in network (big-endian) order ─
        $addrBytes = $parsedIP.GetAddressBytes()

        # Shift each octet into its correct position; cast to [uint32] before
        # every shift to prevent sign-extension that would occur with [int32].
        $addrUInt32 = ([uint32]$addrBytes[0] -shl 24) -bor `
                      ([uint32]$addrBytes[1] -shl 16) -bor `
                      ([uint32]$addrBytes[2] -shl  8) -bor `
                       [uint32]$addrBytes[3]
        #endregion

        #region ── Build subnet mask from prefix length ────────────────────────
        if ($PrefixLength -eq 0) {
            # Special case: a /0 mask is all zeros; shifting [uint32] by 32 is
            # undefined in .NET (wraps to shift-by-0), so assign directly.
            $maskUInt32 = [uint32] 0
        }
        else {
            # Left-shift 1 by (32 – prefix) positions to set only the host bits,
            # then subtract 1 to get a contiguous host-bit mask, and invert with
            # XOR against the all-ones value to produce the network mask.
            # All operands are [uint32] to avoid signed-integer overflow.
            $hostBits   = [uint32](32 - $PrefixLength)
            $hostMask   = ([uint32] 1 -shl $hostBits) - [uint32] 1  # e.g. 0x000000FF for /24
            $allOnes    = [uint32]::MaxValue                          # 0xFFFFFFFF — avoids bare hex or -bnot 0
            $maskUInt32 = $allOnes -bxor $hostMask                   # invert host mask → network mask
        }
        #endregion

        #region ── Validate address lies on the subnet boundary ───────────────
        # ANDing the address with the subnet mask must equal the address itself;
        # any set host bits mean the address is not a true network address.
        $networkUInt32 = $addrUInt32 -band $maskUInt32

        if ($networkUInt32 -ne $addrUInt32) {
            $correctNetwork = [System.Net.IPAddress]::new(
                [byte[]]@(
                    ($networkUInt32 -shr 24) -band [uint32] 255
                    ($networkUInt32 -shr 16) -band [uint32] 255
                    ($networkUInt32 -shr  8) -band [uint32] 255
                     $networkUInt32          -band [uint32] 255
                )
            )
            throw "SubnetAddress '$SubnetAddress' does not lie on the /$PrefixLength subnet boundary. " +
                  "Did you mean '$($correctNetwork.ToString())'?"
        }
        #endregion

        #region ── Derive broadcast address ───────────────────────────────────
        $hostMaskUInt32   = $allOnes -bxor $maskUInt32  # host-bit mask (same as $hostMask above)
        # ORing the network address with the host mask sets all host bits → broadcast
        $broadcastUInt32  = $networkUInt32 -bor $hostMaskUInt32
        #endregion

        #region ── Helper: convert a [uint32] to dotted-decimal [string] ──────
        $uint32ToIPString = {
            param ([uint32] $Value)
            [System.Net.IPAddress]::new(
                [byte[]]@(
                    ($Value -shr 24) -band [uint32] 255   # most-significant octet
                    ($Value -shr 16) -band [uint32] 255
                    ($Value -shr  8) -band [uint32] 255
                     $Value          -band [uint32] 255   # least-significant octet
                )
            ).ToString()
        }
        #endregion

        #region ── Enumerate addresses ────────────────────────────────────────
        $results = [System.Collections.Generic.List[string]]::new()

        # Prepend network address when -IncludeNetwork is requested
        if ($IncludeNetwork) {
            $results.Add((& $uint32ToIPString $networkUInt32))
        }

        # First host address is network + 1; last host is broadcast - 1.
        # For /31 (2 addresses) and /32 (1 address) this range is empty, which
        # is intentional — RFC 3021 notwithstanding, we stay conservative.
        $firstHost = $networkUInt32   + [uint32] 1
        $lastHost  = $broadcastUInt32 - [uint32] 1

        if ($firstHost -le $lastHost) {
            # Iterate every host address using [uint32] arithmetic to avoid
            # sign issues near the 0x80000000 boundary.
            for ($current = $firstHost; $current -le $lastHost; $current++) {
                $results.Add((& $uint32ToIPString $current))

                # Guard against infinite loop if $lastHost is [uint32]::MaxValue
                # (only possible in a /0 or /1 with broadcast = 255.255.255.255)
                if ($current -eq [uint32]::MaxValue) { break }
            }
        }

        # Append broadcast address when -IncludeNetwork is requested
        if ($IncludeNetwork) {
            $results.Add((& $uint32ToIPString $broadcastUInt32))
        }
        #endregion

        # Emit as [string[]] — callers receive a typed array
        , [string[]] $results.ToArray()
    }
}
