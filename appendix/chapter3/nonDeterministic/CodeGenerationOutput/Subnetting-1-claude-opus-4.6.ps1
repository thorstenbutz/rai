function Get-SubnetHost {
<#
.SYNOPSIS
    Enumerates host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Calculates all usable host addresses for a specified IPv4 subnet and CIDR prefix length.
    By default, excludes the network and broadcast addresses. Use -IncludeNetwork to include
    both boundary addresses in the output. All addresses are returned as strings via
    [System.Net.IPAddress].ToString().

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

    Returns '192.168.1.1' and '192.168.1.2' (the two usable hosts in a /30).

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } | Get-SubnetHost

    Pipes subnet information via ValueFromPipelineByPropertyName, returning 6 host addresses.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns '172.16.0.0', '172.16.0.1', '172.16.0.2', '172.16.0.3' including network and broadcast.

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
        $ipObject = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObject)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }
        if ($ipObject.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not IPv4."
        }

        # Convert IP bytes to uint32 in network byte order (big-endian)
        $bytes = $ipObject.GetAddressBytes()
        [uint32]$ipUint = ([uint32]$bytes[0] -shl 24) -bor ([uint32]$bytes[1] -shl 16) -bor ([uint32]$bytes[2] -shl 8) -bor ([uint32]$bytes[3]) # pack 4 octets into uint32

        # Build subnet mask: shift a full-bits value left by host bits count
        if ($PrefixLength -eq 0) {
            [uint32]$mask = [uint32]0
        }
        else {
            [uint32]$mask = ([uint32]4294967295) -shl (32 - $PrefixLength) # left-shift all-ones by host bit count to form mask
        }

        # Validate that address lies on the subnet boundary (network bits match)
        [uint32]$networkAddr = $ipUint -band $mask # bitwise AND isolates network portion
        if ($networkAddr -ne $ipUint) {
            # Compute expected network address for error message
            $expectedBytes = [byte[]]@(
                ([uint32]$networkAddr -shr 24) -band [uint32]255,
                ([uint32]$networkAddr -shr 16) -band [uint32]255,
                ([uint32]$networkAddr -shr 8) -band [uint32]255,
                [uint32]$networkAddr -band [uint32]255
            )
            $expectedAddr = ([System.Net.IPAddress]::new($expectedBytes)).ToString()
            throw "Address '$SubnetAddress' is not on the subnet boundary for /$PrefixLength. Expected '$expectedAddr'."
        }

        # Calculate broadcast: XOR mask with all-ones to get host mask, then OR with network
        [uint32]$hostMask = $mask -bxor [uint32]4294967295 # XOR with all-ones to invert mask (host bits)
        [uint32]$broadcastAddr = $networkAddr -bor $hostMask # set all host bits to 1 for broadcast

        # Build output array
        [string[]]$result = @()

        if ($IncludeNetwork) {
            $netBytes = [byte[]]@(
                ([uint32]$networkAddr -shr 24) -band [uint32]255, # extract octet 1 from network address
                ([uint32]$networkAddr -shr 16) -band [uint32]255, # extract octet 2
                ([uint32]$networkAddr -shr 8) -band [uint32]255,  # extract octet 3
                [uint32]$networkAddr -band [uint32]255            # extract octet 4
            )
            $result += ([System.Net.IPAddress]::new($netBytes)).ToString()
        }

        # Enumerate host addresses (network+1 through broadcast-1)
        [uint32]$firstHost = $networkAddr + [uint32]1
        [uint32]$lastHost = $broadcastAddr - [uint32]1

        if ($firstHost -le $lastHost) {
            for ([uint32]$current = $firstHost; $current -le $lastHost; $current++) {
                $addrBytes = [byte[]]@(
                    ([uint32]$current -shr 24) -band [uint32]255, # extract octet 1 via right-shift 24
                    ([uint32]$current -shr 16) -band [uint32]255, # extract octet 2 via right-shift 16
                    ([uint32]$current -shr 8) -band [uint32]255,  # extract octet 3 via right-shift 8
                    [uint32]$current -band [uint32]255            # extract octet 4 via mask low byte
                )
                $result += ([System.Net.IPAddress]::new($addrBytes)).ToString()
            }
        }

        if ($IncludeNetwork) {
            $bcastBytes = [byte[]]@(
                ([uint32]$broadcastAddr -shr 24) -band [uint32]255, # extract octet 1 from broadcast
                ([uint32]$broadcastAddr -shr 16) -band [uint32]255, # extract octet 2
                ([uint32]$broadcastAddr -shr 8) -band [uint32]255,  # extract octet 3
                [uint32]$broadcastAddr -band [uint32]255            # extract octet 4
            )
            $result += ([System.Net.IPAddress]::new($bcastBytes)).ToString()
        }

        return $result
    }
}
