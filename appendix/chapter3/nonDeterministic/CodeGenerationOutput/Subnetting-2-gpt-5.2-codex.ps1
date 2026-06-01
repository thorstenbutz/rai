function Get-SubnetHostAddress {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter()]
        [switch]$IncludeNetwork
    )

    <#
    .SYNOPSIS
    Returns host IP addresses for a given IPv4 subnet.

    .DESCRIPTION
    Calculates the host addresses for a provided IPv4 subnet address and CIDR prefix length.
    The function validates the subnet boundary and returns host addresses only, excluding
    network and broadcast addresses unless -IncludeNetwork is specified.

    .EXAMPLE
    Get-SubnetHostAddress -SubnetAddress 192.168.10.0 -PrefixLength 24

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress

    .EXAMPLE
    Get-SubnetHostAddress -SubnetAddress 172.16.5.0 -PrefixLength 29 -IncludeNetwork

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>

    begin {
        # no-op
    }

    process {
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address is not IPv4: $SubnetAddress"
        }

        $addressBytes = $ipAddress.GetAddressBytes()
        [uint32]$addressInt = ([uint32]$addressBytes[0] -shl 24) -bor
                              ([uint32]$addressBytes[1] -shl 16) -bor
                              ([uint32]$addressBytes[2] -shl 8) -bor
                              ([uint32]$addressBytes[3])

        [uint32]$allOnes = [uint32]([Math]::Pow(2, 32) - 1)
        [uint32]$hostMask = if ($PrefixLength -eq 32) {
            [uint32]0
        } else {
            # Create host mask with lower (32 - prefix) bits set
            ([uint32]1 -shl (32 - $PrefixLength)) - [uint32]1
        }
        # Create network mask by inverting host mask
        [uint32]$networkMask = $allOnes -bxor $hostMask

        # Calculate network address by masking host bits
        [uint32]$networkInt = $addressInt -band $networkMask

        if ($networkInt -ne $addressInt) {
            throw "Address does not align with subnet boundary: $SubnetAddress/$PrefixLength"
        }

        # Calculate broadcast address by setting host bits
        [uint32]$broadcastInt = $networkInt -bor $hostMask

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]$networkInt).ToString())
        }

        if ($PrefixLength -le 30) {
            # Start at first host address (network + 1)
            [uint32]$current = $networkInt + [uint32]1
            # End at last host address (broadcast - 1)
            [uint32]$last = $broadcastInt - [uint32]1

            while ($current -le $last) {
                $results.Add(([System.Net.IPAddress]$current).ToString())
                $current = $current + [uint32]1
            }
        }

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]$broadcastInt).ToString())
        }

        return $results.ToArray()
    }
}
