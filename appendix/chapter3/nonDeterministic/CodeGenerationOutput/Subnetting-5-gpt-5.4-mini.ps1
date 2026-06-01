function Get-SubnetHostAddress {
    <#
    .SYNOPSIS
    Returns the host addresses for an IPv4 subnet.

    .DESCRIPTION
    Get-SubnetHostAddress validates an IPv4 subnet address and CIDR prefix length, verifies that the supplied address is the subnet boundary, and returns the host addresses as strings. By default, the network and broadcast addresses are excluded. Use -IncludeNetwork to include both boundary addresses in the returned string array.

    .EXAMPLE
    Get-SubnetHostAddress -SubnetAddress 192.168.1.0 -PrefixLength 24

    Returns the usable host addresses for 192.168.1.0/24.

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress

    Demonstrates pipeline input by property name.

    .EXAMPLE
    Get-SubnetHostAddress -SubnetAddress 192.168.1.0 -PrefixLength 24 -IncludeNetwork

    Returns the subnet network address, usable hosts, and broadcast address.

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
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Subnet')]
        [string]$SubnetAddress,

        [Parameter(Mandatory, Position = 1, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    begin {
        $results = [System.Collections.Generic.List[string]]::new()
    }

    process {
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "The value '$SubnetAddress' is not a valid IPv4 address."
        }

        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "The value '$SubnetAddress' must be an IPv4 address."
        }

        $addressBytes = $ipAddress.GetAddressBytes()
        if ([BitConverter]::IsLittleEndian) {
            [Array]::Reverse($addressBytes)
        }

        [uint32]$addressValue = [BitConverter]::ToUInt32($addressBytes, 0)

        [uint32]$subnetMask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            # Build the subnet mask in uint32 space from the prefix length.
            [uint32]([uint32]::MaxValue -shl [uint32](32 - $PrefixLength))
        }

        # Apply the subnet mask to derive the network address.
        [uint32]$networkValue = ($addressValue -band $subnetMask)

        if ($networkValue -ne $addressValue) {
            throw "The value '$SubnetAddress' is not a subnet boundary for /$PrefixLength."
        }

        # Invert the subnet mask to derive the broadcast offset.
        [uint32]$hostMask = [uint32]([uint32]::MaxValue -bxor $subnetMask)
        # Combine network and host bits to derive the broadcast address.
        [uint32]$broadcastValue = ($networkValue -bor $hostMask)

        if ($IncludeNetwork) {
            [uint64]$currentValue = [uint64]$networkValue
            [uint64]$endValue = [uint64]$broadcastValue
        }
        else {
            [uint64]$currentValue = [uint64]($networkValue + [uint32]1)
            [uint64]$endValue = [uint64]($broadcastValue - [uint32]1)
        }

        if (-not $IncludeNetwork -and $PrefixLength -ge 31) {
            $currentValue = [uint64]1
            $endValue = [uint64]0
        }

        while ($currentValue -le $endValue) {
            [uint32]$currentUint32 = [uint32]$currentValue

            # Split the uint32 address into network-order octets.
            [byte[]]$octets = @(
                [byte]((($currentUint32 -shr [uint32]24) -band [uint32]255)),
                [byte]((($currentUint32 -shr [uint32]16) -band [uint32]255)),
                [byte]((($currentUint32 -shr [uint32]8) -band [uint32]255)),
                [byte](($currentUint32 -band [uint32]255))
            )

            $results.Add([System.Net.IPAddress]::new($octets).ToString())
            $currentValue++
        }
    }

    end {
        return [string[]]$results.ToArray()
    }
}
