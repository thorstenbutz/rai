function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates all usable host IP addresses within an IPv4 subnet.

    .DESCRIPTION
        Get-SubnetHost calculates and returns all valid host addresses for a given
        IPv4 subnet defined by a network address and CIDR prefix length. By default,
        the function excludes the network and broadcast addresses, returning only
        usable host addresses. Use the -IncludeBoundaries switch to include the
        network address (first) and broadcast address (last) in the output.

        The function performs validation to ensure:
        - The CIDR prefix is within the valid range (0-32)
        - The subnet address is a valid IPv4 address
        - The subnet address matches the network boundary for the given CIDR

        All subnet calculations use bitwise operations on 32-bit unsigned integers
        for accurate IPv4 address manipulation.

    .PARAMETER SubnetAddress
        The IPv4 network address of the subnet (e.g., "192.168.1.0").
        Must be a valid IPv4 address that aligns with the subnet boundary
        defined by the CIDR prefix length.

    .PARAMETER CidrPrefix
        The CIDR prefix length (0-32) that defines the subnet mask.
        For example, 24 represents a /24 subnet (255.255.255.0).

    .PARAMETER IncludeBoundaries
        When specified, includes the network address as the first element and
        the broadcast address as the last element in the returned array.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '192.168.1.0' -CidrPrefix 29

        Returns the 6 usable host addresses in the 192.168.1.0/29 subnet:
        192.168.1.1, 192.168.1.2, 192.168.1.3, 192.168.1.4, 192.168.1.5, 192.168.1.6

    .EXAMPLE
        [PSCustomObject]@{SubnetAddress='10.0.0.0'; CidrPrefix=30},
        [PSCustomObject]@{SubnetAddress='10.0.0.4'; CidrPrefix=30} |
        Get-SubnetHost

        Processes multiple subnets from pipeline input using property names.
        Each /30 subnet returns 2 usable host addresses.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '172.16.0.0' -CidrPrefix 24 -IncludeBoundaries

        Returns all 256 addresses in the 172.16.0.0/24 subnet, including
        the network address (172.16.0.0) as the first element and the
        broadcast address (172.16.0.255) as the last element.

    .LINK
        https://tools.ietf.org/html/rfc950

    .LINK
        https://tools.ietf.org/html/rfc1878

    .LINK
        https://tools.ietf.org/html/rfc4632

    .OUTPUTS
        System.String[]
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$CidrPrefix,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeBoundaries
    )

    process {
        # Validate IPv4 address format
        $ipObject = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObject)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        # Ensure address family is IPv4
        if ($ipObject.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: $SubnetAddress"
        }

        # Convert IP address to uint32 (network byte order requires reversal)
        $ipBytes = $ipObject.GetAddressBytes()
        [Array]::Reverse($ipBytes)
        $subnetUint32 = [System.BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate subnet mask from CIDR prefix using left shift
        # For CIDR /24: shift 1 left by (32-24)=8 positions, subtract 1, then invert
        $hostBits = [uint32](32 - $CidrPrefix)
        if ($hostBits -eq 32) {
            # Special case: /0 means no mask (all bits are host bits)
            $subnetMask = [uint32]0
        }
        else {
            # Create mask: shift to get host bits, subtract 1, XOR with max uint32 to invert
            $subnetMask = ([uint32]1 -shl $hostBits) - [uint32]1
            $subnetMask = $subnetMask -bxor [uint32]::MaxValue
        }

        # Validate subnet boundary: subnet address AND mask must equal subnet address
        $networkAddress = $subnetUint32 -band $subnetMask
        if ($networkAddress -ne $subnetUint32) {
            throw "Subnet address $SubnetAddress does not match network boundary for /$CidrPrefix"
        }

        # Calculate broadcast address: network address OR inverted mask
        $invertedMask = $subnetMask -bxor [uint32]::MaxValue
        $broadcastAddress = $networkAddress -bor $invertedMask

        # Determine range based on IncludeBoundaries switch
        if ($IncludeBoundaries) {
            $startAddress = $networkAddress
            $endAddress = $broadcastAddress
        }
        else {
            # Exclude network and broadcast addresses
            $startAddress = $networkAddress + [uint32]1
            $endAddress = $broadcastAddress - [uint32]1
        }

        # Generate array of host addresses
        $hosts = for ($current = $startAddress; $current -le $endAddress; $current++) {
            # Convert uint32 back to IPv4 address string
            $currentBytes = [System.BitConverter]::GetBytes($current)
            [Array]::Reverse($currentBytes)
            ([System.Net.IPAddress]$currentBytes).ToString()
        }

        # Return as string array
        , [string[]]$hosts
    }
}
