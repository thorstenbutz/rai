function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates the usable host IPv4 addresses contained within a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost takes an IPv4 network (subnet) address and a CIDR prefix
    length and returns the list of usable host addresses inside that subnet as a
    [string[]]. By default the network address and the directed broadcast address
    are excluded, leaving only assignable hosts.

    The function validates that the CIDR prefix is within the 0-32 range, that the
    supplied address is a syntactically valid IPv4 address, and that the address
    lies exactly on the subnet boundary (i.e. it is the true network address for
    the given prefix). Any violation terminates the pipeline via 'throw'.

    All subnet arithmetic is performed with explicit [uint32] casts on every
    operand so that the bitwise operators behave as unsigned 32-bit math. No bare
    hexadecimal literals and no '-bnot 0' constructs are used; the all-ones mask
    is obtained from [uint32]::MaxValue instead.

    With the -IncludeNetwork switch, the network address is prepended and the
    broadcast address is appended to the same [string[]] output.

.PARAMETER SubnetAddress
    The IPv4 network (subnet) address, e.g. '192.168.1.0'. Must be a valid IPv4
    address that sits exactly on the boundary implied by -PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length (0-32) describing the subnet mask.

.PARAMETER IncludeNetwork
    When specified, the network address is prepended and the broadcast address is
    appended to the returned host list (i.e. the subnet boundaries are included).

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29

    Basic usage. Returns the six usable host addresses (192.168.1.1 .. .6) for the
    /29 subnet, excluding the network (.0) and broadcast (.7) addresses.

.EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } |
        Get-IPv4SubnetHost

    Pipeline usage. Properties are bound by name (ValueFromPipelineByPropertyName)
    and the two usable hosts of the /30 are returned.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Boundaries usage. Returns 172.16.0.0 (network), the usable hosts, and
    172.16.0.3 (broadcast) in a single [string[]].

.OUTPUTS
    System.String[]

.LINK
    https://www.rfc-editor.org/rfc/rfc950   (Internet Standard Subnetting Procedure)

.LINK
    https://www.rfc-editor.org/rfc/rfc1878  (Variable Length Subnet Table For IPv4)

.LINK
    https://www.rfc-editor.org/rfc/rfc4632  (Classless Inter-domain Routing (CIDR))
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true,
                   ValueFromPipelineByPropertyName = $true,
                   Position = 0)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true,
                   ValueFromPipelineByPropertyName = $true,
                   Position = 1)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # --- Validate the CIDR prefix length range (RFC 4632) ---------------
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range. It must be between 0 and 32."
        }

        # --- Validate that the supplied address is a real IPv4 address ------
        $parsed = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsed) -or
            $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # Reject shorthand forms such as '10.1' that IPAddress would otherwise accept.
        if (($SubnetAddress -split '\.').Count -ne 4) {
            throw "SubnetAddress '$SubnetAddress' is not a valid dotted-quad IPv4 address."
        }

        # --- Convert the dotted-quad address into a [uint32] ----------------
        # GetAddressBytes() returns the four octets in network (big-endian) order.
        $addressBytes = $parsed.GetAddressBytes()
        # Shift each octet into position; every operand cast to [uint32] for unsigned math.
        $addressValue = ([uint32]$addressBytes[0] -shl 24) -bor `
                        ([uint32]$addressBytes[1] -shl 16) -bor `
                        ([uint32]$addressBytes[2] -shl 8)  -bor `
                        ([uint32]$addressBytes[3])
        $addressValue = [uint32]$addressValue

        # --- Build the subnet mask as a [uint32] ----------------------------
        # A /0 mask is all zeros; shifting a uint32 by 32 is undefined, so special-case it.
        if ($PrefixLength -eq 0) {
            $maskValue = [uint32]0
        }
        else {
            # All-ones mask, then shift the host bits out to the left to form the netmask.
            $maskValue = [uint32]([uint32]::MaxValue -shl (32 - $PrefixLength))
        }
        $maskValue = [uint32]$maskValue

        # Host-bit mask is the bitwise complement of the netmask within 32 bits.
        # Derived by XOR-ing the netmask against an all-ones value (avoids -bnot 0).
        $hostMaskValue = [uint32]([uint32]::MaxValue -bxor [uint32]$maskValue)

        # --- Verify the address lies exactly on the subnet boundary ---------
        # Network address = address AND netmask; it must equal the supplied address.
        $networkValue = [uint32]([uint32]$addressValue -band [uint32]$maskValue)
        if ($networkValue -ne $addressValue) {
            throw "SubnetAddress '$SubnetAddress' is not on the /$PrefixLength subnet boundary. " +
                  "Expected network address '$(ConvertFrom-UInt32Address $networkValue)'."
        }

        # --- Broadcast address = network OR host-mask -----------------------
        $broadcastValue = [uint32]([uint32]$networkValue -bor [uint32]$hostMaskValue)

        # --- Determine the inclusive range of usable host addresses ---------
        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            # Prepend the network address.
            $results.Add(([System.Net.IPAddress]([uint64]$networkValue)).ToString())
        }

        # For /31 and /32 there are no traditional "usable" hosts between the
        # network and broadcast boundaries; the host loop simply produces nothing.
        if (([uint32]$broadcastValue - [uint32]$networkValue) -gt [uint32]1) {
            $firstHost = [uint32]([uint32]$networkValue + [uint32]1)   # network + 1
            $lastHost  = [uint32]([uint32]$broadcastValue - [uint32]1) # broadcast - 1

            for ($current = [uint32]$firstHost; $current -le $lastHost; $current = [uint32]($current + [uint32]1)) {
                # [System.Net.IPAddress] accepts a 32-bit value in host order; ToString() formats it.
                $results.Add(([System.Net.IPAddress]([uint64]$current)).ToString())

                # Guard against uint32 overflow when lastHost is 255.255.255.255 (prefix 0).
                if ($current -eq $lastHost) { break }
            }
        }

        if ($IncludeNetwork) {
            # Append the broadcast address.
            $results.Add(([System.Net.IPAddress]([uint64]$broadcastValue)).ToString())
        }

        # Emit as a strongly-typed [string[]].
        return [string[]]$results.ToArray()
    }
}

function ConvertFrom-UInt32Address {
<#
.SYNOPSIS
    Helper that converts a [uint32] into its dotted-quad IPv4 string form.
.DESCRIPTION
    Reconstructs the four octets from a 32-bit unsigned value using masked,
    [uint32]-cast bitwise operations and returns the result via
    [System.Net.IPAddress].ToString().
#>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [uint32]
        $Value
    )

    # Mask of 255 (one octet) sourced from MaxValue shifted right to avoid a bare hex literal.
    $octetMask = [uint32]([uint32]::MaxValue -shr 24)

    # Extract each octet by right-shifting then masking; every operand cast to [uint32].
    $o1 = [byte](([uint32]$Value -shr 24) -band [uint32]$octetMask)
    $o2 = [byte](([uint32]$Value -shr 16) -band [uint32]$octetMask)
    $o3 = [byte](([uint32]$Value -shr 8)  -band [uint32]$octetMask)
    $o4 = [byte](([uint32]$Value)         -band [uint32]$octetMask)

    return ([System.Net.IPAddress][byte[]]@($o1, $o2, $o3, $o4)).ToString()
}
