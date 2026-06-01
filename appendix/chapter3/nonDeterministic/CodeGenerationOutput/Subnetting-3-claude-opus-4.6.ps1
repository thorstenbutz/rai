function Get-SubnetHost {
<#
.SYNOPSIS
    Enumerates host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Calculates all usable host addresses for a specified IPv4 subnet and CIDR prefix length.
    By default, excludes the network and broadcast addresses. Use -IncludeNetwork to include them.
    All address math uses explicit [uint32] bitwise operations.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

    Returns '192.168.1.1' and '192.168.1.2' (the two usable hosts in a /30).

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } | Get-SubnetHost

    Pipes subnet info via property names, returning hosts 10.0.0.1 through 10.0.0.6.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.4.0' -PrefixLength 24 -IncludeNetwork

    Returns all 256 addresses including network (172.16.4.0) and broadcast (172.16.4.255).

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
        $ipObj = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObj)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }
        if ($ipObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not IPv4."
        }

        # Convert IP octets to uint32 in network byte order
        $bytes = $ipObj.GetAddressBytes()
        [uint32]$ipUint = ([uint32]$bytes[0] -shl 24) -bor ([uint32]$bytes[1] -shl 16) -bor ([uint32]$bytes[2] -shl 8) -bor [uint32]$bytes[3]  # Pack 4 octets into uint32

        # Build subnet mask: shift a full-ones block left by host bits
        if ($PrefixLength -eq 0) {
            [uint32]$mask = [uint32]0  # /0 means no network bits
        }
        else {
            [uint32]$mask = [uint32]([uint32]4294967295 -shl (32 - $PrefixLength))  # 4294967295 = 2^32-1, all ones
        }

        # Validate address is on subnet boundary (network bits must match)
        [uint32]$networkAddr = $ipUint -band $mask  # Apply mask to get network address
        if ($networkAddr -ne $ipUint) {
            throw "Address '$SubnetAddress' is not a valid subnet boundary for /$PrefixLength. Expected '$( ConvertTo-IPString $networkAddr )'."
        }

        # Calculate broadcast: network OR inverse of mask (host bits all ones)
        [uint32]$hostMask = $mask -bxor [uint32]4294967295  # Invert mask to get host mask via XOR with all-ones
        [uint32]$broadcastAddr = $networkAddr -bor $hostMask  # Set all host bits to 1

        # Build output array
        [string[]]$result = @()

        if ($IncludeNetwork) {
            $result += ([System.Net.IPAddress]($networkAddr | ConvertTo-ByteArray)).ToString()
        }

        # Enumerate host addresses (network+1 through broadcast-1)
        [uint32]$first = $networkAddr + [uint32]1  # First usable host
        [uint32]$last  = $broadcastAddr - [uint32]1  # Last usable host

        if ($broadcastAddr -gt $networkAddr -and $first -le $last) {
            for ([uint32]$i = $first; $i -le $last; $i++) {
                $addrBytes = [byte[]]@(
                    [byte](($i -shr 24) -band [uint32]255),  # Extract octet 1
                    [byte](($i -shr 16) -band [uint32]255),  # Extract octet 2
                    [byte](($i -shr 8)  -band [uint32]255),  # Extract octet 3
                    [byte]($i -band [uint32]255)              # Extract octet 4
                )
                $result += ([System.Net.IPAddress]::new($addrBytes)).ToString()
            }
        }

        if ($IncludeNetwork) {
            $result += ([System.Net.IPAddress]($broadcastAddr | ConvertTo-ByteArray)).ToString()
        }

        return $result
    }

    begin {
        # Helper filter: convert uint32 to byte array for IPAddress constructor
        filter ConvertTo-ByteArray {
            [byte[]]@(
                [byte](($_ -shr 24) -band [uint32]255),
                [byte](($_ -shr 16) -band [uint32]255),
                [byte](($_ -shr 8)  -band [uint32]255),
                [byte]($_ -band [uint32]255)
            )
        }
    }
}
