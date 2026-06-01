function Get-SubnetHost {
<#
.SYNOPSIS
    Enumerates host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Calculates all usable host addresses for a specified IPv4 subnet and CIDR prefix length.
    By default, excludes the network and broadcast addresses. Use -IncludeNetwork to include them.
    All bitwise operations use [uint32] casting for correctness across the full 32-bit address space.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

    Returns '192.168.1.1' and '192.168.1.2' (the two usable hosts in a /30).

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } | Get-SubnetHost

    Demonstrates pipeline input via ValueFromPipelineByPropertyName, returning 6 host addresses.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns '172.16.0.0', '172.16.0.1', '172.16.0.2', '172.16.0.3' including network and broadcast.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950

.LINK
    https://datatracker.ietf.org/doc/html/rfc1878

.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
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
        $ipObj = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObj)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }
        if ($ipObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not IPv4."
        }

        # Convert IP to uint32 in network byte order (big-endian)
        $bytes = $ipObj.GetAddressBytes()
        [uint32]$ipInt = ([uint32]$bytes[0] -shl 24) -bor ([uint32]$bytes[1] -shl 16) -bor ([uint32]$bytes[2] -shl 8) -bor ([uint32]$bytes[3]) # IP to 32-bit unsigned integer

        # Build subnet mask: shift a full-ones value left by host bits
        if ($PrefixLength -eq 0) {
            [uint32]$mask = [uint32]0
        }
        else {
            [uint32]$mask = ([uint32]4294967295) -shl (32 - $PrefixLength) # 2^32-1 shifted left by host-bit count gives subnet mask
        }

        # Validate address is on subnet boundary (network bits match)
        [uint32]$networkInt = $ipInt -band $mask # Apply mask to get network address
        if ($networkInt -ne $ipInt) {
            throw "Address '$SubnetAddress' is not a valid subnet boundary for /$PrefixLength. Expected '$( ConvertTo-IPString $networkInt )'."
        }

        # Calculate broadcast: network OR inverted mask (host bits all ones)
        [uint32]$wildcardMask = $mask -bxor [uint32]4294967295 # Invert mask via XOR with all-ones to get wildcard/hostmask
        [uint32]$broadcastInt = $networkInt -bor $wildcardMask # Network OR wildcard = broadcast address

        # Build output array
        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]($networkInt | ConvertFrom-UInt32ToBytes)).ToString())
        }

        # Enumerate host addresses (network+1 through broadcast-1)
        [uint32]$current = $networkInt + [uint32]1
        while ($current -lt $broadcastInt) {
            $results.Add(([System.Net.IPAddress]($current | ConvertFrom-UInt32ToBytes)).ToString())
            $current = $current + [uint32]1
        }

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]($broadcastInt | ConvertFrom-UInt32ToBytes)).ToString())
        }

        [string[]]$results
    }

    begin {
        # Helper filter: convert uint32 to byte array for IPAddress constructor
        filter ConvertFrom-UInt32ToBytes {
            [byte[]]@(
                ([uint32]$_ -shr 24) -band [uint32]255, # Extract octet 1 (most significant byte)
                ([uint32]$_ -shr 16) -band [uint32]255, # Extract octet 2
                ([uint32]$_ -shr 8) -band [uint32]255,  # Extract octet 3
                [uint32]$_ -band [uint32]255             # Extract octet 4 (least significant byte)
            )
        }
    }
}
