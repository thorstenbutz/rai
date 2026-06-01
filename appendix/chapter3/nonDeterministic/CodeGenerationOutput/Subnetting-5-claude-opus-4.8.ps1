function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates the usable host IPv4 addresses contained in a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost calculates every usable host address for a given IPv4
    network address and CIDR prefix length. The supplied address must fall
    exactly on the subnet boundary (i.e. it must be the true network address
    for the given prefix); otherwise the function throws a terminating error.

    By default only usable hosts are returned, with the network address and
    the broadcast address excluded. When the -IncludeNetwork switch is used,
    the network address is prepended and the broadcast address is appended to
    the same [string[]] result.

    All bitwise and subnet-math operations cast their operands to [uint32] to
    guarantee unsigned 32-bit arithmetic on PowerShell 5.1+.

.PARAMETER SubnetAddress
    The IPv4 network (subnet) address in dotted-decimal notation, for example
    '192.168.1.0'. Accepts pipeline input by property name.

.PARAMETER PrefixLength
    The CIDR prefix length (0-32). Accepts pipeline input by property name.

.PARAMETER IncludeNetwork
    When specified, prepends the network address and appends the broadcast
    address to the returned [string[]].

.INPUTS
    System.String, System.Int32. Objects with SubnetAddress and PrefixLength
    properties can be piped to this function.

.OUTPUTS
    System.String[]

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29

    Returns the six usable host addresses for 192.168.1.0/29.

.EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } |
        Get-IPv4SubnetHost

    Demonstrates pipeline input by property name; returns the two usable hosts
    of 10.0.0.0/30.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.5.0' -PrefixLength 28 -IncludeNetwork

    Returns the network address, all usable hosts, and the broadcast address
    for 172.16.5.0/28.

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
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # --- Validate CIDR prefix range -------------------------------------
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range. Valid CIDR prefix lengths are 0-32."
        }

        # --- Validate and parse the IPv4 address ----------------------------
        $parsedAddress = [System.Net.IPAddress]::Any
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedAddress) -or
            $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # GetAddressBytes returns the address in network (big-endian) order.
        $addressBytes = $parsedAddress.GetAddressBytes()

        # Pack the four octets into a single big-endian [uint32]; each octet is
        # cast to [uint32] and shifted into its position (no bare hex literals).
        $addressValue = ([uint32] $addressBytes[0] * [uint32] 16777216) -bor `  # octet 1 << 24
                        ([uint32] $addressBytes[1] * [uint32] 65536)    -bor `  # octet 2 << 16
                        ([uint32] $addressBytes[2] * [uint32] 256)      -bor `  # octet 3 << 8
                         [uint32] $addressBytes[3]                              # octet 4 << 0
        $addressValue = [uint32] $addressValue

        # --- Build the subnet mask from the prefix length -------------------
        # A /0 mask is all zeros; otherwise left-shift an all-ones value so the
        # high-order PrefixLength bits are set. Operands are cast to [uint32].
        $allOnes = [uint32] 4294967295  # 2^32 - 1, the all-ones mask (avoids -bnot 0)
        if ($PrefixLength -eq 0) {
            $maskValue = [uint32] 0      # /0 has no network bits set
        }
        else {
            $hostBitCount = [int] (32 - $PrefixLength)
            # Shift left by the number of host bits to clear the low-order bits.
            $maskValue = [uint32] (([uint32] $allOnes -shl $hostBitCount) -band [uint32] $allOnes)
        }

        # --- Verify the address lies on the subnet boundary -----------------
        # Network address = address AND mask. If it differs from the supplied
        # value, the address is not a valid network boundary for this prefix.
        $networkValue = [uint32] ([uint32] $addressValue -band [uint32] $maskValue)
        if ([uint32] $networkValue -ne [uint32] $addressValue) {
            throw "SubnetAddress '$SubnetAddress' is not the network boundary for prefix /$PrefixLength."
        }

        # --- Compute the broadcast address ----------------------------------
        # Host mask = inverse of the subnet mask (all host bits set), obtained
        # by XOR with the all-ones value. Broadcast = network OR host mask.
        $hostMaskValue   = [uint32] ([uint32] $maskValue -bxor [uint32] $allOnes)          # invert mask
        $broadcastValue  = [uint32] ([uint32] $networkValue -bor [uint32] $hostMaskValue)  # set host bits

        # Local helper: convert a [uint32] back to a dotted-decimal string via
        # [System.Net.IPAddress].ToString(), extracting octets big-endian.
        $toIPString = {
            param ([uint32] $Value)
            $byte1 = [byte] (([uint32] $Value -shr 24) -band [uint32] 255)  # high octet
            $byte2 = [byte] (([uint32] $Value -shr 16) -band [uint32] 255)
            $byte3 = [byte] (([uint32] $Value -shr 8)  -band [uint32] 255)
            $byte4 = [byte]  ([uint32] $Value          -band [uint32] 255)  # low octet
            ([System.Net.IPAddress]::new([byte[]] @($byte1, $byte2, $byte3, $byte4))).ToString()
        }

        # --- Enumerate usable hosts (exclude network and broadcast) ---------
        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $results.Add((& $toIPString -Value $networkValue))  # prepend network address
        }

        # For /31 and /32 there are no "usable" hosts between boundaries.
        if ([uint32] $broadcastValue -gt ([uint32] $networkValue + [uint32] 1)) {
            $firstHostValue = [uint32] ([uint32] $networkValue + [uint32] 1)    # first usable host
            $lastHostValue  = [uint32] ([uint32] $broadcastValue - [uint32] 1)  # last usable host
            for ($current = [uint32] $firstHostValue; $current -le [uint32] $lastHostValue; $current = [uint32] ($current + [uint32] 1)) {
                $results.Add((& $toIPString -Value ([uint32] $current)))
                # Guard against [uint32] overflow when lastHost is the maximum value.
                if ([uint32] $current -eq [uint32] $lastHostValue) { break }
            }
        }

        if ($IncludeNetwork) {
            $results.Add((& $toIPString -Value $broadcastValue))  # append broadcast address
        }

        # Emit the collected addresses as a [string[]].
        return [string[]] $results.ToArray()
    }
}
