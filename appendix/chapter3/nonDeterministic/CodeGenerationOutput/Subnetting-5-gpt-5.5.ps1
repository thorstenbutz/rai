function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
        Gets the usable IPv4 host addresses in an IPv4 CIDR subnet.

    .DESCRIPTION
        Get-IPv4SubnetHost validates an IPv4 subnet address and CIDR prefix length,
        confirms that the supplied address is on the subnet boundary, and returns the
        host addresses in that subnet as strings produced by System.Net.IPAddress.ToString().

        By default, the network and broadcast addresses are excluded. Use
        -IncludeNetwork, or its -IncludeBoundaries alias, to prepend the network address
        and append the broadcast address to the returned string array.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '192.0.2.0' -PrefixLength 30

        Returns the usable hosts in 192.0.2.0/30:
        192.0.2.1
        192.0.2.2

    .EXAMPLE
        [pscustomobject]@{
            SubnetAddress = '198.51.100.0'
            PrefixLength  = 30
        } | Get-IPv4SubnetHost

        Uses ValueFromPipelineByPropertyName to bind SubnetAddress and PrefixLength.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '203.0.113.0' -PrefixLength 30 -IncludeBoundaries

        Uses the -IncludeBoundaries alias for -IncludeNetwork to return the network
        address, usable hosts, and broadcast address.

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
        [Alias('IncludeBoundaries')]
        [switch]
        $IncludeNetwork
    )

    process {
        $convertToIPv4String = {
            param (
                [Parameter(Mandatory = $true)]
                [uint32]
                $Value
            )

            $firstOctet = [byte][Math]::Floor([double]$Value / 16777216)
            $secondOctet = [byte][Math]::Floor(([double]$Value % 16777216) / 65536)
            $thirdOctet = [byte][Math]::Floor(([double]$Value % 65536) / 256)
            $fourthOctet = [byte]([double]$Value % 256)
            $ipAddress = [System.Net.IPAddress]::Parse(('{0}.{1}.{2}.{3}' -f $firstOctet, $secondOctet, $thirdOctet, $fourthOctet))

            $ipAddress.ToString()
        }

        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "CIDR prefix length '$PrefixLength' is invalid. Specify a value from 0 through 32."
        }

        if ([string]::IsNullOrWhiteSpace($SubnetAddress)) {
            throw 'IPv4 subnet address is required.'
        }

        $addressText = $SubnetAddress.Trim()
        if ($addressText -notmatch '^(?:\d{1,3}\.){3}\d{1,3}$') {
            throw "IPv4 subnet address '$SubnetAddress' is invalid. Specify a dotted-decimal IPv4 address."
        }

        $octetStrings = $addressText.Split('.')
        $octets = New-Object 'System.Int32[]' 4

        for ($index = 0; $index -lt $octetStrings.Count; $index++) {
            $parsedOctet = 0
            if (-not [int]::TryParse($octetStrings[$index], [ref]$parsedOctet)) {
                throw "IPv4 subnet address '$SubnetAddress' contains an invalid octet."
            }

            if ($parsedOctet -lt 0 -or $parsedOctet -gt 255) {
                throw "IPv4 subnet address '$SubnetAddress' contains octet '$parsedOctet', which is outside 0 through 255."
            }

            $octets[$index] = $parsedOctet
        }

        $octet0Value = [uint32]([uint32]$octets[0] -shl [uint32]24) # Move the first IPv4 octet into the high-order 8 bits of the UInt32 address.
        $octet1Value = [uint32]([uint32]$octets[1] -shl [uint32]16) # Move the second IPv4 octet into bits 16 through 23 of the UInt32 address.
        $octet2Value = [uint32]([uint32]$octets[2] -shl [uint32]8) # Move the third IPv4 octet into bits 8 through 15 of the UInt32 address.
        $octet3Value = [uint32]$octets[3] # Keep the fourth IPv4 octet in the low-order 8 bits of the UInt32 address.
        $addressValue = [uint32]([uint32]$octet0Value -bor [uint32]$octet1Value) # Combine the first two shifted octets into the UInt32 IPv4 address.
        $addressValue = [uint32]([uint32]$addressValue -bor [uint32]$octet2Value) # Add the third shifted octet to the UInt32 IPv4 address.
        $addressValue = [uint32]([uint32]$addressValue -bor [uint32]$octet3Value) # Add the fourth octet to complete the UInt32 IPv4 address.

        if ($PrefixLength -eq 0) {
            $maskValue = [uint32]0 # A /0 subnet mask has zero network bits set.
        }
        else {
            $prefixShift = [uint32](32 - $PrefixLength) # Calculate how far to shift the all-ones value to form the CIDR mask.
            $maskValue = [uint32]([uint32]::MaxValue -shl [uint32]$prefixShift) # Build the subnet mask by shifting UInt32 all-ones left by the host-bit count.
        }

        $wildcardValue = [uint32]([uint32]::MaxValue -bxor [uint32]$maskValue) # Invert the mask within 32 bits to get the subnet wildcard value.
        $networkValue = [uint32]([uint32]$addressValue -band [uint32]$maskValue) # Apply the subnet mask to obtain the network boundary address.
        $broadcastValue = [uint32]([uint32]$networkValue -bor [uint32]$wildcardValue) # Combine network bits with wildcard host bits to obtain the broadcast address.

        if ($addressValue -ne $networkValue) {
            $expectedSubnetAddress = & $convertToIPv4String -Value $networkValue
            throw "IPv4 subnet address '$SubnetAddress' is not on the /$PrefixLength subnet boundary. Expected '$expectedSubnetAddress'."
        }

        $addresses = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork.IsPresent) {
            [void]$addresses.Add((& $convertToIPv4String -Value $networkValue))
        }

        if (([uint64]$broadcastValue - [uint64]$networkValue) -gt [uint64]1) {
            $firstHostValue = [uint64]$networkValue + [uint64]1 # The first usable host is one address after the network boundary.
            $lastHostValue = [uint64]$broadcastValue - [uint64]1 # The last usable host is one address before the broadcast boundary.

            for ($hostValue = $firstHostValue; $hostValue -le $lastHostValue; $hostValue++) {
                [void]$addresses.Add((& $convertToIPv4String -Value ([uint32]$hostValue)))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            [void]$addresses.Add((& $convertToIPv4String -Value $broadcastValue))
        }

        Write-Output -NoEnumerate ([string[]]$addresses.ToArray())
    }
}
