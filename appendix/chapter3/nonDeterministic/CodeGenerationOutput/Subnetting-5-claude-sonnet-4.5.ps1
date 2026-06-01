function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates host IP addresses for a given IPv4 subnet.

    .DESCRIPTION
        Get-SubnetHost calculates and returns all usable host IP addresses within a specified IPv4 subnet.
        By default, it excludes the network and broadcast addresses, returning only valid host addresses.
        The -IncludeNetwork switch prepends the network address and appends the broadcast address to the output.
        
        All subnet calculations use bitwise operations on unsigned 32-bit integers.
        Input validation ensures the subnet address matches the network boundary for the given CIDR prefix.

    .PARAMETER SubnetAddress
        The IPv4 subnet address in dotted-decimal notation (e.g., "192.168.1.0").
        Must be a valid IPv4 address that aligns with the subnet boundary defined by the CIDR prefix.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32) indicating the number of network bits in the subnet mask.
        For example, 24 represents a /24 network (255.255.255.0 subnet mask).

    .PARAMETER IncludeNetwork
        When specified, includes the network address (first) and broadcast address (last) in the output array.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress "192.168.1.0" -PrefixLength 29
        
        Returns the 6 usable host addresses in the 192.168.1.0/29 subnet:
        192.168.1.1, 192.168.1.2, 192.168.1.3, 192.168.1.4, 192.168.1.5, 192.168.1.6

    .EXAMPLE
        [PSCustomObject]@{SubnetAddress="10.0.0.0"; PrefixLength=30} | Get-SubnetHost
        
        Demonstrates pipeline input using property names.
        Returns the 2 usable host addresses: 10.0.0.1, 10.0.0.2

    .EXAMPLE
        Get-SubnetHost -SubnetAddress "172.16.0.0" -PrefixLength 28 -IncludeNetwork
        
        Returns all 16 addresses including network (172.16.0.0) and broadcast (172.16.0.15):
        172.16.0.0, 172.16.0.1, ..., 172.16.0.14, 172.16.0.15

    .LINK
        https://tools.ietf.org/html/rfc950

    .LINK
        https://tools.ietf.org/html/rfc1878

    .LINK
        https://tools.ietf.org/html/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(Mandatory = $false)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $ipAddr = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddr)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        # Ensure address family is IPv4
        if ($ipAddr.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: $SubnetAddress"
        }

        # Convert IPv4 address to uint32 (network byte order to host byte order)
        $ipBytes = $ipAddr.GetAddressBytes()
        [Array]::Reverse($ipBytes)  # Convert from network (big-endian) to host (little-endian)
        $ipUInt32 = [System.BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate subnet mask as uint32 (shift left to create mask, then cast)
        $hostBits = [uint32](32 - $PrefixLength)
        $subnetMask = [uint32]0
        if ($PrefixLength -gt 0) {
            # Create mask by shifting: (2^32 - 2^hostBits) = all 1s with hostBits trailing 0s
            $subnetMask = [uint32]([uint32]::MaxValue -shl $hostBits)
        }

        # Calculate network address by ANDing IP with subnet mask
        $networkUInt32 = [uint32]($ipUInt32 -band $subnetMask)

        # Validate that provided address matches the network boundary
        if ($ipUInt32 -ne $networkUInt32) {
            # Convert network address back to string for error message
            $networkBytes = [System.BitConverter]::GetBytes($networkUInt32)
            [Array]::Reverse($networkBytes)
            $expectedNetwork = ([System.Net.IPAddress]::new($networkBytes)).ToString()
            throw "Subnet address $SubnetAddress does not match network boundary. Expected: $expectedNetwork/$PrefixLength"
        }

        # Calculate broadcast address by ORing network with inverted mask
        $invertedMask = [uint32]($subnetMask -bxor [uint32]::MaxValue)
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $invertedMask)

        # Determine start and end addresses based on -IncludeNetwork switch
        if ($IncludeNetwork) {
            $startUInt32 = $networkUInt32
            $endUInt32 = $broadcastUInt32
        }
        else {
            # Exclude network and broadcast: start at network+1, end at broadcast-1
            $startUInt32 = [uint32]($networkUInt32 + [uint32]1)
            $endUInt32 = [uint32]($broadcastUInt32 - [uint32]1)
        }

        # Build output array
        $results = [System.Collections.Generic.List[string]]::new()

        # Iterate through address range
        for ($currentUInt32 = $startUInt32; $currentUInt32 -le $endUInt32; $currentUInt32 = [uint32]($currentUInt32 + [uint32]1)) {
            # Convert uint32 back to IPv4 address string
            $currentBytes = [System.BitConverter]::GetBytes($currentUInt32)
            [Array]::Reverse($currentBytes)  # Convert back to network byte order
            $currentIP = [System.Net.IPAddress]::new($currentBytes)
            $results.Add($currentIP.ToString())

            # Safety check to prevent infinite loop on /0 (handle wrap-around at uint32.MaxValue)
            if ($currentUInt32 -eq [uint32]::MaxValue) {
                break
            }
        }

        # Return as string array
        return $results.ToArray()
    }
}
