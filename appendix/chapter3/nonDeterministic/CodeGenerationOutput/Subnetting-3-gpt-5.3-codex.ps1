function Get-IPv4SubnetHostAddress {
<#!
.SYNOPSIS
Returns IPv4 host addresses for a subnet defined by network address and CIDR prefix length.

.DESCRIPTION
Get-IPv4SubnetHostAddress validates an IPv4 subnet address and CIDR prefix length, ensures the
address is on the subnet boundary, and returns host addresses as a [string[]]. By default, only
usable host addresses are returned (network and broadcast are excluded). Use -IncludeNetwork
(or alias -IncludeBoundaries) to prepend the network address and append the broadcast address.

.EXAMPLE
Get-IPv4SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24
Returns host addresses from 192.168.10.1 through 192.168.10.254.

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHostAddress
Demonstrates pipeline input by property name.

.EXAMPLE
Get-IPv4SubnetHostAddress -SubnetAddress '172.16.1.0' -PrefixLength 29 -IncludeBoundaries
Returns network, hosts, and broadcast in one [string[]] output.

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
        [ValidateNotNullOrEmpty()]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    begin {
        function Convert-IPv4ToUInt32 {
            param (
                [Parameter(Mandatory = $true)]
                [System.Net.IPAddress]$IPAddress
            )

            $bytes = $IPAddress.GetAddressBytes()
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bytes)
            }

            return [BitConverter]::ToUInt32($bytes, 0)
        }

        function Convert-UInt32ToIPv4String {
            param (
                [Parameter(Mandatory = $true)]
                [uint32]$Value
            )

            $bytes = [BitConverter]::GetBytes($Value)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bytes)
            }

            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }
    }

    process {
        $parsedAddress = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress) -or
            $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is outside the valid CIDR range 0-32."
        }

        $ipUInt32 = [uint32](Convert-IPv4ToUInt32 -IPAddress $parsedAddress)

        # Build the CIDR mask using a left shift of a full 32-bit unsigned mask.
        $maskUInt32 = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            [uint32]([uint32]::MaxValue -shl (32 - $PrefixLength))
        }

        # Compute subnet network address: IP AND mask.
        $networkUInt32 = [uint32]($ipUInt32 -band $maskUInt32)

        if ($ipUInt32 -ne $networkUInt32) {
            $expectedBoundary = Convert-UInt32ToIPv4String -Value $networkUInt32
            throw "SubnetAddress '$SubnetAddress' is not on the /$PrefixLength subnet boundary. Expected '$expectedBoundary'."
        }

        # Build wildcard mask as inverse of mask via XOR with all 1s.
        $wildcardUInt32 = [uint32]([uint32]::MaxValue -bxor $maskUInt32)

        # Compute broadcast address: network OR wildcard.
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $wildcardUInt32)

        $output = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            [void]$output.Add((Convert-UInt32ToIPv4String -Value $networkUInt32))
        }

        if ($PrefixLength -le 30) {
            # First usable host is network + 1.
            $firstHostUInt32 = [uint32]($networkUInt32 + [uint32]1)
            # Last usable host is broadcast - 1.
            $lastHostUInt32 = [uint32]($broadcastUInt32 - [uint32]1)

            for ($current = $firstHostUInt32; $current -le $lastHostUInt32; $current = [uint32]($current + [uint32]1)) {
                [void]$output.Add((Convert-UInt32ToIPv4String -Value $current))
            }
        }

        if ($IncludeNetwork) {
            [void]$output.Add((Convert-UInt32ToIPv4String -Value $broadcastUInt32))
        }

        return [string[]]$output
    }
}
