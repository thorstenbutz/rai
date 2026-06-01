function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a subnet.

    .DESCRIPTION
    Calculates the usable host addresses for a specified IPv4 subnet by using
    bitwise subnet math. The function validates the IPv4 subnet address, CIDR
    prefix length, and ensures that the supplied address matches the subnet
    boundary for the specified prefix. By default, only usable host addresses
    are returned. If IncludeNetwork is specified, the network address is
    prepended and the broadcast address is appended to the same string array
    output.

    .EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns the usable host addresses from 192.168.1.1 through 192.168.1.254.

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHost

    Demonstrates pipeline by property name input and returns the usable host
    addresses for the /30 subnet.

    .EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.1.0' -PrefixLength 30 -IncludeNetwork

    Returns the network address first, then usable host addresses, and the
    broadcast address last.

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
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    begin {
        function ConvertTo-IPv4UInt32 {
            param(
                [Parameter(Mandatory = $true)]
                [System.Net.IPAddress]
                $IPAddress
            )

            $bytes = $IPAddress.GetAddressBytes()
            if ($bytes.Length -ne 4) {
                throw 'Only IPv4 addresses are supported.'
            }

            # Combine four IPv4 octets into a single unsigned 32-bit integer.
            return ([uint32]$bytes[0] -shl 24) -bor
                   ([uint32]$bytes[1] -shl 16) -bor
                   ([uint32]$bytes[2] -shl 8) -bor
                   ([uint32]$bytes[3])
        }

        function ConvertFrom-UInt32ToIPv4 {
            param(
                [Parameter(Mandatory = $true)]
                [uint32]
                $Value
            )

            # Extract each octet from the unsigned 32-bit IPv4 value.
            $bytes = [byte[]] @(
                (($Value -shr 24) -band [uint32]255),
                (($Value -shr 16) -band [uint32]255),
                (($Value -shr 8) -band [uint32]255),
                ($Value -band [uint32]255)
            )

            return [System.Net.IPAddress]::new($bytes)
        }
    }

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw 'PrefixLength must be in the range 0 through 32.'
        }

        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        $addressValue = ConvertTo-IPv4UInt32 -IPAddress $parsedAddress

        # Build the subnet mask from the CIDR prefix using unsigned 32-bit math.
        if ($PrefixLength -eq 0) {
            $mask = [uint32]0
        }
        else {
            $allOnes = [uint32]::MaxValue
            $hostBitCount = 32 - $PrefixLength
            $mask = ($allOnes -shl $hostBitCount) -band [uint32]::MaxValue
        }

        # Derive the network address by masking off host bits.
        $networkValue = $addressValue -band $mask

        if ($addressValue -ne $networkValue) {
            throw "SubnetAddress '$SubnetAddress' does not match the subnet boundary for prefix /$PrefixLength."
        }

        # Invert the mask by XOR with all ones to obtain the host mask.
        $hostMask = $mask -bxor [uint32]::MaxValue

        # Derive the broadcast address by setting all host bits.
        $broadcastValue = $networkValue -bor $hostMask

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $results.Add((ConvertFrom-UInt32ToIPv4 -Value $networkValue).ToString())
        }

        if ($PrefixLength -le 30) {
            # Skip network and broadcast by starting at network + 1 and ending at broadcast - 1.
            for ($current = [uint32]($networkValue + [uint32]1); $current -lt $broadcastValue; $current++) {
                $results.Add((ConvertFrom-UInt32ToIPv4 -Value $current).ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add((ConvertFrom-UInt32ToIPv4 -Value $broadcastValue).ToString())
        }

        return $results.ToArray()
    }
}
