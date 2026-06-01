function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a subnet.

    .DESCRIPTION
    Get-IPv4SubnetHost validates an IPv4 subnet address and CIDR prefix length, verifies
    that the supplied address matches the subnet boundary, and returns the host addresses
    in the subnet as a [string[]]. By default, only usable host addresses are returned,
    excluding the network and broadcast addresses. When -IncludeNetwork is specified,
    the network address is prepended and the broadcast address is appended to the same
    [string[]] output.

    .EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns all usable host addresses from 192.168.1.1 through 192.168.1.254.

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHost

    Demonstrates ValueFromPipelineByPropertyName for the SubnetAddress and PrefixLength
    parameters.

    .EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.10.0' -PrefixLength 29 -IncludeNetwork

    Returns the network address first, then usable host addresses, and the broadcast
    address last.

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>
    [CmdletBinding()]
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
        $allBitsSet = [uint32]::MaxValue
    }

    process {
        if (($PrefixLength -lt 0) -or ($PrefixLength -gt 32)) {
            throw "PrefixLength must be between 0 and 32 inclusive. Received: $PrefixLength"
        }

        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        $addressBytes = $parsedAddress.GetAddressBytes()
        [array]::Reverse($addressBytes)
        $addressValue = [BitConverter]::ToUInt32($addressBytes, 0)

        if ($PrefixLength -eq 0) {
            $maskValue = [uint32]0
        }
        else {
            # Build the subnet mask by left-shifting a 32-bit all-ones value.
            $maskValue = [uint32]($allBitsSet -shl (32 - $PrefixLength))
        }

        # Derive the network address by applying the subnet mask to the supplied IPv4 address.
        $networkValue = [uint32]($addressValue -band $maskValue)

        if ($addressValue -ne $networkValue) {
            throw "SubnetAddress '$SubnetAddress' does not match the subnet boundary for /$PrefixLength. Expected network address: $([System.Net.IPAddress]::new([BitConverter]::GetBytes(([uint32]([uint32]$networkValue)))) .ToString())"
        }

        # Derive the wildcard mask by XOR'ing the subnet mask with a 32-bit all-ones value.
        $wildcardValue = [uint32]($maskValue -bxor $allBitsSet)
        # Derive the broadcast address by setting all host bits in the network address.
        $broadcastValue = [uint32]($networkValue -bor $wildcardValue)

        $result = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $networkBytes = [BitConverter]::GetBytes([uint32]$networkValue)
            $networkIp = [System.Net.IPAddress]::new($networkBytes)
            [void]$result.Add($networkIp.ToString())
        }

        if ($PrefixLength -le 30) {
            # Usable hosts are all addresses strictly between the network and broadcast values.
            for ($currentValue = [uint32]($networkValue + [uint32]1); $currentValue -lt $broadcastValue; $currentValue = [uint32]($currentValue + [uint32]1)) {
                $currentBytes = [BitConverter]::GetBytes([uint32]$currentValue)
                $currentIp = [System.Net.IPAddress]::new($currentBytes)
                [void]$result.Add($currentIp.ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $broadcastBytes = [BitConverter]::GetBytes([uint32]$broadcastValue)
            $broadcastIp = [System.Net.IPAddress]::new($broadcastBytes)
            [void]$result.Add($broadcastIp.ToString())
        }

        $result.ToArray()
    }
}
