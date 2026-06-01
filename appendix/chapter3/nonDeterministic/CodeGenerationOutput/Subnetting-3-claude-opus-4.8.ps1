function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates the usable host IPv4 addresses contained within a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost takes an IPv4 subnet (network) address together with a
    CIDR prefix length and returns the list of usable host addresses inside that
    subnet as a [string[]]. By default the network address (all host bits 0) and
    the broadcast address (all host bits 1) are excluded so that only assignable
    host addresses are returned.

    The function validates that:
      * the CIDR prefix length is an integer between 0 and 32,
      * the supplied subnet address is a syntactically valid IPv4 address, and
      * the supplied address actually sits on the subnet boundary (i.e. all host
        bits are zero for the given prefix length).
    Any validation failure terminates the function with a throw.

    All subnet math is performed with unsigned 32-bit integers ([uint32]); every
    operand involved in a bitwise operation is explicitly cast to [uint32] to
    avoid PowerShell's default signed-integer promotion. The host mask is derived
    without using bare hexadecimal literals or "-bnot 0".

    Use the -IncludeNetwork switch to prepend the network address and append the
    broadcast address to the returned [string[]].

.PARAMETER SubnetAddress
    The IPv4 subnet (network) address in dotted-decimal notation, e.g.
    "192.168.1.0". The address must lie exactly on the subnet boundary for the
    supplied prefix length.

.PARAMETER PrefixLength
    The CIDR prefix length (0-32) that defines the size of the subnet.

.PARAMETER IncludeNetwork
    When specified, the network address is prepended and the broadcast address is
    appended to the output, surrounding the usable host range.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29

    Basic usage. Returns the six usable host addresses for the /29 subnet
    (192.168.1.1 through 192.168.1.6), excluding the network and broadcast
    addresses.

.EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } |
        Get-IPv4SubnetHost

    Pipeline usage. Properties on the incoming object bind by property name and
    the two usable host addresses (10.0.0.1 and 10.0.0.2) are returned.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.4.0' -PrefixLength 30 -IncludeNetwork

    -IncludeBoundaries usage. Returns the network address (172.16.4.0) first, then
    the usable hosts (172.16.4.1, 172.16.4.2), then the broadcast address
    (172.16.4.3).

.OUTPUTS
    System.String[]

.NOTES
    Author : PowerShell expert
    Requires: Windows PowerShell 5.1 or later.

.LINK
    https://www.rfc-editor.org/rfc/rfc950   # Internet Standard Subnetting Procedure

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  # Variable Length Subnet Table For IPv4

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  # Classless Inter-domain Routing (CIDR)
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]
        $IncludeNetwork
    )

    process {
        # --- Validate the CIDR prefix length ---------------------------------
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range; it must be between 0 and 32."
        }

        # --- Validate the IPv4 address syntax --------------------------------
        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedAddress) -or
            $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # GetAddressBytes returns the address in network (big-endian) byte order.
        $addressBytes = $parsedAddress.GetAddressBytes()

        # Assemble the four octets into a single big-endian [uint32]. Each octet
        # is cast to [uint32] before being shifted so the high bits never spill
        # into a signed [int].
        [uint32] $addressValue = ([uint32] $addressBytes[0] -shl 24) -bor `
                                 ([uint32] $addressBytes[1] -shl 16) -bor `
                                 ([uint32] $addressBytes[2] -shl 8)  -bor `
                                 ([uint32] $addressBytes[3])

        # --- Build the subnet (network) mask as a [uint32] -------------------
        # The total number of addresses in the block is 2^(32 - prefix). The host
        # mask is that count minus one (all host bits set). For a /0 the block
        # spans the whole 32-bit space, which 2^32 - 1 represents directly.
        [uint32] $hostBitCount = [uint32] (32 - $PrefixLength)
        [uint32] $addressCount = [uint32] [System.Math]::Pow(2, $hostBitCount)  # number of addresses in the block
        [uint32] $hostMask     = [uint32] ($addressCount - [uint32] 1)          # all host bits set (e.g. 0.0.0.255 for /24)

        # The network mask is the bitwise complement of the host mask. Casting to
        # [uint32] keeps it unsigned and avoids using "-bnot 0".
        [uint32] $networkMask  = [uint32] (-bnot [uint32] $hostMask)            # all network bits set

        # --- Validate that the address sits on the subnet boundary -----------
        # ANDing the supplied address with the network mask must yield the same
        # address; otherwise host bits are set and it is not a network address.
        [uint32] $maskedAddress = [uint32] ([uint32] $addressValue -band [uint32] $networkMask)  # zero out host bits
        if ($maskedAddress -ne $addressValue) {
            throw "SubnetAddress '$SubnetAddress' is not the network address for prefix /$PrefixLength."
        }

        # --- Compute the network and broadcast boundary values ---------------
        [uint32] $networkValue   = [uint32] $maskedAddress                                       # all host bits 0
        [uint32] $broadcastValue = [uint32] ([uint32] $networkValue -bor [uint32] $hostMask)     # all host bits 1

        # Local helper that turns a big-endian [uint32] back into an IPv4 string
        # via [System.Net.IPAddress].ToString().
        function ConvertTo-IPString {
            param ([uint32] $Value)

            # Extract each octet by shifting and masking with a [uint32] 0xFF.
            [byte[]] $octets = @(
                [byte] (([uint32] $Value -shr 24) -band [uint32] 255)  # high octet
                [byte] (([uint32] $Value -shr 16) -band [uint32] 255)
                [byte] (([uint32] $Value -shr 8)  -band [uint32] 255)
                [byte] ( [uint32] $Value           -band [uint32] 255)  # low octet
            )
            ([System.Net.IPAddress]::new($octets)).ToString()
        }

        # --- Enumerate the usable host range ---------------------------------
        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $results.Add((ConvertTo-IPString -Value $networkValue))   # prepend network address
        }

        # /31 and /32 blocks have no conventional usable-host range between the
        # network and broadcast addresses, so the host loop simply yields nothing.
        if ($networkValue -lt $broadcastValue) {
            for ([uint32] $current = [uint32] ($networkValue + [uint32] 1);
                 $current -lt $broadcastValue;
                 $current = [uint32] ($current + [uint32] 1)) {        # walk host bits 1..(N-2)
                $results.Add((ConvertTo-IPString -Value $current))
            }
        }

        if ($IncludeNetwork) {
            $results.Add((ConvertTo-IPString -Value $broadcastValue)) # append broadcast address
        }

        # Emit as a [string[]].
        return [string[]] $results.ToArray()
    }
}
