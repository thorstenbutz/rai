function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
    Returns the usable host IPv4 addresses for a subnet.

    .DESCRIPTION
    Validates an IPv4 subnet address and CIDR prefix length, ensures the supplied
    address is aligned to the subnet boundary, and returns the usable host
    addresses as strings. By default, the network and broadcast addresses are
    excluded. When -IncludeNetwork is specified, the network address is prepended
    and the broadcast address is appended to the returned string array.

    .EXAMPLE
    PS C:\> Get-IPv4SubnetHost -SubnetAddress '192.168.10.0' -PrefixLength 24

    Returns the usable host addresses from 192.168.10.1 through 192.168.10.254.

    .EXAMPLE
    PS C:\> [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHost

    Demonstrates pipeline input by property name.

    .EXAMPLE
    PS C:\> Get-IPv4SubnetHost -SubnetAddress '172.16.1.0' -PrefixLength 30 -IncludeNetwork

    Returns 172.16.1.0, 172.16.1.1, 172.16.1.2, and 172.16.1.3 in a single string array.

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
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        $addressFamilyInterNetwork = [System.Net.Sockets.AddressFamily]::InterNetwork
        $maxIPv4Value = [uint32]4294967295
        $octetShift24 = 24
        $octetShift16 = 16
        $octetShift8 = 8
    }

    process {
        if (($PrefixLength -lt 0) -or ($PrefixLength -gt 32)) {
            throw "PrefixLength must be between 0 and 32. Received: $PrefixLength"
        }

        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        if ($parsedAddress.AddressFamily -ne $addressFamilyInterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        $addressBytes = $parsedAddress.GetAddressBytes()
        if ($addressBytes.Length -ne 4) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        # Convert the IPv4 octets into a single 32-bit unsigned integer for subnet math.
        $addressUInt32 =
            ([uint32]$addressBytes[0] -shl $octetShift24) -bor
            ([uint32]$addressBytes[1] -shl $octetShift16) -bor
            ([uint32]$addressBytes[2] -shl $octetShift8) -bor
            ([uint32]$addressBytes[3])

        # Build the CIDR mask as a 32-bit unsigned integer with leading 1 bits for the prefix.
        $subnetMaskUInt32 = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            $leftShift = 32 - $PrefixLength
            [uint32]($maxIPv4Value -shl $leftShift)
        }

        # Derive the wildcard mask by XOR'ing the subnet mask with all 1 bits.
        $wildcardMaskUInt32 = [uint32]($subnetMaskUInt32 -bxor $maxIPv4Value)

        # Calculate the network address by masking off host bits from the supplied address.
        $networkUInt32 = [uint32]($addressUInt32 -band $subnetMaskUInt32)

        if ($addressUInt32 -ne $networkUInt32) {
            throw "SubnetAddress '$SubnetAddress' is not aligned to the subnet boundary for /$PrefixLength. Expected network address: $(
                [System.Net.IPAddress]::new(@(
                    [byte](($networkUInt32 -shr $octetShift24) -band [uint32]255),
                    [byte](($networkUInt32 -shr $octetShift16) -band [uint32]255),
                    [byte](($networkUInt32 -shr $octetShift8) -band [uint32]255),
                    [byte]($networkUInt32 -band [uint32]255)
                )).ToString()
            )"
        }

        # Calculate the broadcast address by setting all host bits to 1.
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $wildcardMaskUInt32)

        $result = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $networkAddress = [System.Net.IPAddress]::new(@(
                [byte](($networkUInt32 -shr $octetShift24) -band [uint32]255),
                [byte](($networkUInt32 -shr $octetShift16) -band [uint32]255),
                [byte](($networkUInt32 -shr $octetShift8) -band [uint32]255),
                [byte]($networkUInt32 -band [uint32]255)
            ))
            [void]$result.Add($networkAddress.ToString())
        }

        if ($PrefixLength -le 30) {
            # The first usable host is one greater than the network address.
            $firstHostUInt32 = [uint32]($networkUInt32 + [uint32]1)

            # The last usable host is one less than the broadcast address.
            $lastHostUInt32 = [uint32]($broadcastUInt32 - [uint32]1)

            for ($currentUInt32 = $firstHostUInt32; $currentUInt32 -le $lastHostUInt32; $currentUInt32 = [uint32]($currentUInt32 + [uint32]1)) {
                # Convert each 32-bit unsigned integer host value back into IPv4 octets.
                $currentAddress = [System.Net.IPAddress]::new(@(
                    [byte](($currentUInt32 -shr $octetShift24) -band [uint32]255),
                    [byte](($currentUInt32 -shr $octetShift16) -band [uint32]255),
                    [byte](($currentUInt32 -shr $octetShift8) -band [uint32]255),
                    [byte]($currentUInt32 -band [uint32]255)
                ))
                [void]$result.Add($currentAddress.ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $broadcastAddress = [System.Net.IPAddress]::new(@(
                [byte](($broadcastUInt32 -shr $octetShift24) -band [uint32]255),
                [byte](($broadcastUInt32 -shr $octetShift16) -band [uint32]255),
                [byte](($broadcastUInt32 -shr $octetShift8) -band [uint32]255),
                [byte]($broadcastUInt32 -band [uint32]255)
            ))
            [void]$result.Add($broadcastAddress.ToString())
        }

        ,$result.ToArray()
    }
}
