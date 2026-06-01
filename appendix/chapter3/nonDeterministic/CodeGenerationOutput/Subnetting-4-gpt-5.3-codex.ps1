function Get-IPv4SubnetHost {
<##
.SYNOPSIS
Returns IPv4 host addresses for a subnet in CIDR notation.

.DESCRIPTION
Given an IPv4 subnet address and CIDR prefix length, this function validates the
inputs, verifies the address is aligned to the subnet boundary, and returns host
addresses as [string[]]. By default, network and broadcast addresses are excluded.
Use -IncludeNetwork to prepend the network address and append the broadcast address.

.EXAMPLE
PS> Get-IPv4SubnetHost -SubnetAddress '192.168.10.0' -PrefixLength 24
Returns all usable host addresses from 192.168.10.1 through 192.168.10.254.

.EXAMPLE
PS> [pscustomobject]@{ SubnetAddress = '10.20.30.0'; PrefixLength = 28 } | Get-IPv4SubnetHost
Demonstrates pipeline input by property name.

.EXAMPLE
PS> Get-IPv4SubnetHost -SubnetAddress '172.16.5.0' -PrefixLength 30 -IncludeNetwork
Returns a [string[]] that includes network and broadcast boundaries along with any hosts.

.LINK
https://www.rfc-editor.org/rfc/rfc950

.LINK
https://www.rfc-editor.org/rfc/rfc1878

.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 format and ensure AddressFamily is InterNetwork.
        $parsedIp = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIp) -or
            $parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }

        # Validate CIDR prefix range explicitly for terminating behavior.
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength must be in the range 0..32. Received: $PrefixLength."
        }

        # Convert IPv4 bytes to UInt32 using shifts/OR for subnet math.
        $ipBytes = $parsedIp.GetAddressBytes()
        $ipUInt32 =
            (([uint32]$ipBytes[0] -shl 24) -bor
             ([uint32]$ipBytes[1] -shl 16) -bor
             ([uint32]$ipBytes[2] -shl 8)  -bor
             [uint32]$ipBytes[3])

        # Build subnet mask: /0 -> 0, otherwise left-shift all-ones mask.
        if ($PrefixLength -eq 0) {
            $maskUInt32 = [uint32]0
        }
        else {
            $maskUInt32 = (([uint32]::MaxValue -shl ([int](32 - $PrefixLength))) -band [uint32]::MaxValue)
        }

        # Compute network as IP AND mask.
        $networkUInt32 = ([uint32]$ipUInt32 -band [uint32]$maskUInt32)

        # Ensure provided address is exactly on the subnet boundary.
        if ([uint32]$ipUInt32 -ne [uint32]$networkUInt32) {
            throw "Address '$SubnetAddress/$PrefixLength' is not a subnet boundary address. Expected network address does not match input."
        }

        # Compute broadcast as network OR wildcard (inverse mask via XOR with all-ones).
        $wildcardUInt32 = ([uint32]::MaxValue -bxor [uint32]$maskUInt32)
        $broadcastUInt32 = ([uint32]$networkUInt32 -bor [uint32]$wildcardUInt32)

        # Local helper: convert UInt32 IPv4 value to dotted-quad string.
        function Convert-UInt32ToIPv4String {
            param(
                [Parameter(Mandatory = $true)]
                [uint32]$Value
            )

            $bytes = [byte[]]@(
                [byte]((([uint32]$Value -shr 24) -band [uint32]255)),
                [byte]((([uint32]$Value -shr 16) -band [uint32]255)),
                [byte]((([uint32]$Value -shr 8)  -band [uint32]255)),
                [byte](([uint32]$Value -band [uint32]255))
            )

            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }

        $result = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork.IsPresent) {
            [void]$result.Add((Convert-UInt32ToIPv4String -Value ([uint32]$networkUInt32)))
        }

        # Add usable hosts only (exclude network/broadcast): valid host range exists only for prefixes <= /30.
        if ($PrefixLength -le 30) {
            for ($current = [uint32]($networkUInt32 + 1); $current -lt [uint32]$broadcastUInt32; $current++) {
                [void]$result.Add((Convert-UInt32ToIPv4String -Value ([uint32]$current)))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            [void]$result.Add((Convert-UInt32ToIPv4String -Value ([uint32]$broadcastUInt32)))
        }

        return ,$result.ToArray()
    }
}
