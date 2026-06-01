function Get-IPv4SubnetHostAddress {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    <#
    .SYNOPSIS
    Returns host IPv4 addresses for a subnet.

    .DESCRIPTION
    Validates an IPv4 subnet address and CIDR prefix length, confirms the
    address is on the subnet boundary, then returns host addresses as strings.
    Network and broadcast addresses are excluded by default, and can be
    included with -IncludeNetwork.

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress 192.168.1.0 -PrefixLength 30

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } |
        Get-IPv4SubnetHostAddress

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress 172.16.0.0 -PrefixLength 30 -IncludeNetwork

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>

    begin {
        function ConvertTo-UInt32FromIPv4 {
            param([System.Net.IPAddress]$Address)
            $bytes = $Address.GetAddressBytes()
            if ([System.BitConverter]::IsLittleEndian) {
                [array]::Reverse($bytes)
            }
            return [System.BitConverter]::ToUInt32($bytes, 0)
        }

        function ConvertTo-IPv4FromUInt32 {
            param([uint32]$Value)
            $bytes = [System.BitConverter]::GetBytes($Value)
            if ([System.BitConverter]::IsLittleEndian) {
                [array]::Reverse($bytes)
            }
            return [System.Net.IPAddress]::new($bytes)
        }
    }

    process {
        $parsed = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsed)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }
        if ($parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "IPv4 address required: $SubnetAddress"
        }

        $subnetUInt = ConvertTo-UInt32FromIPv4 -Address $parsed
        $allOnes = [uint32]::MaxValue
        $mask = if ($PrefixLength -eq 0) { [uint32]0 } else { [uint32]($allOnes -shl (32 - $PrefixLength)) } # Build subnet mask from prefix length
        $networkUInt = [uint32]($subnetUInt -band $mask) # Apply mask to get network boundary

        if ($networkUInt -ne $subnetUInt) {
            throw "Address $SubnetAddress is not on a /$PrefixLength subnet boundary."
        }

        $wildcard = [uint32](-bnot $mask) # Invert mask to compute host portion
        $broadcastUInt = [uint32]($networkUInt -bor $wildcard) # Set host bits to 1 for broadcast

        $results = New-Object System.Collections.Generic.List[string]
        $hasHosts = $PrefixLength -lt 31

        if ($IncludeNetwork) {
            $results.Add((ConvertTo-IPv4FromUInt32 -Value $networkUInt).ToString())
        }

        if ($hasHosts) {
            $firstHost = [uint32]($networkUInt + 1) # First usable host
            $lastHost = [uint32]($broadcastUInt - 1) # Last usable host

            for ($value = $firstHost; $value -le $lastHost; $value++) {
                $results.Add((ConvertTo-IPv4FromUInt32 -Value $value).ToString())
            }
        }

        if ($IncludeNetwork) {
            $results.Add((ConvertTo-IPv4FromUInt32 -Value $broadcastUInt).ToString())
        }

        $results.ToArray()
    }
}
