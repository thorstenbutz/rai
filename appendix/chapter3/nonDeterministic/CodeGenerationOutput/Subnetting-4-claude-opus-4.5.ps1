function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
        Enumerates host IP addresses within an IPv4 subnet.

    .DESCRIPTION
        Calculates and returns all usable host IP addresses for a given IPv4 subnet
        specified by network address and CIDR prefix length. By default, excludes
        the network address and broadcast address. Use -IncludeNetwork to include
        boundary addresses in the output.

        The function performs strict validation to ensure:
        - The CIDR prefix is within valid range (0-32)
        - The IP address is a valid IPv4 address
        - The provided address aligns with the subnet boundary

        All calculations use unsigned 32-bit integer bitwise operations for accuracy.

    .PARAMETER SubnetAddress
        The network address of the IPv4 subnet in dotted-decimal notation.
        Must be a valid IPv4 address that falls on the subnet boundary for the
        given CIDR prefix length.

    .PARAMETER CidrPrefix
        The CIDR prefix length (0-32) indicating the number of network bits.
        Common values: 24 (/24 = 256 addresses), 16 (/16 = 65536 addresses).

    .PARAMETER IncludeNetwork
        When specified, includes the network address (first) and broadcast address
        (last) in the output array. By default, only usable host addresses are returned.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -CidrPrefix 30

        Returns the two usable host addresses in a /30 subnet:
        192.168.1.1
        192.168.1.2

    .EXAMPLE
        $subnets = @(
            [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; CidrPrefix = 30 }
            [PSCustomObject]@{ SubnetAddress = '10.0.0.4'; CidrPrefix = 30 }
        )
        $subnets | Get-IPv4SubnetHost

        Processes multiple subnets via pipeline using ValueFromPipelineByPropertyName.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '172.16.0.0' -CidrPrefix 29 -IncludeNetwork

        Returns all 8 addresses including network and broadcast:
        172.16.0.0   (network)
        172.16.0.1
        172.16.0.2
        172.16.0.3
        172.16.0.4
        172.16.0.5
        172.16.0.6
        172.16.0.7   (broadcast)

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
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefix,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        # Ensure it's IPv4, not IPv6
        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: '$SubnetAddress'"
        }

        # Convert IP address octets to 32-bit unsigned integer (network byte order is big-endian)
        $octets = $ipAddress.GetAddressBytes()
        # Shift each octet into position: first octet is most significant byte
        [uint32]$ipUint = ([uint32]$octets[0] -shl 24) -bor ([uint32]$octets[1] -shl 16) -bor ([uint32]$octets[2] -shl 8) -bor [uint32]$octets[3]

        # Calculate subnet mask as uint32: shift 1 left by (32 - prefix), subtract 1 for host bits, then invert
        if ($CidrPrefix -eq 0) {
            # /0 means no network bits, all host bits (mask = 0x00000000)
            [uint32]$subnetMask = [uint32]0
        }
        elseif ($CidrPrefix -eq 32) {
            # /32 means all network bits, no host bits (mask = 0xFFFFFFFF)
            [uint32]$subnetMask = [uint32]4294967295  # Decimal equivalent of 0xFFFFFFFF
        }
        else {
            # Create mask by calculating host portion and inverting: ~((1 << (32 - prefix)) - 1)
            [uint32]$hostBits = ([uint32]1 -shl (32 - $CidrPrefix)) - [uint32]1  # Host portion mask
            [uint32]$subnetMask = [uint32]4294967295 -bxor $hostBits  # Invert using XOR with all 1s
        }

        # Calculate network address by ANDing IP with subnet mask
        [uint32]$networkUint = $ipUint -band $subnetMask

        # Validate that provided address is on subnet boundary (network address)
        if ($networkUint -ne $ipUint) {
            # Convert calculated network address back to dotted notation for error message
            $expectedNetwork = [System.Net.IPAddress]::new([byte[]]@(
                [byte](($networkUint -shr 24) -band [uint32]255),
                [byte](($networkUint -shr 16) -band [uint32]255),
                [byte](($networkUint -shr 8) -band [uint32]255),
                [byte]($networkUint -band [uint32]255)
            ))
            throw "Address '$SubnetAddress' is not on subnet boundary for /$CidrPrefix. Expected network address: $($expectedNetwork.ToString())"
        }

        # Calculate host mask (inverse of subnet mask) for broadcast calculation
        [uint32]$hostMask = [uint32]4294967295 -bxor $subnetMask  # ~subnetMask via XOR

        # Calculate broadcast address by ORing network address with host mask
        [uint32]$broadcastUint = $networkUint -bor $hostMask

        # Determine output range based on -IncludeNetwork switch
        if ($IncludeNetwork) {
            # Include network and broadcast addresses
            [uint32]$startAddress = $networkUint
            [uint32]$endAddress = $broadcastUint
        }
        else {
            # Exclude network (first) and broadcast (last) addresses
            [uint32]$startAddress = $networkUint + [uint32]1      # First host = network + 1
            [uint32]$endAddress = $broadcastUint - [uint32]1      # Last host = broadcast - 1

            # Handle edge cases: /32 has no hosts, /31 has 2 hosts (RFC 3021 point-to-point)
            if ($CidrPrefix -eq 32) {
                # /32 is a single host address; without -IncludeNetwork, return empty
                return [string[]]@()
            }
            elseif ($CidrPrefix -eq 31) {
                # /31 point-to-point link (RFC 3021): both addresses are usable hosts
                [uint32]$startAddress = $networkUint
                [uint32]$endAddress = $broadcastUint
            }
            elseif ($startAddress -gt $endAddress) {
                # No usable hosts in range (shouldn't occur with valid input)
                return [string[]]@()
            }
        }

        # Build output array of IP address strings
        $results = [System.Collections.Generic.List[string]]::new()

        # Iterate through address range and convert each uint32 back to IP string
        for ([uint32]$current = $startAddress; $current -le $endAddress; $current++) {
            # Convert uint32 to byte array (big-endian / network byte order)
            $ipBytes = [byte[]]@(
                [byte](($current -shr 24) -band [uint32]255),  # Extract bits 31-24 (first octet)
                [byte](($current -shr 16) -band [uint32]255),  # Extract bits 23-16 (second octet)
                [byte](($current -shr 8) -band [uint32]255),   # Extract bits 15-8 (third octet)
                [byte]($current -band [uint32]255)             # Extract bits 7-0 (fourth octet)
            )

            # Create IPAddress object and add its string representation to results
            $ipObj = [System.Net.IPAddress]::new($ipBytes)
            $results.Add($ipObj.ToString())
        }

        # Return string array
        return [string[]]$results.ToArray()
    }
}
