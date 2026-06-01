function Get-SubnetHostAddress {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a subnet.

    .DESCRIPTION
    Get-SubnetHostAddress validates an IPv4 subnet address and CIDR prefix length,
    verifies that the supplied address is aligned to the subnet boundary, and returns
    the host IP addresses in the subnet as a string array. By default, the network and
    broadcast addresses are excluded. When -IncludeNetwork is specified, the network
    address is prepended and the broadcast address is appended to the same string array.

    .EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns all usable host addresses from 192.168.1.1 through 192.168.1.254.

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress

    Demonstrates ValueFromPipelineByPropertyName for the mandatory parameters.

    .EXAMPLE
    Get-SubnetHostAddress -SubnetAddress '172.16.10.0' -PrefixLength 29 -IncludeNetwork

    Returns the network address first, then usable host addresses, then the broadcast
    address last.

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
        [ValidateNotNullOrEmpty()]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter()]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-IPv4UInt32 {
            [CmdletBinding()]
            [OutputType([uint32])]
            param(
                [Parameter(Mandatory = $true)]
                [System.Net.IPAddress]$IPAddress
            )

            if ($IPAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
                throw 'Only IPv4 addresses are supported.'
            }

            $bytes = $IPAddress.GetAddressBytes()

            # Reorder network-order bytes into little-endian order for BitConverter.
            [byte[]]$littleEndianBytes = @($bytes[3], $bytes[2], $bytes[1], $bytes[0])
            return [uint32][System.BitConverter]::ToUInt32($littleEndianBytes, 0)
        }

        function ConvertFrom-UInt32ToIPv4String {
            [CmdletBinding()]
            [OutputType([string])]
            param(
                [Parameter(Mandatory = $true)]
                [uint32]$Value
            )

            # Split the 32-bit integer into four IPv4 octets using unsigned bit shifts and masks.
            [byte[]]$bytes = @(
                [byte](($Value -shr 24) -band [uint32]255),
                [byte](($Value -shr 16) -band [uint32]255),
                [byte](($Value -shr 8) -band [uint32]255),
                [byte]($Value -band [uint32]255)
            )

            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }
    }

    process {
        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        [uint32]$allOnes = [uint32]([uint64][math]::Pow(2, 32) - 1)

        # Build the subnet mask as an unsigned 32-bit value for the specified prefix length.
        [uint32]$mask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            [uint32]($allOnes -shl (32 - $PrefixLength))
        }

        [uint32]$addressValue = ConvertTo-IPv4UInt32 -IPAddress $parsedAddress

        # Compute the network address by applying the subnet mask with unsigned bitwise AND.
        [uint32]$networkValue = [uint32]($addressValue -band $mask)

        if ($addressValue -ne $networkValue) {
            throw "SubnetAddress '$SubnetAddress' is not aligned to the /$PrefixLength subnet boundary."
        }

        # Invert the mask within 32 bits to obtain the wildcard mask using unsigned XOR.
        [uint32]$wildcardMask = [uint32]($mask -bxor $allOnes)

        # Compute the broadcast address by setting all host bits with unsigned bitwise OR.
        [uint32]$broadcastValue = [uint32]($networkValue -bor $wildcardMask)

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $results.Add((ConvertFrom-UInt32ToIPv4String -Value $networkValue))
        }

        if ($PrefixLength -le 30) {
            # Start at the first usable host by incrementing the network address by one.
            [uint32]$firstHostValue = [uint32]($networkValue + [uint32]1)

            # End at the last usable host by decrementing the broadcast address by one.
            [uint32]$lastHostValue = [uint32]($broadcastValue - [uint32]1)

            for ([uint32]$current = $firstHostValue; $current -le $lastHostValue; $current = [uint32]($current + [uint32]1)) {
                $results.Add((ConvertFrom-UInt32ToIPv4String -Value $current))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add((ConvertFrom-UInt32ToIPv4String -Value $broadcastValue))
        }

        return [string[]]$results.ToArray()
    }
}
