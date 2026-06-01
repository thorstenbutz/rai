function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
    Returns IPv4 host addresses for a subnet.

    .DESCRIPTION
    Calculates the usable host addresses for a provided IPv4 subnet address and CIDR prefix length.
    The function validates that the IPv4 address is well-formed, that the prefix length is within
    the supported CIDR range, and that the supplied address matches the subnet boundary for the
    specified prefix. By default, only usable host addresses are returned. When IncludeNetwork is
    specified, the network address is prepended and the broadcast address is appended to the same
    string array output.

    .EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns all usable host addresses from 192.168.1.1 through 192.168.1.254.

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHost

    Demonstrates pipeline binding by property name.

    .EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress '172.16.1.0' -PrefixLength 30 -IncludeNetwork

    Returns 172.16.1.0, 172.16.1.1, 172.16.1.2, and 172.16.1.3.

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

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        $results = New-Object System.Collections.Generic.List[string]
    }

    process {
        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not an IPv4 address."
        }

        if (($PrefixLength -lt 0) -or ($PrefixLength -gt 32)) {
            throw "PrefixLength '$PrefixLength' is outside the valid CIDR range of 0 through 32."
        }

        $addressBytes = $parsedAddress.GetAddressBytes()
        [array]::Reverse($addressBytes)
        $addressValue = [System.BitConverter]::ToUInt32($addressBytes, 0)

        if ($PrefixLength -eq 0) {
            $maskValue = [uint32]0
        }
        else {
            # Build the subnet mask by left-shifting a 32-bit all-ones value and constraining to [uint32].
            $maskValue = [uint32](([uint32]4294967295) -shl (32 - $PrefixLength))
        }

        # Derive the network address by applying the subnet mask with a bitwise AND.
        $networkValue = [uint32]($addressValue -band $maskValue)

        if ($addressValue -ne $networkValue) {
            throw "SubnetAddress '$SubnetAddress' is not aligned to the subnet boundary for /$PrefixLength."
        }

        # Derive wildcard bits by XOR'ing the mask with a 32-bit all-ones value.
        $wildcardValue = [uint32]($maskValue -bxor [uint32]4294967295)
        # Derive the broadcast address by setting all host bits to 1.
        $broadcastValue = [uint32]($networkValue -bor $wildcardValue)

        $currentOutput = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $networkBytes = [System.BitConverter]::GetBytes($networkValue)
            [array]::Reverse($networkBytes)
            $networkAddress = [System.Net.IPAddress]::new($networkBytes)
            [void]$currentOutput.Add($networkAddress.ToString())
        }

        if ($PrefixLength -le 30) {
            # First usable host is one greater than the network address.
            $firstHostValue = [uint32]($networkValue + [uint32]1)
            # Last usable host is one less than the broadcast address.
            $lastHostValue = [uint32]($broadcastValue - [uint32]1)

            for ($hostValue = $firstHostValue; $hostValue -le $lastHostValue; $hostValue = [uint32]($hostValue + [uint32]1)) {
                $hostBytes = [System.BitConverter]::GetBytes([uint32]$hostValue)
                [array]::Reverse($hostBytes)
                $hostAddress = [System.Net.IPAddress]::new($hostBytes)
                [void]$currentOutput.Add($hostAddress.ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $broadcastBytes = [System.BitConverter]::GetBytes($broadcastValue)
            [array]::Reverse($broadcastBytes)
            $broadcastAddress = [System.Net.IPAddress]::new($broadcastBytes)
            [void]$currentOutput.Add($broadcastAddress.ToString())
        }

        foreach ($item in $currentOutput) {
            [void]$results.Add($item)
        }
    }

    end {
        $results.ToArray()
    }
}
