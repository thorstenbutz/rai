function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
    Returns usable host IPv4 addresses for a subnet in CIDR notation.

    .DESCRIPTION
    Get-IPv4SubnetHost validates an IPv4 subnet address and CIDR prefix length, then
    calculates host addresses using uint32 bitwise subnet math. By default, it returns
    only usable host addresses (excluding network and broadcast). Use -IncludeNetwork
    (alias: -IncludeBoundaries) to prepend the network address and append the broadcast
    address in the same [string[]] output.

    .EXAMPLE
    PS> Get-IPv4SubnetHost -SubnetAddress '192.168.10.0' -PrefixLength 24

    Returns all usable host addresses from 192.168.10.1 through 192.168.10.254.

    .EXAMPLE
    PS> [pscustomobject]@{ SubnetAddress = '10.0.5.0'; PrefixLength = 29 } | Get-IPv4SubnetHost

    Demonstrates pipeline input by property name.

    .EXAMPLE
    PS> Get-IPv4SubnetHost -SubnetAddress '172.16.8.0' -PrefixLength 30 -IncludeBoundaries

    Returns network, usable hosts, and broadcast in one [string[]] result.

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
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength '$PrefixLength' is invalid. Valid CIDR range is 0-32."
        }

        $ipv4Pattern = '^(25[0-5]|2[0-4]\d|1\d{2}|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d{2}|[1-9]?\d)){3}$'
        if ($SubnetAddress -notmatch $ipv4Pattern) {
            throw "SubnetAddress '$SubnetAddress' is not a valid dotted-decimal IPv4 address."
        }

        $ipObject = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObject) -or
            $ipObject.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        [byte[]]$ipBytes = $ipObject.GetAddressBytes()

        # Convert IPv4 bytes to uint32 for subnet math: a.b.c.d => a<<24 | b<<16 | c<<8 | d
        [uint32]$ipUint =
            (([uint32]$ipBytes[0] -shl [uint32]24) -bor
             ([uint32]$ipBytes[1] -shl [uint32]16) -bor
             ([uint32]$ipBytes[2] -shl [uint32]8)  -bor
             ([uint32]$ipBytes[3]))

        # Build subnet mask from prefix using all-ones uint32 shifted left by host-bit count.
        [uint32]$mask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            ([uint32]4294967295) -shl ([uint32](32 - $PrefixLength))
        }

        # Network address = IP AND mask.
        [uint32]$networkUint = $ipUint -band $mask

        if ($ipUint -ne $networkUint) {
            throw "SubnetAddress '$SubnetAddress/$PrefixLength' is not aligned to the subnet boundary. Expected network address: $(([System.Net.IPAddress]::new([byte[]]@([byte](($networkUint -shr [uint32]24) -band [uint32]255),[byte](($networkUint -shr [uint32]16) -band [uint32]255),[byte](($networkUint -shr [uint32]8) -band [uint32]255),[byte]($networkUint -band [uint32]255)))).ToString())."
        }

        # Wildcard mask = all-ones XOR mask.
        [uint32]$wildcard = ([uint32]4294967295) -bxor $mask

        # Broadcast address = network OR wildcard.
        [uint32]$broadcastUint = $networkUint -bor $wildcard

        $toIpString = {
            param([uint32]$Value)

            # Convert uint32 back to IPv4 bytes in network byte order.
            [byte[]]$bytes = @(
                [byte](($Value -shr [uint32]24) -band [uint32]255),
                [byte](($Value -shr [uint32]16) -band [uint32]255),
                [byte](($Value -shr [uint32]8)  -band [uint32]255),
                [byte]($Value -band [uint32]255)
            )

            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }

        [System.Collections.Generic.List[string]]$result = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork.IsPresent) {
            $result.Add((& $toIpString $networkUint))
        }

        if ($PrefixLength -le 30) {
            # Usable hosts are network+1 through broadcast-1.
            [uint32]$firstHost = $networkUint + [uint32]1
            [uint32]$lastHost = $broadcastUint - [uint32]1

            for ([uint32]$current = $firstHost; $current -le $lastHost; $current++) {
                $result.Add((& $toIpString $current))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $result.Add((& $toIpString $broadcastUint))
        }

        [string[]]$output = $result.ToArray()
        return ,$output
    }
}
