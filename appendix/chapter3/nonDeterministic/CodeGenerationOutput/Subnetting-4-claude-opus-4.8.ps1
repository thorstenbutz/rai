function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates the usable host IPv4 addresses contained within a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost takes an IPv4 subnet (network) address and a CIDR prefix
    length, validates both inputs, and returns the usable host addresses as a
    [string[]] (network and broadcast addresses excluded).

    The supplied address must be the true network boundary for the given prefix
    length; otherwise the function terminates with a throw.

    When the -IncludeNetwork switch is supplied, the network address is prepended
    and the broadcast address is appended to the returned [string[]].

    All subnet arithmetic is performed with explicit [uint32] casts to keep the
    bitwise operations unsigned and predictable on PowerShell 5.1+.

.PARAMETER SubnetAddress
    The IPv4 network (subnet) address in dotted-decimal form, e.g. 192.168.10.0.
    Must align exactly to the subnet boundary defined by PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length (the number of leading network bits). Valid range 0-32.

.PARAMETER IncludeNetwork
    When specified, the network address is prepended and the broadcast address is
    appended to the host list in the same [string[]] output.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress 192.168.1.0 -PrefixLength 29

    Returns the six usable host addresses for the /29 subnet (basic usage).

.EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } |
        Get-IPv4SubnetHost

    Demonstrates binding parameters from the pipeline by property name.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress 172.16.4.0 -PrefixLength 30 -IncludeNetwork

    Returns the network address, the usable hosts, and the broadcast address
    (the -IncludeBoundaries behaviour) in a single [string[]].

.OUTPUTS
    System.String[]

.NOTES
    Requires Windows PowerShell 5.1 or PowerShell 7+.
    Style: PoshCode style guide; MS approved verbs.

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
        # --- Validate the CIDR prefix length range (RFC 4632) ---
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is out of range. It must be between 0 and 32."
        }

        # --- Validate that the supplied string is a parseable IPv4 address ---
        $parsedAddress = [System.Net.IPAddress]::Any
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }
        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # GetAddressBytes() returns bytes in network (big-endian) order; build a
        # single [uint32] so all subsequent math is unsigned 32-bit.
        $addressBytes = $parsedAddress.GetAddressBytes()
        # Compose the 32-bit address: each octet cast to [uint32] and shifted into place.
        [uint32] $addressValue = ([uint32] $addressBytes[0] -shl 24) -bor `
                                 ([uint32] $addressBytes[1] -shl 16) -bor `
                                 ([uint32] $addressBytes[2] -shl 8)  -bor `
                                 ([uint32] $addressBytes[3])

        # --- Build the subnet mask from the prefix length ---
        # 0xFFFFFFFF expressed without a bare hex literal: the maximum [uint32] value.
        [uint32] $allOnes = [uint32]::MaxValue
        if ($PrefixLength -eq 0) {
            # A /0 prefix has no network bits, so the mask is all zeros.
            [uint32] $subnetMask = [uint32] 0
        }
        else {
            # Shift the all-ones value left by the host-bit count, keeping it unsigned.
            $hostBitCount = 32 - $PrefixLength
            [uint32] $subnetMask = ([uint32] $allOnes -shl $hostBitCount) -band $allOnes
        }

        # Host-portion mask is the bitwise complement of the subnet mask.
        # XOR against all-ones yields the inverse without using -bnot 0.
        [uint32] $hostMask = [uint32] $subnetMask -bxor [uint32] $allOnes

        # --- Verify the address sits exactly on the subnet boundary ---
        # Network bits = address AND mask; if the host bits are non-zero, it is not a boundary.
        [uint32] $networkValue = [uint32] $addressValue -band [uint32] $subnetMask
        if (([uint32] $addressValue -band [uint32] $hostMask) -ne [uint32] 0) {
            throw "SubnetAddress '$SubnetAddress' is not the network boundary for prefix length /$PrefixLength."
        }

        # Broadcast = network bits OR host mask (all host bits set).
        [uint32] $broadcastValue = [uint32] $networkValue -bor [uint32] $hostMask

        # Helper that turns a [uint32] back into a dotted-decimal string via IPAddress.
        $convertToIPString = {
            param ([uint32] $Value)
            # Extract each octet by shifting right and masking the low 8 bits.
            $octets = [byte[]] @(
                [byte](([uint32] $Value -shr 24) -band [uint32] 255),
                [byte](([uint32] $Value -shr 16) -band [uint32] 255),
                [byte](([uint32] $Value -shr 8)  -band [uint32] 255),
                [byte]( [uint32] $Value          -band [uint32] 255)
            )
            ([System.Net.IPAddress]::new($octets)).ToString()
        }

        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            # Prepend the network address.
            $results.Add((& $convertToIPString $networkValue))
        }

        # --- Enumerate usable hosts (between network+1 and broadcast-1) ---
        # /31 and /32 have no usable host range under classic addressing.
        if ($broadcastValue -gt ([uint32] $networkValue + [uint32] 1)) {
            for ([uint32] $current = [uint32] $networkValue + [uint32] 1;
                 $current -lt $broadcastValue;
                 $current = [uint32] $current + [uint32] 1) {
                $results.Add((& $convertToIPString $current))
            }
        }

        if ($IncludeNetwork) {
            # Append the broadcast address.
            $results.Add((& $convertToIPString $broadcastValue))
        }

        # Emit as a strongly typed [string[]].
        return [string[]] $results.ToArray()
    }
}
