function Get-SubnetHost {
<#
.SYNOPSIS
    Enumerates host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Calculates all usable host addresses for a specified IPv4 subnet and CIDR prefix length.
    By default, excludes the network and broadcast addresses. Use -IncludeNetwork to include
    both boundary addresses in the output. All addresses are returned as strings via
    [System.Net.IPAddress].ToString(). Bitwise operations use [uint32] casting throughout.

.PARAMETER SubnetAddress
    The IPv4 network address of the subnet (e.g., '192.168.1.0').

.PARAMETER PrefixLength
    The CIDR prefix length (0-32) defining the subnet mask.

.PARAMETER IncludeNetwork
    When specified, prepends the network address and appends the broadcast address to the output.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

    Returns:
    192.168.1.1
    192.168.1.2

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } | Get-SubnetHost

    Returns the 6 usable host addresses in the 10.0.0.0/29 subnet via pipeline binding.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

    Returns:
    172.16.0.0
    172.16.0.1
    172.16.0.2
    172.16.0.3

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

        # Convert IP to uint32 (network byte order is big-endian)
        $bytes = $ipObj.GetAddressBytes()
        [uint32]$ipInt = ([uint32]$bytes[0] -shl 24) -bor ([uint32]$bytes[1] -shl 16) -bor ([uint32]$bytes[2] -shl 8) -bor [uint32]$bytes[3]  # Pack octets into 32-bit integer

        # Build subnet mask: shift a full-bits value left by host bits count
        if ($PrefixLength -eq 0) {
            [uint32]$mask = [uint32]0
        }
        else {
            [uint32]$mask = [uint32]([uint32]4294967295 -shl (32 - $PrefixLength))  # 4294967295 = 2^32-1, all bits set; left-shift clears host bits
        }

        # Validate that the address is on the subnet boundary (network bits only)
        [uint32]$networkInt = $ipInt -band $mask  # Apply mask to get network portion
        if ($networkInt -ne $ipInt) {
            throw "Address '$SubnetAddress' is not a valid subnet boundary for /$PrefixLength. Expected '$([System.Net.IPAddress]::new([System.BitConverter]::GetBytes([uint32](([uint32]$networkInt -shr 24) -bor (([uint32]$networkInt -band [uint32]16711680) -shr 8) -bor (([uint32]$networkInt -band [uint32]65280) -shl 8) -bor ([uint32]$networkInt -shl 24)))).ToString())'."
        }

        # Calculate broadcast: network OR inverse of mask (host bits all set)
        [uint32]$hostMask = $mask -bxor [uint32]4294967295  # XOR with all-ones to invert mask, yielding wildcard/host mask
        [uint32]$broadcastInt = $networkInt -bor $hostMask   # Set all host bits to 1 for broadcast

        # Helper to convert uint32 back to IP string
        $toIpString = {
            param([uint32]$addr)
            # Repack uint32 into byte array in network byte order
            [byte[]]$b = @(
                [byte](($addr -shr 24) -band [uint32]255),  # First octet from highest 8 bits
                [byte](($addr -shr 16) -band [uint32]255),  # Second octet
                [byte](($addr -shr 8) -band [uint32]255),   # Third octet
                [byte]($addr -band [uint32]255)              # Fourth octet
            )
            return ([System.Net.IPAddress]::new($b)).ToString()
        }

        # Build output array
        [System.Collections.Generic.List[string]]$results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $results.Add((& $toIpString $networkInt))
        }

        # Enumerate host addresses (network + 1 through broadcast - 1)
        [uint32]$firstHost = $networkInt + [uint32]1   # First usable host is one above network address
        [uint32]$lastHost = $broadcastInt - [uint32]1  # Last usable host is one below broadcast address

        if ($PrefixLength -le 30 -and $firstHost -le $lastHost) {
            for ([uint32]$i = $firstHost; $i -le $lastHost; $i++) {
                $results.Add((& $toIpString $i))
            }
        }

        if ($IncludeNetwork) {
            $results.Add((& $toIpString $broadcastInt))
        }

        return [string[]]$results.ToArray()
    }
}
