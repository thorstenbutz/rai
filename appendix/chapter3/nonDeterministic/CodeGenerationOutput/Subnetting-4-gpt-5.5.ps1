function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
        Gets IPv4 host addresses from a CIDR subnet.

    .DESCRIPTION
        Gets the host addresses for an IPv4 subnet address and CIDR prefix length. The function validates
        that the IPv4 address is a dotted-quad address, that the prefix length is in the CIDR range 0
        through 32, and that the address is the network boundary for the supplied prefix length.

        By default, only usable hosts are returned; the network and broadcast addresses are excluded.
        Use IncludeNetwork to include the network address at the beginning and the broadcast address at
        the end of the returned string array. IncludeBoundaries is provided as an alias for IncludeNetwork.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '192.0.2.0' -PrefixLength 30

        Returns the usable host addresses in 192.0.2.0/30.

    .EXAMPLE
        [pscustomobject]@{
            SubnetAddress = '198.51.100.0'
            PrefixLength  = 29
        } | Get-IPv4SubnetHost

        Returns the usable host addresses in 198.51.100.0/29 by binding input object properties from the pipeline.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '203.0.113.0' -PrefixLength 30 -IncludeBoundaries

        Returns the network address, usable host addresses, and broadcast address in 203.0.113.0/30.
        IncludeBoundaries is an alias for the IncludeNetwork switch.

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
        [Alias('IncludeBoundaries')]
        [switch]
        $IncludeNetwork
    )

    begin {
        function ConvertTo-IPv4UInt32 {
            param (
                [Parameter(Mandatory = $true)]
                [string]
                $Address
            )

            if ([string]::IsNullOrWhiteSpace($Address)) {
                throw 'IPv4 subnet address cannot be null, empty, or whitespace.'
            }

            $octets = $Address -split '\.'

            if ($octets.Count -ne 4) {
                throw "IPv4 subnet address '$Address' is not a dotted-quad IPv4 address."
            }

            $bytes = New-Object 'byte[]' 4

            for ($index = 0; $index -lt 4; $index++) {
                if ($octets[$index] -notmatch '^\d{1,3}$') {
                    throw "IPv4 subnet address '$Address' contains an invalid octet '$($octets[$index])'."
                }

                $octetValue = [int]$octets[$index]

                if ($octetValue -lt 0 -or $octetValue -gt 255) {
                    throw "IPv4 subnet address '$Address' contains an out-of-range octet '$($octets[$index])'."
                }

                $bytes[$index] = [byte]$octetValue
            }

            return [uint32]((([uint64]$bytes[0] * [uint64]16777216) + ([uint64]$bytes[1] * [uint64]65536) + ([uint64]$bytes[2] * [uint64]256) + [uint64]$bytes[3]))
        }

        function ConvertTo-IPv4String {
            param (
                [Parameter(Mandatory = $true)]
                [uint32]
                $AddressValue
            )

            $firstOctet = [byte][math]::Floor([double]$AddressValue / 16777216)
            $remainingAfterFirst = [uint32]($AddressValue % 16777216)
            $secondOctet = [byte][math]::Floor([double]$remainingAfterFirst / 65536)
            $remainingAfterSecond = [uint32]($remainingAfterFirst % 65536)
            $thirdOctet = [byte][math]::Floor([double]$remainingAfterSecond / 256)
            $fourthOctet = [byte]($remainingAfterSecond % 256)
            $addressBytes = [byte[]]@($firstOctet, $secondOctet, $thirdOctet, $fourthOctet)

            return ([System.Net.IPAddress]::new($addressBytes)).ToString()
        }
    }

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "CIDR prefix length '$PrefixLength' is invalid. Specify a value from 0 through 32."
        }

        $addressValue = ConvertTo-IPv4UInt32 -Address $SubnetAddress
        $hostAddressCount = [uint64][math]::Pow(2, [int](32 - $PrefixLength)) # Calculate the number of addresses described by the host bits.
        $subnetMask = [uint32]([uint64][uint32]::MaxValue - ($hostAddressCount - [uint64]1)) # Convert the host-bit count into a contiguous IPv4 subnet mask.
        $networkValue = [uint32]([uint32]$addressValue -band [uint32]$subnetMask) # Apply the subnet mask to find the network boundary address.

        if ($addressValue -ne $networkValue) {
            $expectedSubnetAddress = ConvertTo-IPv4String -AddressValue $networkValue
            throw "IPv4 subnet address '$SubnetAddress' is not on the /$PrefixLength subnet boundary. Use '$expectedSubnetAddress' for this subnet."
        }

        $wildcardMask = [uint32]([uint64][uint32]::MaxValue - [uint64]$subnetMask) # Calculate the inverse mask without using a bitwise NOT operation.
        $broadcastValue = [uint32]([uint32]$networkValue -bor [uint32]$wildcardMask) # Combine the network address with the wildcard mask to find the broadcast address.
        $addresses = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork.IsPresent) {
            $addresses.Add((ConvertTo-IPv4String -AddressValue $networkValue))
        }

        if ($PrefixLength -le 30) {
            $firstHostValue = [uint32]($networkValue + [uint32]1) # Exclude the network address from the host range.
            $lastHostValue = [uint32]($broadcastValue - [uint32]1) # Exclude the broadcast address from the host range.

            for ($currentAddressValue = $firstHostValue; $currentAddressValue -le $lastHostValue; $currentAddressValue = [uint32]($currentAddressValue + [uint32]1)) {
                $addresses.Add((ConvertTo-IPv4String -AddressValue $currentAddressValue))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $addresses.Add((ConvertTo-IPv4String -AddressValue $broadcastValue))
        }

        Write-Output -NoEnumerate ([string[]]$addresses.ToArray())
    }
}
