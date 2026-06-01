function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates a list of host IP addresses from an IPv4 subnet.

    .DESCRIPTION
        Get-SubnetHost calculates and returns all usable host IP addresses within
        a specified IPv4 subnet defined by a network address and CIDR prefix length.
        By default, it excludes the network and broadcast addresses. Use the
        -IncludeNetwork switch to include both boundary addresses in the output.

        The function performs validation to ensure:
        - The CIDR prefix is within the valid range (0-32)
        - The subnet address is a valid IPv4 address
        - The subnet address matches the network boundary for the given prefix

        All subnet calculations use bitwise operations with [uint32] operands.

    .PARAMETER SubnetAddress
        The IPv4 subnet address (e.g., "192.168.1.0"). Must match the network
        boundary for the specified CIDR prefix length.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32) that defines the subnet mask.

    .PARAMETER IncludeNetwork
        When specified, includes the network address as the first element and
        the broadcast address as the last element in the returned array.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress "192.168.1.0" -PrefixLength 29

        Returns the 6 usable host addresses in the 192.168.1.0/29 subnet:
        192.168.1.1 through 192.168.1.6

    .EXAMPLE
        [PSCustomObject]@{SubnetAddress="10.0.0.0"; PrefixLength=30} | Get-SubnetHost

        Demonstrates pipeline input by property name. Returns the 2 usable host
        addresses: 10.0.0.1 and 10.0.0.2

    .EXAMPLE
        Get-SubnetHost -SubnetAddress "172.16.0.0" -PrefixLength 28 -IncludeNetwork

        Returns all 16 addresses including network (172.16.0.0) and broadcast
        (172.16.0.15) addresses.

    .LINK
        https://tools.ietf.org/html/rfc950

    .LINK
        https://tools.ietf.org/html/rfc1878

    .LINK
        https://tools.ietf.org/html/rfc4632
    #>

    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $ipAddressObj = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddressObj)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        # Ensure it's an IPv4 address (not IPv6)
        if ($ipAddressObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: $SubnetAddress"
        }

        # Convert IP address to [uint32] in network byte order (big-endian)
        $ipBytes = $ipAddressObj.GetAddressBytes()
        [Array]::Reverse($ipBytes)  # Convert from network order to host order
        $ipAsUint32 = [BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate subnet mask as [uint32]: shift 1 left by 32 bits, then right by PrefixLength
        $subnetMask = if ($PrefixLength -eq 0) {
            [uint32]0
        } else {
            # Create mask by shifting: (2^32 - 1) << (32 - PrefixLength)
            [uint32]([uint64]0xFFFFFFFF -shl (32 - $PrefixLength))
        }

        # Calculate network address by ANDing IP with subnet mask
        $networkAddress = $ipAsUint32 -band $subnetMask

        # Validate that the provided subnet address matches the network boundary
        if ($ipAsUint32 -ne $networkAddress) {
            throw "Subnet address $SubnetAddress does not match network boundary for /$PrefixLength"
        }

        # Calculate broadcast address by ORing network address with inverted mask
        # Invert mask by XORing with all 1s (0xFFFFFFFF)
        $invertedMask = $subnetMask -bxor [uint32]0xFFFFFFFF
        $broadcastAddress = $networkAddress -bor $invertedMask

        # Calculate total number of addresses in subnet
        $totalAddresses = [uint64]1 -shl (32 - $PrefixLength)

        # Determine start and end addresses based on -IncludeNetwork switch
        if ($IncludeNetwork) {
            $startAddress = $networkAddress
            $endAddress = $broadcastAddress
        } else {
            # Skip network address (first) and broadcast address (last)
            $startAddress = $networkAddress + [uint32]1
            $endAddress = $broadcastAddress - [uint32]1
        }

        # Generate array of IP addresses
        $result = @()
        for ($current = $startAddress; $current -le $endAddress; $current++) {
            # Convert [uint32] back to IP address bytes in network order
            $currentBytes = [BitConverter]::GetBytes([uint32]$current)
            [Array]::Reverse($currentBytes)  # Convert from host order to network order
            $currentIP = [System.Net.IPAddress]::new($currentBytes)
            $result += $currentIP.ToString()
        }

        # Return the string array
        Write-Output $result
    }
}
