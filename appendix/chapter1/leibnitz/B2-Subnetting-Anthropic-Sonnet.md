---

Model: claude-sonnet-4-6
InputTokens: 279
OutputTokens: 1966
Price(Input): 3
Price(Output): 15
EstimatedCost(USD): 0.030327
StopReason: end_turn

---
```powershell
function Get-SubnetHostAddress {
<#
.SYNOPSIS
    Enumerates host IP addresses within an IPv4 subnet.

.DESCRIPTION
    Calculates and returns all usable host addresses within a given IPv4 subnet
    defined by a network address and CIDR prefix length. By default, the network
    (first) and broadcast (last) addresses are excluded. Use -IncludeNetwork to
    prepend the network address and append the broadcast address to the output.

    All bitwise arithmetic is performed using [uint32] to ensure unsigned 32-bit
    behavior consistent with IPv4 subnet mathematics.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet (e.g., '192.168.1.0'). Must be a valid
    IPv4 address that lies exactly on the subnet boundary defined by PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length (0–32) defining the subnet mask. Values outside this
    range are rejected.

.PARAMETER IncludeNetwork
    When specified, the network address is prepended and the broadcast address is
    appended to the returned [string[]] array, in addition to all host addresses.

.EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '10.0.0.0' -PrefixLength 29

    Returns the six usable host addresses in the /29 subnet:
    10.0.0.1 through 10.0.0.6.

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '192.168.10.0'; PrefixLength = 24 } |
        Get-SubnetHostAddress

    Demonstrates pipeline input via ValueFromPipelineByPropertyName. Returns
    192.168.10.1 through 192.168.10.254.

.EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns all four addresses in the /30 subnet including network and broadcast:
    172.16.0.0, 172.16.0.1, 172.16.0.2, 172.16.0.3.

.LINK
    https://www.rfc-editor.org/rfc/rfc950

.LINK
    https://www.rfc-editor.org/rfc/rfc1878

.LINK
    https://www.rfc-editor.org/rfc/rfc4632
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(
            Mandatory,
            ValueFromPipelineByPropertyName
        )]
        [string] $SubnetAddress,

        [Parameter(
            Mandatory,
            ValueFromPipelineByPropertyName
        )]
        [ValidateRange(0, 32)]
        [int] $PrefixLength,

        [Parameter()]
        [switch] $IncludeNetwork
    )

    process {
        #region — Input Validation

        # Attempt to parse the supplied string as a dotted-decimal IPv4 address.
        $parsedAddress = [System.Net.IPAddress]::None
        $parseSuccess  = [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedAddress)

        if (-not $parseSuccess) {
            throw "Invalid IPv4 address: '$SubnetAddress' could not be parsed."
        }

        # Reject anything that is not an IPv4 (InterNetwork) address family.
        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not an IPv4 address."
        }

        #endregion

        #region — Subnet Mathematics (all operands cast to [uint32])

        # Convert the 4-byte big-endian array returned by GetAddressBytes() into
        # a single [uint32] host-order integer so bitwise ops work correctly.
        $addrBytes = $parsedAddress.GetAddressBytes()
        # Shift each octet into its correct 8-bit lane and combine with bitwise OR.
        [uint32] $addrInt =
            ([uint32] $addrBytes[0] -shl 24) -bor
            ([uint32] $addrBytes[1] -shl 16) -bor
            ([uint32] $addrBytes[2] -shl 8)  -bor
            ([uint32] $addrBytes[3])

        # Build the subnet mask: shift the all-ones [uint32] value left by the
        # number of host bits. For a /24 this yields 0xFFFFFF00.
        # Special-case /0: a left-shift of 32 in .NET is a no-op on uint32,
        # so we explicitly set the mask to 0 for a host-bit count of 32.
        [uint32] $hostBits = [uint32](32 - $PrefixLength)
        if ($hostBits -eq [uint32] 32) {
            [uint32] $maskInt = [uint32] 0
        }
        else {
            # [uint32]::MaxValue == 4294967295 == all 32 bits set (avoids bare hex).
            [uint32] $maskInt = [uint32]::MaxValue -shl $hostBits
        }

        # The network address is the supplied address ANDed with the mask.
        [uint32] $networkInt = $addrInt -band $maskInt

        # Validate that the supplied address is on the subnet boundary:
        # if any host-bit is set the address is a host address, not a network address.
        if ($addrInt -ne $networkInt) {
            throw (
                "Address '$SubnetAddress' is not on the subnet boundary for /$PrefixLength. " +
                "Expected network address: $([System.Net.IPAddress]::new($networkInt).ToString())."
            )
        }

        # The broadcast address is the network address with all host bits set to 1.
        # We invert the mask by XORing it against all-ones to get the host mask, then OR.
        [uint32] $hostMask     = [uint32]::MaxValue -bxor $maskInt   # e.g. /24 → 0x000000FF
        [uint32] $broadcastInt = $networkInt -bor $hostMask

        #endregion

        #region — Address Enumeration

        # Collect output in a generic list for efficient appending.
        $result = [System.Collections.Generic.List[string]]::new()

        # Optionally prepend the network address as the first element.
        if ($IncludeNetwork) {
            $result.Add([System.Net.IPAddress]::new($networkInt).ToString())
        }

        # Enumerate host addresses: from (network + 1) up to (broadcast - 1).
        # For /31 and /32 this inner loop body never executes, which is correct
        # per RFC 3021 conventions handled here by simply returning no hosts.
        [uint32] $firstHost = $networkInt + [uint32] 1
        [uint32] $lastHost  = $broadcastInt - [uint32] 1

        if ($firstHost -le $lastHost) {
            for ([uint32] $current = $firstHost; $current -le $lastHost; $current++) {
                # Construct each host IP from the 32-bit integer representation.
                $result.Add([System.Net.IPAddress]::new($current).ToString())
            }
        }

        # Optionally append the broadcast address as the final element.
        if ($IncludeNetwork) {
            $result.Add([System.Net.IPAddress]::new($broadcastInt).ToString())
        }

        #endregion

        # Emit the collected addresses as a [string[]] array.
        Write-Output -InputObject $result.ToArray()
    }
}
```
