function Get-SubnetHostAddress {
    <#
    .SYNOPSIS
        Calculates all usable host IP addresses within a given IPv4 subnet.

    .DESCRIPTION
        The Get-SubnetHostAddress function takes an IPv4 subnet address and CIDR prefix length,
        validates the input parameters, and returns an array of usable host IP addresses.
        
        The function performs comprehensive validation including:
        - CIDR prefix length must be between 0 and 32
        - Subnet address must be a valid IPv4 address
        - Subnet address must align with the network boundary for the given prefix
        
        By default, the function excludes network and broadcast addresses. Use the
        -IncludeNetwork switch to include these boundary addresses in the output.
        
        All bitwise operations use explicit [uint32] casting to ensure correct
        arithmetic behavior with IPv4 address octets.

    .PARAMETER SubnetAddress
        The IPv4 network address of the subnet in dotted-decimal notation (e.g., "192.168.1.0").
        This address must align with the network boundary defined by the CIDR prefix length.

    .PARAMETER CidrPrefixLength
        The CIDR prefix length (0-32) defining the subnet mask.
        Common values: 24 (/24 = 255.255.255.0), 16 (/16 = 255.255.0.0), 8 (/8 = 255.0.0.0).

    .PARAMETER IncludeNetwork
        When specified, includes the network address (first) and broadcast address (last)
        in the returned array of addresses.

    .EXAMPLE
        Get-SubnetHostAddress -SubnetAddress "192.168.1.0" -CidrPrefixLength 30

        Returns the two usable host addresses in a /30 subnet:
        192.168.1.1
        192.168.1.2

    .EXAMPLE
        $subnets = @(
            [PSCustomObject]@{ SubnetAddress = "10.0.0.0"; CidrPrefixLength = 30 }
            [PSCustomObject]@{ SubnetAddress = "172.16.0.0"; CidrPrefixLength = 30 }
        )
        $subnets | Get-SubnetHostAddress

        Processes multiple subnets via pipeline using ValueFromPipelineByPropertyName:
        10.0.0.1
        10.0.0.2
        172.16.0.1
        172.16.0.2

    .EXAMPLE
        Get-SubnetHostAddress -SubnetAddress "192.168.100.0" -CidrPrefixLength 29 -IncludeNetwork

        Returns all addresses including network and broadcast for a /29 subnet:
        192.168.100.0
        192.168.100.1
        192.168.100.2
        192.168.100.3
        192.168.100.4
        192.168.100.5
        192.168.100.6
        192.168.100.7

    .INPUTS
        System.String
            You can pipe objects with SubnetAddress property to this function.
        System.Int32
            You can pipe objects with CidrPrefixLength property to this function.

    .OUTPUTS
        System.String[]
            An array of IPv4 addresses as strings, formatted via [System.Net.IPAddress].ToString().

    .NOTES
        Author: PowerShell Subnet Calculator
        Version: 1.0.0
        Requires: PowerShell 5.1 or later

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
        [Parameter(
            Mandatory = $true,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = "IPv4 subnet address in dotted-decimal notation"
        )]
        [string]
        $SubnetAddress,

        [Parameter(
            Mandatory = $true,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = "CIDR prefix length (0-32)"
        )]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefixLength,

        [Parameter(
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = "Include network and broadcast addresses in output"
        )]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        # Ensure address is IPv4, not IPv6
        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: '$SubnetAddress'"
        }

        # Get address bytes and convert to uint32 (network byte order is big-endian)
        $addressBytes = $ipAddress.GetAddressBytes()
        
        # Convert 4 octets to a single uint32 value using bit shifts (big-endian to host order)
        [uint32]$ipUint32 = (
            ([uint32]$addressBytes[0] -shl 24) -bor    # First octet shifted to highest byte position
            ([uint32]$addressBytes[1] -shl 16) -bor    # Second octet shifted to second-highest byte
            ([uint32]$addressBytes[2] -shl 8) -bor     # Third octet shifted to second-lowest byte
            ([uint32]$addressBytes[3])                  # Fourth octet in lowest byte position
        )

        # Calculate subnet mask: left-shift 1s by (32 - prefix), subtract 1, then invert
        # For prefix 24: mask = 0xFFFFFF00 (255.255.255.0)
        if ($CidrPrefixLength -eq 0) {
            # Special case: /0 means no network bits, all host bits
            [uint32]$subnetMask = [uint32]0
        }
        elseif ($CidrPrefixLength -eq 32) {
            # Special case: /32 means all network bits, single host
            [uint32]$subnetMask = [uint32]4294967295    # 0xFFFFFFFF as decimal (2^32 - 1)
        }
        else {
            # Calculate mask: set top N bits to 1, remaining bits to 0
            # Shift 32-bit max left, then use two's complement behavior via subtraction
            [uint32]$hostBits = [uint32]32 - [uint32]$CidrPrefixLength
            [uint32]$wildcardMask = ([uint32]1 -shl $hostBits) - [uint32]1    # Inverse mask: 2^hostBits - 1
            [uint32]$subnetMask = [uint32]4294967295 - $wildcardMask          # Subnet mask via subtraction from 0xFFFFFFFF
        }

        # Calculate network address by ANDing IP with subnet mask
        [uint32]$networkUint32 = $ipUint32 -band $subnetMask    # Zero out host bits to get network address

        # Validate that provided address matches the subnet boundary
        if ($ipUint32 -ne $networkUint32) {
            # Convert calculated network address back to dotted-decimal for error message
            $expectedBytes = [byte[]](
                [byte](($networkUint32 -shr 24) -band [uint32]255),    # Extract highest byte
                [byte](($networkUint32 -shr 16) -band [uint32]255),    # Extract second-highest byte
                [byte](($networkUint32 -shr 8) -band [uint32]255),     # Extract second-lowest byte
                [byte]($networkUint32 -band [uint32]255)               # Extract lowest byte
            )
            $expectedNetwork = ([System.Net.IPAddress]::new($expectedBytes)).ToString()
            throw "Address '$SubnetAddress' does not match subnet boundary for /$CidrPrefixLength. Expected network address: '$expectedNetwork'"
        }

        # Calculate wildcard mask (inverse of subnet mask) for determining broadcast
        [uint32]$wildcardMask = [uint32]4294967295 - $subnetMask    # Invert mask: hostBits become 1s

        # Calculate broadcast address by ORing network with wildcard mask
        [uint32]$broadcastUint32 = $networkUint32 -bor $wildcardMask    # Set all host bits to 1

        # Determine address range based on IncludeNetwork switch
        if ($IncludeNetwork) {
            # Include network (first) and broadcast (last) addresses
            [uint32]$startAddress = $networkUint32
            [uint32]$endAddress = $broadcastUint32
        }
        else {
            # Hosts only: exclude network and broadcast addresses
            # Handle edge cases for /31 and /32 subnets per RFC 3021
            if ($CidrPrefixLength -ge 31) {
                # /31: Point-to-point link, both addresses are usable (RFC 3021)
                # /32: Single host address
                [uint32]$startAddress = $networkUint32
                [uint32]$endAddress = $broadcastUint32
            }
            else {
                # Standard subnets: first usable = network + 1, last usable = broadcast - 1
                [uint32]$startAddress = $networkUint32 + [uint32]1      # Skip network address
                [uint32]$endAddress = $broadcastUint32 - [uint32]1      # Skip broadcast address
            }
        }

        # Build result array of IP address strings
        $result = [System.Collections.Generic.List[string]]::new()

        # Iterate through address range and convert each to dotted-decimal string
        for ([uint32]$currentUint32 = $startAddress; $currentUint32 -le $endAddress; $currentUint32++) {
            # Convert uint32 back to 4 bytes (big-endian / network byte order)
            $currentBytes = [byte[]](
                [byte](($currentUint32 -shr 24) -band [uint32]255),    # Extract bits 31-24 (first octet)
                [byte](($currentUint32 -shr 16) -band [uint32]255),    # Extract bits 23-16 (second octet)
                [byte](($currentUint32 -shr 8) -band [uint32]255),     # Extract bits 15-8 (third octet)
                [byte]($currentUint32 -band [uint32]255)               # Extract bits 7-0 (fourth octet)
            )

            # Create IPAddress object and convert to string via ToString()
            $currentIp = [System.Net.IPAddress]::new($currentBytes)
            $result.Add($currentIp.ToString())
        }

        # Return string array
        return [string[]]$result
    }
}
