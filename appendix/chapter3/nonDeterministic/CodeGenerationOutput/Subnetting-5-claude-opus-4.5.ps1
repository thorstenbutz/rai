function Get-SubnetHostAddress {
    <#
    .SYNOPSIS
        Calculates all usable host IP addresses within a given IPv4 subnet.

    .DESCRIPTION
        The Get-SubnetHostAddress function takes an IPv4 subnet address and CIDR prefix length,
        validates the input parameters, and returns an array of usable host IP addresses.
        
        By default, the function excludes the network address (first address) and broadcast
        address (last address) from the output, returning only addresses that can be assigned
        to hosts. Use the -IncludeNetwork switch to include both boundary addresses.
        
        The function performs strict validation to ensure:
        - The CIDR prefix length is within the valid range (0-32)
        - The subnet address is a valid IPv4 address
        - The subnet address falls exactly on the subnet boundary for the given prefix length

    .PARAMETER SubnetAddress
        The IPv4 network address of the subnet. Must be a valid IPv4 address that falls
        exactly on the subnet boundary for the specified CIDR prefix length.

    .PARAMETER CidrPrefixLength
        The CIDR prefix length (0-32) defining the subnet mask. Common values include:
        24 (/24 = 255.255.255.0 = 254 hosts)
        16 (/16 = 255.255.0.0 = 65534 hosts)
        8 (/8 = 255.0.0.0 = 16777214 hosts)

    .PARAMETER IncludeNetwork
        When specified, includes the network address (prepended) and broadcast address
        (appended) in the output array along with the host addresses.

    .EXAMPLE
        Get-SubnetHostAddress -SubnetAddress '192.168.1.0' -CidrPrefixLength 30

        Returns the two usable host addresses in a /30 subnet:
        192.168.1.1
        192.168.1.2

    .EXAMPLE
        $subnets = @(
            [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; CidrPrefixLength = 30 }
            [PSCustomObject]@{ SubnetAddress = '10.0.0.4'; CidrPrefixLength = 30 }
        )
        $subnets | Get-SubnetHostAddress

        Processes multiple subnets via pipeline using ValueFromPipelineByPropertyName:
        10.0.0.1
        10.0.0.2
        10.0.0.5
        10.0.0.6

    .EXAMPLE
        Get-SubnetHostAddress -SubnetAddress '172.16.0.0' -CidrPrefixLength 30 -IncludeNetwork

        Returns all four addresses including network and broadcast:
        172.16.0.0
        172.16.0.1
        172.16.0.2
        172.16.0.3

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
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        # Ensure it's an IPv4 address (not IPv6)
        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: '$SubnetAddress'"
        }

        # Convert IP address bytes to uint32 (network byte order is big-endian)
        $addressBytes = $parsedAddress.GetAddressBytes()
        # Shift each octet into position: octet[0] is most significant byte
        [uint32]$addressInt = (
            ([uint32]$addressBytes[0] -shl 24) -bor  # First octet shifted left 24 bits
            ([uint32]$addressBytes[1] -shl 16) -bor  # Second octet shifted left 16 bits
            ([uint32]$addressBytes[2] -shl 8) -bor   # Third octet shifted left 8 bits
            ([uint32]$addressBytes[3])               # Fourth octet in lowest 8 bits
        )

        # Calculate subnet mask as uint32
        # For prefix length N, mask has N ones followed by (32-N) zeros
        if ($CidrPrefixLength -eq 0) {
            [uint32]$subnetMask = [uint32]0  # /0 means no network bits, all host bits
        }
        else {
            # Create mask by shifting 32 ones left, then right-filling with zeros
            # MaxValue (0xFFFFFFFF) shifted left by (32 - prefix) gives us the mask
            [uint32]$maxUint32 = [uint32]4294967295  # 2^32 - 1 = 0xFFFFFFFF
            [uint32]$subnetMask = $maxUint32 -shl (32 - $CidrPrefixLength)  # Left-shift zeros into host portion
        }

        # Calculate network address by ANDing IP with subnet mask
        [uint32]$networkInt = $addressInt -band $subnetMask  # Bitwise AND zeros out host bits

        # Validate that provided address is exactly on subnet boundary
        if ($addressInt -ne $networkInt) {
            # Convert calculated network address back to dotted notation for error message
            $correctNetwork = @(
                ($networkInt -shr 24) -band [uint32]255,  # Extract first octet
                ($networkInt -shr 16) -band [uint32]255,  # Extract second octet
                ($networkInt -shr 8) -band [uint32]255,   # Extract third octet
                $networkInt -band [uint32]255             # Extract fourth octet
            ) -join '.'
            throw "Address '$SubnetAddress' is not on subnet boundary. For /$CidrPrefixLength, use network address: '$correctNetwork'"
        }

        # Calculate wildcard mask (inverse of subnet mask) and broadcast address
        [uint32]$wildcardMask = $subnetMask -bxor [uint32]4294967295  # XOR with all-ones inverts the mask
        [uint32]$broadcastInt = $networkInt -bor $wildcardMask        # OR with wildcard sets all host bits to 1

        # Calculate total address count in subnet: 2^(32 - prefix)
        [uint32]$totalAddresses = [uint32]1 -shl (32 - $CidrPrefixLength)  # 2^host_bits

        # Handle edge cases for /31 and /32 subnets per RFC 3021
        # /32 = single host (no network/broadcast concept)
        # /31 = point-to-point link (2 addresses, both usable per RFC 3021)
        if ($CidrPrefixLength -eq 32) {
            # Single address subnet - return the address itself
            return @($parsedAddress.ToString())
        }

        if ($CidrPrefixLength -eq 31) {
            # Point-to-point link per RFC 3021 - both addresses are usable
            $results = [System.Collections.Generic.List[string]]::new(2)
            for ([uint32]$i = $networkInt; $i -le $broadcastInt; $i++) {
                # Convert uint32 back to IP address bytes (big-endian)
                $ipBytes = [byte[]](
                    (($i -shr 24) -band [uint32]255),  # Extract first octet from bits 31-24
                    (($i -shr 16) -band [uint32]255),  # Extract second octet from bits 23-16
                    (($i -shr 8) -band [uint32]255),   # Extract third octet from bits 15-8
                    ($i -band [uint32]255)             # Extract fourth octet from bits 7-0
                )
                $ip = [System.Net.IPAddress]::new($ipBytes)
                $results.Add($ip.ToString())
            }
            return [string[]]$results.ToArray()
        }

        # Standard subnet: calculate host range excluding network and broadcast
        [uint32]$firstHostInt = $networkInt + [uint32]1   # First usable host is network + 1
        [uint32]$lastHostInt = $broadcastInt - [uint32]1  # Last usable host is broadcast - 1

        # Initialize results collection with appropriate capacity
        if ($IncludeNetwork) {
            $capacity = $totalAddresses  # All addresses including boundaries
        }
        else {
            $capacity = $totalAddresses - [uint32]2  # Exclude network and broadcast
        }
        $results = [System.Collections.Generic.List[string]]::new([int]$capacity)

        # Helper scriptblock to convert uint32 to IP string
        $convertToIpString = {
            param ([uint32]$ipInt)
            # Convert uint32 back to IP address bytes (big-endian order)
            $ipBytes = [byte[]](
                (($ipInt -shr 24) -band [uint32]255),  # Bits 31-24 = first octet
                (($ipInt -shr 16) -band [uint32]255),  # Bits 23-16 = second octet
                (($ipInt -shr 8) -band [uint32]255),   # Bits 15-8 = third octet
                ($ipInt -band [uint32]255)             # Bits 7-0 = fourth octet
            )
            return [System.Net.IPAddress]::new($ipBytes).ToString()
        }

        # Prepend network address if IncludeNetwork switch is set
        if ($IncludeNetwork) {
            $results.Add((& $convertToIpString -ipInt $networkInt))
        }

        # Enumerate all host addresses
        for ([uint32]$currentInt = $firstHostInt; $currentInt -le $lastHostInt; $currentInt++) {
            $results.Add((& $convertToIpString -ipInt $currentInt))
        }

        # Append broadcast address if IncludeNetwork switch is set
        if ($IncludeNetwork) {
            $results.Add((& $convertToIpString -ipInt $broadcastInt))
        }

        return [string[]]$results.ToArray()
    }
}
