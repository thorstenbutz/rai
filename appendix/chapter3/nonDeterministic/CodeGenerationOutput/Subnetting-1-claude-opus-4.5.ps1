function Get-SubnetHostAddress {
    <#
    .SYNOPSIS
        Calculates all usable host IP addresses within a given IPv4 subnet.

    .DESCRIPTION
        The Get-SubnetHostAddress function takes an IPv4 subnet address and CIDR prefix
        length, validates the inputs, and returns an array of all usable host addresses
        within that subnet. By default, the network address and broadcast address are
        excluded from the output. Use the -IncludeNetwork switch to include these
        boundary addresses.

        The function performs strict validation to ensure:
        - The IP address is a valid IPv4 address
        - The CIDR prefix is within the valid range (0-32)
        - The provided IP address falls exactly on the subnet boundary

        All subnet calculations use unsigned 32-bit integer bitwise operations for
        accuracy and performance.

    .PARAMETER SubnetAddress
        The IPv4 network address of the subnet in dotted-decimal notation.
        This must be the actual network address (subnet boundary), not an arbitrary
        host address within the subnet.

    .PARAMETER PrefixLength
        The CIDR prefix length (subnet mask length) as an integer from 0 to 32.
        Common values include 24 (/24 = 255.255.255.0), 16 (/16 = 255.255.0.0),
        and 8 (/8 = 255.0.0.0).

    .PARAMETER IncludeNetwork
        When specified, includes the network address (first address) and broadcast
        address (last address) in the output. The network address is prepended and
        the broadcast address is appended to the host list.

    .EXAMPLE
        Get-SubnetHostAddress -SubnetAddress '192.168.1.0' -PrefixLength 30

        Returns the two usable host addresses in a /30 subnet:
        192.168.1.1
        192.168.1.2

    .EXAMPLE
        $subnets = @(
            [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 }
            [PSCustomObject]@{ SubnetAddress = '10.0.0.4'; PrefixLength = 30 }
        )
        $subnets | Get-SubnetHostAddress

        Processes multiple subnets via pipeline using ValueFromPipelineByPropertyName,
        returning all usable hosts from both /30 subnets.

    .EXAMPLE
        Get-SubnetHostAddress -SubnetAddress '172.16.0.0' -PrefixLength 29 -IncludeNetwork

        Returns all addresses including network and broadcast:
        172.16.0.0   (network address)
        172.16.0.1
        172.16.0.2
        172.16.0.3
        172.16.0.4
        172.16.0.5
        172.16.0.6
        172.16.0.7   (broadcast address)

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
        [Parameter(
            Mandatory = $true,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = 'IPv4 subnet address in dotted-decimal notation'
        )]
        [string]
        $SubnetAddress,

        [Parameter(
            Mandatory = $true,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = 'CIDR prefix length (0-32)'
        )]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = 'Include network and broadcast addresses in output'
        )]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate and parse the IPv4 address
        $ipAddress = $null
        $isValidIp = [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)

        if (-not $isValidIp) {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: '$SubnetAddress'"
        }

        # Convert IP address bytes to unsigned 32-bit integer (network byte order is big-endian)
        $ipBytes = $ipAddress.GetAddressBytes()
        # Combine 4 octets into single uint32: (octet0 << 24) | (octet1 << 16) | (octet2 << 8) | octet3
        [uint32]$ipUint = (
            ([uint32]$ipBytes[0] -shl 24) -bor  # First octet shifted to highest byte position
            ([uint32]$ipBytes[1] -shl 16) -bor  # Second octet shifted to second-highest position
            ([uint32]$ipBytes[2] -shl 8) -bor   # Third octet shifted to third position
            ([uint32]$ipBytes[3])               # Fourth octet in lowest byte position
        )

        # Calculate subnet mask as uint32 from prefix length
        # For prefix N, mask has N leading 1-bits followed by (32-N) trailing 0-bits
        if ($PrefixLength -eq 0) {
            [uint32]$subnetMask = [uint32]0  # /0 means no network bits, all host bits
        }
        else {
            # Left-shift 1 by (32 - prefix) positions, subtract 1 to get host bits, then invert
            # Example: /24 -> shift 8 -> 0x100 -> minus 1 -> 0xFF -> full uint32 minus 0xFF -> 0xFFFFFF00
            [uint32]$hostBits = ([uint32]1 -shl (32 - $PrefixLength)) - [uint32]1  # Calculate host portion mask
            [uint32]$subnetMask = [uint32]4294967295 - $hostBits  # 4294967295 = 0xFFFFFFFF as decimal; invert host bits to get network mask
        }

        # Calculate network address by ANDing IP with subnet mask (zeros out host portion)
        [uint32]$networkUint = $ipUint -band $subnetMask  # Bitwise AND clears host bits, keeps network bits

        # Validate that provided address is on subnet boundary (equals calculated network address)
        if ($ipUint -ne $networkUint) {
            # Convert calculated network address back to dotted-decimal for error message
            $expectedBytes = [byte[]](
                (($networkUint -shr 24) -band [uint32]255),  # Extract first octet
                (($networkUint -shr 16) -band [uint32]255),  # Extract second octet
                (($networkUint -shr 8) -band [uint32]255),   # Extract third octet
                ($networkUint -band [uint32]255)             # Extract fourth octet
            )
            $expectedNetwork = ([System.Net.IPAddress]::new($expectedBytes)).ToString()
            throw "Address '$SubnetAddress' is not on subnet boundary. Expected network address: '$expectedNetwork'"
        }

        # Calculate wildcard mask (inverse of subnet mask) - represents host portion
        [uint32]$wildcardMask = [uint32]4294967295 - $subnetMask  # 4294967295 = 0xFFFFFFFF; wildcard is bitwise inverse of subnet mask

        # Calculate broadcast address by ORing network address with wildcard mask (sets all host bits to 1)
        [uint32]$broadcastUint = $networkUint -bor $wildcardMask  # Bitwise OR sets all host bits to 1

        # Initialize result collection
        $results = [System.Collections.Generic.List[string]]::new()

        # Determine address range based on IncludeNetwork switch
        if ($IncludeNetwork) {
            [uint32]$firstAddress = $networkUint      # Start with network address
            [uint32]$lastAddress = $broadcastUint     # End with broadcast address
        }
        else {
            [uint32]$firstAddress = $networkUint + [uint32]1      # First usable host (network + 1)
            [uint32]$lastAddress = $broadcastUint - [uint32]1     # Last usable host (broadcast - 1)
        }

        # Handle edge cases for /31 and /32 subnets per RFC 3021
        if ($PrefixLength -eq 32) {
            # /32 is a single host, no network/broadcast distinction
            $results.Add($ipAddress.ToString())
        }
        elseif ($PrefixLength -eq 31) {
            # /31 point-to-point link per RFC 3021 - both addresses are usable
            if ($IncludeNetwork) {
                # With switch, return both addresses
                for ([uint32]$current = $networkUint; $current -le $broadcastUint; $current++) {
                    $currentBytes = [byte[]](
                        (($current -shr 24) -band [uint32]255),  # Extract first octet from uint32
                        (($current -shr 16) -band [uint32]255),  # Extract second octet
                        (($current -shr 8) -band [uint32]255),   # Extract third octet
                        ($current -band [uint32]255)             # Extract fourth octet
                    )
                    $currentIp = [System.Net.IPAddress]::new($currentBytes)
                    $results.Add($currentIp.ToString())
                }
            }
            else {
                # Without switch, still return both as they are both usable hosts in /31
                for ([uint32]$current = $networkUint; $current -le $broadcastUint; $current++) {
                    $currentBytes = [byte[]](
                        (($current -shr 24) -band [uint32]255),
                        (($current -shr 16) -band [uint32]255),
                        (($current -shr 8) -band [uint32]255),
                        ($current -band [uint32]255)
                    )
                    $currentIp = [System.Net.IPAddress]::new($currentBytes)
                    $results.Add($currentIp.ToString())
                }
            }
        }
        elseif ($PrefixLength -lt 31 -and $firstAddress -le $lastAddress) {
            # Standard subnet with network and broadcast addresses
            # Iterate through address range and convert each uint32 back to IP string
            for ([uint32]$current = $firstAddress; $current -le $lastAddress; $current++) {
                # Convert uint32 back to 4 bytes (big-endian / network byte order)
                $currentBytes = [byte[]](
                    (($current -shr 24) -band [uint32]255),  # Right-shift 24, mask to get first octet
                    (($current -shr 16) -band [uint32]255),  # Right-shift 16, mask to get second octet
                    (($current -shr 8) -band [uint32]255),   # Right-shift 8, mask to get third octet
                    ($current -band [uint32]255)             # Mask lowest byte to get fourth octet
                )
                # Create IPAddress object and get string representation
                $currentIp = [System.Net.IPAddress]::new($currentBytes)
                $results.Add($currentIp.ToString())
            }
        }

        # Return string array via IPAddress.ToString() as required
        return [string[]]$results.ToArray()
    }
}
