function Get-SubnetHostAddress {
<#!
.SYNOPSIS
Returns IPv4 host addresses for a subnet in CIDR notation.

.DESCRIPTION
Get-SubnetHostAddress validates an IPv4 subnet address and CIDR prefix length, verifies
that the supplied address is aligned to the subnet boundary, and returns host addresses
as [string[]] using [System.Net.IPAddress].ToString().

By default, only usable host addresses are returned (network and broadcast are excluded).
Use -IncludeNetwork to prepend the network address and append the broadcast address to
the same [string[]] output.

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24
Returns host addresses from 192.168.10.1 through 192.168.10.254.

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress
Demonstrates pipeline input by property name.

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress '172.16.1.0' -PrefixLength 30 -IncludeNetwork
Includes boundaries (network first, broadcast last) in the output.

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
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32FromIPv4 {
            param(
                [Parameter(Mandatory = $true)]
                [System.Net.IPAddress]$IPAddress
            )

            $bytes = $IPAddress.GetAddressBytes()
            [array]::Reverse($bytes)

            return [uint32][BitConverter]::ToUInt32($bytes, 0)
        }

        function ConvertTo-IPv4FromUInt32 {
            param(
                [Parameter(Mandatory = $true)]
                [uint32]$Value
            )

            $bytes = [BitConverter]::GetBytes($Value)
            [array]::Reverse($bytes)

            return [System.Net.IPAddress]::new($bytes)
        }
    }

    process {
        $parsedIp = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIp)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }

        if ($parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address is not IPv4: '$SubnetAddress'."
        }

        if ($PrefixLength -eq 0) {
            $mask = [uint32]0
        }
        else {
            # Build subnet mask by left-shifting all 1s and casting result to [uint32].
            $mask = [uint32]([uint32]::MaxValue -shl (32 - $PrefixLength))
        }

        $ipUInt = ConvertTo-UInt32FromIPv4 -IPAddress $parsedIp

        # Derive network by applying bitwise AND between IP and subnet mask.
        $networkUInt = [uint32]($ipUInt -band $mask)

        if ($ipUInt -ne $networkUInt) {
            throw "Address '$SubnetAddress/$PrefixLength' is not on a subnet boundary. Expected network address: '$((ConvertTo-IPv4FromUInt32 -Value $networkUInt).ToString())'."
        }

        # Create wildcard by XOR with all 1s, then compute broadcast as network OR wildcard.
        $wildcardUInt = [uint32]($mask -bxor [uint32]::MaxValue)
        $broadcastUInt = [uint32]($networkUInt -bor $wildcardUInt)

        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork.IsPresent) {
            $null = $results.Add((ConvertTo-IPv4FromUInt32 -Value $networkUInt).ToString())
        }

        if ($PrefixLength -le 30) {
            # Host range is network+1 through broadcast-1 for traditional IPv4 subnets.
            $firstHost = [uint32]($networkUInt + 1)
            $lastHost = [uint32]($broadcastUInt - 1)

            for ($current = $firstHost; $current -le $lastHost; $current = [uint32]($current + 1)) {
                $null = $results.Add((ConvertTo-IPv4FromUInt32 -Value $current).ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $null = $results.Add((ConvertTo-IPv4FromUInt32 -Value $broadcastUInt).ToString())
        }

        [string[]]$results
    }
}
