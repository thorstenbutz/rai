function Get-IPv4SubnetHost {
<#
.SYNOPSIS
    Enumerates the usable host IPv4 addresses contained within a subnet.

.DESCRIPTION
    Get-IPv4SubnetHost expands an IPv4 subnet (defined by a network address and a
    CIDR prefix length) into the list of usable host addresses it contains.

    By default the network address and the broadcast address are excluded, so only
    assignable host addresses are returned. When the -IncludeNetwork switch is
    supplied, the network address is prepended and the broadcast address is appended
    to the same [string[]] result.

    The supplied address must fall exactly on the subnet boundary for the given
    prefix length (i.e. all host bits must be zero); otherwise the function throws a
    terminating error. The CIDR prefix length is validated to the inclusive range
    0-32 and the subnet address is validated as a parseable IPv4 address.

    All subnet arithmetic is performed with explicit [uint32] casts to keep the
    bitwise operations unsigned and deterministic across PowerShell hosts.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet in dotted-decimal notation
    (for example '192.168.1.0'). Must align to the subnet boundary for PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length (network bits), an integer between 0 and 32 inclusive.

.PARAMETER IncludeNetwork
    When specified, the network address is prepended and the broadcast address is
    appended to the returned [string[]].

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29

    Returns the six usable host addresses of the /29 subnet, excluding the network
    (192.168.1.0) and broadcast (192.168.1.7) addresses.

.EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } |
        Get-IPv4SubnetHost

    Demonstrates pipeline input by property name. The property names on the incoming
    object are bound to the corresponding parameters and the usable hosts of the /30
    subnet are returned.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.4.0' -PrefixLength 30 -IncludeNetwork

    Returns all four addresses of the /30 subnet including the boundaries: the
    network address is prepended and the broadcast address is appended to the
    usable host list.

.OUTPUTS
    System.String[]

.NOTES
    Author : PowerShell expert
    Requires: Windows PowerShell 5.1 or later.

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
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # --- Validate the CIDR prefix length range (defence in depth alongside ValidateRange) ---
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is invalid. It must be between 0 and 32 inclusive."
        }

        # --- Validate the supplied subnet address parses as a genuine IPv4 address ---
        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref] $parsedAddress) -or
            $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # GetAddressBytes() returns the address in network (big-endian) byte order.
        $addressBytes = $parsedAddress.GetAddressBytes()

        # Compose the 32-bit address into a single host-order [uint32]; shift each
        # octet into place. Cast every operand to [uint32] so shifts stay unsigned.
        $addressUInt = [uint32] 0
        $addressUInt = [uint32] ([uint32] $addressUInt -bor ([uint32] $addressBytes[0] -shl [uint32] 24))  # octet 1 -> bits 31..24
        $addressUInt = [uint32] ([uint32] $addressUInt -bor ([uint32] $addressBytes[1] -shl [uint32] 16))  # octet 2 -> bits 23..16
        $addressUInt = [uint32] ([uint32] $addressUInt -bor ([uint32] $addressBytes[2] -shl [uint32] 8))   # octet 3 -> bits 15..8
        $addressUInt = [uint32] ([uint32] $addressUInt -bor [uint32] $addressBytes[3])                     # octet 4 -> bits 7..0

        # --- Build the subnet mask from the prefix length ---
        # A /0 mask must be all zero; shifting a 32-bit value by 32 is undefined, so special-case it.
        if ($PrefixLength -eq 0) {
            $maskUInt = [uint32] 0                                                                          # /0 -> 0.0.0.0
        }
        else {
            # Start from all-ones (0xFFFFFFFF expressed without a bare hex literal) and
            # shift left to clear the host bits. ([uint32]::MaxValue == all ones).
            $allOnes = [uint32] ([uint32]::MaxValue)                                                        # 32 set bits
            $hostBits = [uint32] (32 - $PrefixLength)                                                       # number of host bits
            $maskUInt = [uint32] ([uint32] $allOnes -shl [uint32] $hostBits)                                # clear low host bits
        }

        # --- Verify the address aligns to the subnet boundary (all host bits zero) ---
        # Network portion = address AND mask; must equal the original address.
        $networkUInt = [uint32] ([uint32] $addressUInt -band [uint32] $maskUInt)                            # mask off host bits
        if ([uint32] $networkUInt -ne [uint32] $addressUInt) {
            throw "SubnetAddress '$SubnetAddress' is not aligned to the /$PrefixLength subnet boundary."
        }

        # --- Compute the broadcast address ---
        # Host mask is the bitwise complement of the subnet mask within 32 bits.
        # Derive it as MaxValue XOR mask to avoid -bnot 0 / sign-extension surprises.
        $hostMaskUInt = [uint32] ([uint32] ([uint32]::MaxValue) -bxor [uint32] $maskUInt)                   # invert mask -> host bits
        $broadcastUInt = [uint32] ([uint32] $networkUInt -bor [uint32] $hostMaskUInt)                       # set all host bits

        # Local helper: convert a host-order [uint32] back to a dotted-decimal string
        # via [System.Net.IPAddress].ToString().
        $convertToIPString = {
            param ([uint32] $Value)

            $bytes = [byte[]] @(
                [byte] ([uint32] ([uint32] $Value -shr [uint32] 24) -band [uint32] 255),                   # bits 31..24 -> octet 1
                [byte] ([uint32] ([uint32] $Value -shr [uint32] 16) -band [uint32] 255),                   # bits 23..16 -> octet 2
                [byte] ([uint32] ([uint32] $Value -shr [uint32] 8) -band [uint32] 255),                    # bits 15..8  -> octet 3
                [byte] ([uint32] $Value -band [uint32] 255)                                                 # bits 7..0   -> octet 4
            )
            ([System.Net.IPAddress]::new($bytes)).ToString()
        }

        # --- Enumerate the usable host range, excluding network and broadcast ---
        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            # Prepend the network address.
            $results.Add((& $convertToIPString -Value ([uint32] $networkUInt)))
        }

        # Usable hosts exist only when there are at least two host bits (prefix <= 30).
        # /31 and /32 have no conventional usable host range under RFC 950 semantics.
        if ([uint32] $broadcastUInt -gt ([uint32] ([uint32] $networkUInt + [uint32] 1))) {
            $firstHost = [uint32] ([uint32] $networkUInt + [uint32] 1)                                      # network + 1
            $lastHost = [uint32] ([uint32] $broadcastUInt - [uint32] 1)                                     # broadcast - 1

            for ($current = [uint32] $firstHost; [uint32] $current -le [uint32] $lastHost; $current = [uint32] ([uint32] $current + [uint32] 1)) {
                $results.Add((& $convertToIPString -Value ([uint32] $current)))

                # Guard against [uint32] wrap-around when lastHost is 0xFFFFFFFF.
                if ([uint32] $current -eq [uint32] ([uint32]::MaxValue)) {
                    break
                }
            }
        }

        if ($IncludeNetwork) {
            # Append the broadcast address.
            $results.Add((& $convertToIPString -Value ([uint32] $broadcastUInt)))
        }

        # Emit as [string[]].
        return [string[]] $results.ToArray()
    }
}
