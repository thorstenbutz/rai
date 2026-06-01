function Get-SubnetHost {
    <#
    .SYNOPSIS
        Enumerates all usable host IP addresses within a given IPv4 subnet.

    .DESCRIPTION
        The Get-SubnetHost function calculates and returns all usable host IP addresses
        for a specified IPv4 subnet based on the network address and CIDR prefix length.
        
        By default, the function excludes the network address and broadcast address,
        returning only valid host addresses. Use the -IncludeNetwork switch to include
        the network and broadcast addresses in the output.
        
        The function performs strict validation to ensure:
        - The CIDR prefix length is within the valid range (0-32)
        - The IP address is a valid IPv4 address
        - The provided address correctly represents the subnet boundary (network address)
        
        All IP addresses are returned as strings via [System.Net.IPAddress].ToString().

    .PARAMETER SubnetAddress
        The IPv4 network address of the subnet. This must be the actual network address
        (subnet boundary), not an arbitrary host address within the subnet.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32) representing the subnet mask. Common values include:
        24 = 255.255.255.0 (254 hosts), 16 = 255.255.0.0 (65534 hosts).

    .PARAMETER IncludeNetwork
        When specified, prepends the network address and appends the broadcast address
        to the output array. Without this switch, only usable host addresses are returned.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

        Returns the two usable host addresses in a /30 subnet:
        192.168.1.1
        192.168.1.2

    .EXAMPLE
        $subnets = @(
            [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 }
            [PSCustomObject]@{ SubnetAddress = '172.16.0.0'; PrefixLength = 30 }
        )
        $subnets | Get-SubnetHost

        Processes multiple subnets via pipeline using ValueFromPipelineByPropertyName:
        10.0.0.1
        10.0.0.2
        172.16.0.1
        172.16.0.2

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '192.168.100.0' -PrefixLength 29 -IncludeNetwork

        Returns all addresses including network and broadcast:
        192.168.100.0   (network address)
        192.168.100.1
        192.168.100.2
        192.168.100.3
        192.168.100.4
        192.168.100.5
        192.168.100.6
        192.168.100.7   (broadcast address)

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
        [Parameter(Mandatory = $true,
                   ValueFromPipelineByPropertyName = $true,
                   HelpMessage = 'IPv4 subnet network address (e.g., 192.168.1.0)')]
        [ValidateNotNullOrEmpty()]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true,
                   ValueFromPipelineByPropertyName = $true,
                   HelpMessage = 'CIDR prefix length (0-32)')]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate CIDR prefix length range (redundant with ValidateRange but explicit for clarity)
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "Invalid CIDR prefix length '$PrefixLength'. Must be between 0 and 32."
        }

        # Parse and validate IPv4 address format
        $parsedIpAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIpAddress)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'."
        }

        # Ensure the address is IPv4, not IPv6
        if ($parsedIpAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not a valid IPv4 address."
        }

        # Convert IPv4 address bytes to a 32-bit unsigned integer (network byte order is big-endian)
        $ipBytes = $parsedIpAddress.GetAddressBytes()
        # Shift each octet into position: octet[0] is most significant byte
        [uint32]$ipUint32 = ([uint32]$ipBytes[0] -shl 24) -bor `
                            ([uint32]$ipBytes[1] -shl 16) -bor `
                            ([uint32]$ipBytes[2] -shl 8) -bor `
                            ([uint32]$ipBytes[3])

        # Calculate subnet mask as uint32: left-shift 1s into high-order bits based on prefix length
        if ($PrefixLength -eq 0) {
            [uint32]$subnetMask = [uint32]0  # /0 = no network bits, all host bits
        }
        else {
            # Create mask by shifting all 1s left, then inverting the host portion
            # Example: /24 -> 0xFFFFFF00 (255.255.255.0)
            [uint32]$subnetMask = [uint32]::MaxValue -shl (32 - $PrefixLength)  # Shift 1s left by host bit count
        }

        # Calculate the network address by ANDing IP with subnet mask
        [uint32]$networkUint32 = $ipUint32 -band $subnetMask  # Bitwise AND zeros out host bits

        # Validate that the provided address is actually the network address (subnet boundary)
        if ($ipUint32 -ne $networkUint32) {
            # Convert calculated network address back to dotted-decimal for error message
            $expectedNetworkBytes = [byte[]]@(
                ($networkUint32 -shr 24) -band [uint32]255,  # Extract most significant byte
                ($networkUint32 -shr 16) -band [uint32]255,
                ($networkUint32 -shr 8) -band [uint32]255,
                $networkUint32 -band [uint32]255             # Extract least significant byte
            )
            $expectedNetwork = ([System.Net.IPAddress]$expectedNetworkBytes).ToString()
            throw "Address '$SubnetAddress' is not the network address for /$PrefixLength. Expected network address: '$expectedNetwork'."
        }

        # Calculate wildcard mask (inverse of subnet mask) to determine host range
        [uint32]$wildcardMask = [uint32]::MaxValue -bxor $subnetMask  # XOR with all 1s inverts the mask

        # Calculate broadcast address: network address OR wildcard mask (all host bits set to 1)
        [uint32]$broadcastUint32 = $networkUint32 -bor $wildcardMask  # Bitwise OR sets all host bits

        # Helper script block to convert uint32 to IP address string
        $ConvertToIpString = {
            param ([uint32]$Address)
            # Extract each octet by shifting and masking
            $octet1 = ($Address -shr 24) -band [uint32]255  # Bits 31-24
            $octet2 = ($Address -shr 16) -band [uint32]255  # Bits 23-16
            $octet3 = ($Address -shr 8) -band [uint32]255   # Bits 15-8
            $octet4 = $Address -band [uint32]255            # Bits 7-0
            $bytes = [byte[]]@($octet1, $octet2, $octet3, $octet4)
            return ([System.Net.IPAddress]$bytes).ToString()
        }

        # Initialize output collection
        $outputAddresses = [System.Collections.Generic.List[string]]::new()

        # Handle edge cases for /32 and /31 subnets per RFC 3021
        if ($PrefixLength -eq 32) {
            # /32 is a single host address - network and host are the same
            if ($IncludeNetwork) {
                $outputAddresses.Add((& $ConvertToIpString -Address $networkUint32))
            }
            # No usable hosts in /32 without -IncludeNetwork (it's both network and broadcast)
        }
        elseif ($PrefixLength -eq 31) {
            # /31 point-to-point link per RFC 3021 - two addresses, no traditional network/broadcast
            if ($IncludeNetwork) {
                $outputAddresses.Add((& $ConvertToIpString -Address $networkUint32))
            }
            # Both addresses are usable hosts in a /31
            $outputAddresses.Add((& $ConvertToIpString -Address $networkUint32))
            $outputAddresses.Add((& $ConvertToIpString -Address $broadcastUint32))
            if ($IncludeNetwork) {
                # Remove duplicates since we already added them as hosts
                $outputAddresses.Clear()
                $outputAddresses.Add((& $ConvertToIpString -Address $networkUint32))
                $outputAddresses.Add((& $ConvertToIpString -Address $broadcastUint32))
            }
            else {
                # /31 without IncludeNetwork: return both addresses as hosts
                $outputAddresses.Clear()
                $outputAddresses.Add((& $ConvertToIpString -Address $networkUint32))
                $outputAddresses.Add((& $ConvertToIpString -Address $broadcastUint32))
            }
        }
        else {
            # Standard subnet with network, hosts, and broadcast

            # Prepend network address if switch is specified
            if ($IncludeNetwork) {
                $outputAddresses.Add((& $ConvertToIpString -Address $networkUint32))
            }

            # Calculate first and last usable host addresses
            [uint32]$firstHostUint32 = $networkUint32 + [uint32]1      # Network + 1 = first host
            [uint32]$lastHostUint32 = $broadcastUint32 - [uint32]1    # Broadcast - 1 = last host

            # Enumerate all usable host addresses
            for ([uint32]$currentIp = $firstHostUint32; $currentIp -le $lastHostUint32; $currentIp++) {
                $outputAddresses.Add((& $ConvertToIpString -Address $currentIp))
            }

            # Append broadcast address if switch is specified
            if ($IncludeNetwork) {
                $outputAddresses.Add((& $ConvertToIpString -Address $broadcastUint32))
            }
        }

        # Return the string array of IP addresses
        return [string[]]$outputAddresses.ToArray()
    }
}
