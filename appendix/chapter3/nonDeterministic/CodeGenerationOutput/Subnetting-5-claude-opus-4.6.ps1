function Get-SubnetHost {
<#
.SYNOPSIS
    Enumerates host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Calculates and returns all usable host addresses for a specified IPv4 subnet
    and CIDR prefix length. By default, the network and broadcast addresses are
    excluded. Use -IncludeNetwork to include both boundary addresses in the output.

    All subnet math uses explicit [uint32] casting for bitwise operations.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 24

    Returns all 254 usable host addresses in the 192.168.1.0/24 subnet.

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHost

    Demonstrates pipeline input via ValueFromPipelineByPropertyName, returning
    10.0.0.1 and 10.0.0.2.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns network (172.16.0.0), hosts (172.16.0.1, 172.16.0.2), and
    broadcast (172.16.0.3) addresses.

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
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $parsedIp = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIp)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }
        if ($parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not IPv4."
        }

        # Convert IP octets to a single uint32 in network byte order
        $octets = $parsedIp.GetAddressBytes()
        [uint32]$ipInt = ([uint32]$octets[0] -shl 24) -bor ([uint32]$octets[1] -shl 16) -bor ([uint32]$octets[2] -shl 8) -bor [uint32]$octets[3]  # pack 4 octets into uint32

        # Build subnet mask: shift left to create PrefixLength leading 1-bits
        if ($PrefixLength -eq 0) {
            [uint32]$mask = [uint32]0  # /0 means no masked bits
        }
        else {
            [uint32]$mask = [uint32]([uint32]4294967295 -shl (32 - $PrefixLength))  # 4294967295 = all 32 bits set (0xFFFFFFFF as decimal)
        }

        # Compute network address by ANDing IP with mask
        [uint32]$networkInt = $ipInt -band $mask  # bitwise AND isolates network portion

        # Validate that the provided address is actually on the subnet boundary
        if ($networkInt -ne $ipInt) {
            throw "Address '$SubnetAddress' is not a valid subnet boundary for /$PrefixLength. Expected '$( ConvertTo-IPString $networkInt )'."
        }

        # Compute host mask (inverse of subnet mask)
        [uint32]$hostMask = $mask -bxor [uint32]4294967295  # XOR with all-ones to invert mask bits

        # Compute broadcast address by ORing network with host mask
        [uint32]$broadcastInt = $networkInt -bor $hostMask  # set all host bits to 1

        # Build output array
        [System.Collections.Generic.List[string]]$results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]((ConvertTo-NetworkOrder $networkInt))).ToString())
        }

        # Enumerate host addresses (network+1 through broadcast-1)
        [uint32]$first = $networkInt + [uint32]1  # first usable host
        [uint32]$last  = $broadcastInt - [uint32]1  # last usable host

        if ($broadcastInt -gt $networkInt -and $last -ge $first) {
            for ([uint32]$i = $first; $i -le $last; $i++) {
                $results.Add(([System.Net.IPAddress]((ConvertTo-NetworkOrder $i))).ToString())
            }
        }

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]((ConvertTo-NetworkOrder $broadcastInt))).ToString())
        }

        return [string[]]$results.ToArray()
    }

    begin {
        # Helper: convert uint32 host-order to int64 network-order for IPAddress constructor
        function ConvertTo-NetworkOrder {
            param([uint32]$Value)
            # Rearrange bytes from host order (MSB first in our uint32) to .NET IPAddress expected order
            [byte[]]$bytes = @(
                [byte](($Value -shr 24) -band [uint32]255)  # extract first octet
                [byte](($Value -shr 16) -band [uint32]255)  # extract second octet
                [byte](($Value -shr 8)  -band [uint32]255)  # extract third octet
                [byte]($Value -band [uint32]255)             # extract fourth octet
            )
            return [System.BitConverter]::ToInt64(@($bytes[3], $bytes[2], $bytes[1], $bytes[0], 0, 0, 0, 0), 0)
        }

        # Helper: convert uint32 to dotted-decimal string for error messages
        function ConvertTo-IPString {
            param([uint32]$Value)
            return ([System.Net.IPAddress]((ConvertTo-NetworkOrder $Value))).ToString()
        }
    }
}
