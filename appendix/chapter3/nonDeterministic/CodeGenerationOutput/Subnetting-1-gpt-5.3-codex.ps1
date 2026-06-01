function Get-IPv4SubnetHostAddress {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a subnet in CIDR notation.

    .DESCRIPTION
    Validates an IPv4 subnet address and CIDR prefix length, then returns host addresses
    as a [string[]]. By default, network and broadcast addresses are excluded.

    Use -IncludeNetwork to include subnet boundaries in the returned array, with the
    network address prepended and the broadcast address appended.

    .EXAMPLE
    PS> Get-IPv4SubnetHostAddress -IPv4SubnetAddress '192.168.10.0' -CidrPrefixLength 24

    Returns all usable host addresses in 192.168.10.0/24.

    .EXAMPLE
    PS> [pscustomobject]@{ IPv4SubnetAddress = '10.1.2.0'; CidrPrefixLength = 30 } | Get-IPv4SubnetHostAddress

    Demonstrates pipeline input by property name.

    .EXAMPLE
    PS> Get-IPv4SubnetHostAddress -IPv4SubnetAddress '172.16.0.0' -CidrPrefixLength 29 -IncludeNetwork

    Returns usable hosts and includes subnet boundaries (network first, broadcast last).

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
        [string]$IPv4SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$CidrPrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    begin {
        function Convert-IPv4ToUInt32 {
            param (
                [Parameter(Mandatory = $true)]
                [System.Net.IPAddress]$IpAddress
            )

            $bytes = [byte[]]$IpAddress.GetAddressBytes()
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bytes) # Convert network-order bytes to little-endian bytes for ToUInt32().
            }

            return [uint32][BitConverter]::ToUInt32($bytes, 0)
        }

        function Convert-UInt32ToIPv4String {
            param (
                [Parameter(Mandatory = $true)]
                [uint32]$Value
            )

            $bytes = [BitConverter]::GetBytes([uint32]$Value)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bytes) # Convert little-endian integer bytes to network-order IPv4 bytes.
            }

            $ipAddress = New-Object System.Net.IPAddress -ArgumentList (, $bytes)
            return $ipAddress.ToString()
        }
    }

    process {
        if ($CidrPrefixLength -lt 0 -or $CidrPrefixLength -gt 32) {
            throw "CIDR prefix length '$CidrPrefixLength' is invalid. Valid range is 0..32."
        }

        $parsedIp = $null
        if (-not [System.Net.IPAddress]::TryParse($IPv4SubnetAddress, [ref]$parsedIp)) {
            throw "IPv4 subnet address '$IPv4SubnetAddress' is not a valid IP address."
        }

        if ($parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$IPv4SubnetAddress' is not a valid IPv4 address."
        }

        $subnetAddressUInt32 = Convert-IPv4ToUInt32 -IpAddress $parsedIp

        $subnetMaskUInt32 = if ($CidrPrefixLength -eq 0) {
            [uint32]0
        }
        else {
            [uint32]([uint32]::MaxValue -shl ([uint32](32 - $CidrPrefixLength))) # Build mask by left-shifting all 1 bits.
        }

        $networkUInt32 = [uint32]($subnetAddressUInt32 -band $subnetMaskUInt32) # Keep only network bits via mask.
        if ($networkUInt32 -ne $subnetAddressUInt32) {
            throw "Address '$IPv4SubnetAddress/$CidrPrefixLength' is not on a subnet boundary. Expected network address: '$(Convert-UInt32ToIPv4String -Value $networkUInt32)'."
        }

        $hostMaskUInt32 = [uint32]([uint32]::MaxValue -bxor $subnetMaskUInt32) # Invert mask to obtain host-bit mask.
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $hostMaskUInt32) # Set all host bits to 1 for broadcast address.

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            $results.Add((Convert-UInt32ToIPv4String -Value $networkUInt32))
        }

        if ($CidrPrefixLength -le 30) {
            $firstHostUInt32 = [uint32]($networkUInt32 + [uint32]1)
            $lastHostUInt32 = [uint32]($broadcastUInt32 - [uint32]1)

            for ($current = [uint64]$firstHostUInt32; $current -le [uint64]$lastHostUInt32; $current++) {
                $results.Add((Convert-UInt32ToIPv4String -Value ([uint32]$current)))
            }
        }

        if ($IncludeNetwork) {
            $results.Add((Convert-UInt32ToIPv4String -Value $broadcastUInt32))
        }

        return $results.ToArray()
    }
}
