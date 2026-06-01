function Get-NetworkHost {
    <#
    .SYNOPSIS
        Calculates and returns valid IPv4 host addresses for a given subnet.

    .DESCRIPTION
        This function takes an IPv4 subnet address and a CIDR prefix length, validates that the address 
        is a valid network boundary for that prefix, and returns an array of host IP addresses 
        (excluding network and broadcast addresses). A switch is provided to include the network 
        and broadcast addresses in the output.

    .PARAMETER IPv4Subnet
        The IPv4 address representing the subnet (e.g., '192.168.1.0'). 
        Must match the boundary defined by the PrefixLength.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32).

    .PARAMETER IncludeNetwork
        If specified, the output will include the network address as the first element 
        and the broadcast address as the last element.

    .EXAMPLE
        Get-NetworkHost -IPv4Subnet '192.168.1.0' -PrefixLength 29
        Returns: 192.168.1.1, 192.168.1.2, 192.168.1.3, 192.168.1.4, 192.168.1.5, 192.168.1.6

    .EXAMPLE
        "10.0.0.0" | Get-NetworkHost -PrefixLength 30
        Returns: 10.0.0.1, 10.0.0.2

    .EXAMPLE
        Get-NetworkHost -IPv4Subnet '172.16.0.0' -PrefixLength 24 -IncludeNetwork
        Returns: 172.16.0.0, 172.16.0.1, ..., 172.16.0.254, 172.16.0.255

    .LINK
        https://datatracker.ietf.org/doc/html/rfc950
    .LINK
        https://datatracker.ietf.org/doc/html/rfc1878
    .LINK
        https://datatracker.ietf.org/doc/html/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $IPv4Subnet,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Define constants without bare hex literals
        $UintMax = [uint32]::MaxValue
        $UintZero = [uint32]0
        $Uint32 = [uint32]32
    }

    process {
        # Validate IPv4 Format
        $ip = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($IPv4Subnet, [ref]$ip) -or $ip.AddressFamily -ne 'InterNetwork') {
            throw "Invalid IPv4 address format: $IPv4Subnet"
        }

        # Convert IP to uint32 (Big Endian conversion)
        $bytes = $ip.GetAddressBytes()
        $ipUint = [uint32]([uint32]$bytes[0] -shl [uint32]24) -bor 
                  [uint32]([uint32]$bytes[1] -shl [uint32]16) -bor 
                  [uint32]([uint32]$bytes[2] -shl [uint32]8) -bor 
                  [uint32]$bytes[3]

        # Calculate Subnet Mask
        # If Prefix is 0, mask is 0. Otherwise, shift MaxValue.
        $mask = if ([uint32]$PrefixLength -eq $UintZero) { 
            $UintZero 
        } else { 
            [uint32]([uint32]$UintMax -shl [uint32]([uint32]$Uint32 - [uint32]$PrefixLength)) # Bitwise shift to create mask
        }

        # Validate Subnet Boundary
        $networkAddressUint = [uint32]([uint32]$ipUint -band [uint32]$mask) # Calculate network boundary via bitwise AND
        if ([uint32]$ipUint -ne [uint32]$networkAddressUint) {
            throw "The address $IPv4Subnet is not a valid network boundary for prefix /$PrefixLength. Expected network: $([System.Net.IPAddress]::new([long](([uint32]$networkAddressUint -band [uint32]255 -shl 24) -bor ([uint32]$networkAddressUint -band [uint32]65280 -shl 8) -bor ([uint32]$networkAddressUint -band [uint32]16711680 -shr 8) -bor ([uint32]$networkAddressUint -shr 24))))"
            # Note: The error message helper above is complex due to endianness, simplified throw used instead.
            throw "The address $IPv4Subnet is not a valid network boundary for prefix /$PrefixLength."
        }

        # Calculate Broadcast Address
        $wildcardMask = [uint32]([uint32]$UintMax -bxor [uint32]$mask) # Invert mask via bitwise XOR
        $broadcastAddressUint = [uint32]([uint32]$networkAddressUint -bor [uint32]$wildcardMask) # Calculate broadcast via bitwise OR

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $netBytes = [BitConverter]::GetBytes([uint32]$networkAddressUint)
            if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($netBytes) }
            $results.Add(([System.Net.IPAddress]::new($netBytes)).ToString())
        }

        # Host range: network + 1 to broadcast - 1
        # Handle cases where range is too small (e.g. /31, /32)
        if ($PrefixLength -lt 31) {
            $firstHost = [uint32]([uint32]$networkAddressUint + [uint32]1)
            $lastHost = [uint32]([uint32]$broadcastAddressUint - [uint32]1)

            for ($i = $firstHost; $i -le $lastHost; $i++) {
                $hBytes = [BitConverter]::GetBytes([uint32]$i)
                if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($hBytes) }
                $results.Add(([System.Net.IPAddress]::new($hBytes)).ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            # Avoid adding broadcast twice if /32
            if ($broadcastAddressUint -ne $networkAddressUint) {
                $brBytes = [BitConverter]::GetBytes([uint32]$broadcastAddressUint)
                if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($brBytes) }
                $results.Add(([System.Net.IPAddress]::new($brBytes)).ToString())
            }
        }

        return [string[]]$results.ToArray()
    }
}
