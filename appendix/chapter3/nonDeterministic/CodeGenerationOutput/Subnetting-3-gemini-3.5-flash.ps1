<#
.SYNOPSIS
    Generates host IP addresses for a given IPv4 subnet.

.DESCRIPTION
    The Get-SubnetHost cmdlet calculates and returns the list of valid host IP addresses
    for a specified IPv4 subnet address and CIDR prefix length. It validates that the
    inputs are correct, that the IP address is a valid IPv4 address, and that it matches
    the subnet boundary for the specified CIDR prefix. It can optionally prepend the
    network address and append the broadcast address to the output array.

.PARAMETER IPAddress
    A string representing the IPv4 subnet address. This address must match the subnet boundary
    for the specified CIDR prefix length (e.g., 192.168.1.0 for a /24 network).

.PARAMETER PrefixLength
    An integer representing the CIDR prefix length (0-32).

.PARAMETER IncludeNetwork
    A switch parameter that, when specified, prepends the network address and appends the
    broadcast address to the output list of host IP addresses.

.EXAMPLE
    Get-SubnetHost -IPAddress '192.168.1.0' -PrefixLength 29
    
    Description:
    This example retrieves the list of valid host IP addresses for the 192.168.1.0/29 subnet.
    It returns six host IP addresses (192.168.1.1 through 192.168.1.6), excluding the network (192.168.1.0)
    and broadcast (192.168.1.7) addresses.

.EXAMPLE
    [PSCustomObject]@{ IPAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHost
    
    Description:
    This example demonstrates how parameters can be bound from pipeline input by property name.
    It takes an object containing 'IPAddress' and 'PrefixLength' properties, and returns
    the host IP addresses (10.0.0.1 and 10.0.0.2).

.EXAMPLE
    Get-SubnetHost -IPAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork
    
    Description:
    This example uses the -IncludeNetwork switch to include the subnet boundary addresses.
    It prepends the network address '172.16.0.0' and appends the broadcast address '172.16.0.3'
    to the host IP list, returning a total of 4 IP addresses.

.INPUTS
    System.String, System.Int32

.OUTPUTS
    System.String[]

.LINK
    https://datatracker.ietf.org/doc/html/rfc950

.LINK
    https://datatracker.ietf.org/doc/html/rfc1878

.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('SubnetAddress', 'Subnet', 'IP')]
        [string]$IPAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('CIDR', 'Prefix')]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        # Define threshold to protect against out-of-memory errors on massive ranges (e.g., /0 to /11)
        # Class B (65,534 hosts) or slightly larger runs fine, but larger ranges are blocked.
        $MaxPermittedRangePrefix = 12
    }

    process {
        # 1. Validate CIDR prefix length range explicitly
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw [System.ArgumentOutOfRangeException]::new("PrefixLength", $PrefixLength, "CIDR prefix length must be between 0 and 32.")
        }

        # Prevent high memory consumption on extremely large subnets
        if ($PrefixLength -lt $MaxPermittedRangePrefix) {
            throw [System.InvalidOperationException]::new("Generating host IP addresses for subnets larger than /$MaxPermittedRangePrefix (e.g., /$PrefixLength) is blocked to prevent out-of-memory errors (contains over 1 million hosts).")
        }

        # 2. Validate IPv4 address format strictly
        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($IPAddress, [ref]$parsedAddress) -or 
            $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or 
            $IPAddress -notmatch '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$') {
            throw [System.ArgumentException]::new("The IP address '$IPAddress' is not in a valid IPv4 format.")
        }

        # 3. Convert IP address string to big-endian uint32
        $ipBytes = $parsedAddress.GetAddressBytes()
        if ([BitConverter]::IsLittleEndian) {
            [Array]::Reverse($ipBytes) # Ensure big-endian ordering for natural bitwise operations
        }
        $ipUint = [BitConverter]::ToUInt32($ipBytes, 0)

        # 4. Calculate subnet mask as uint32 (no bare hex, no -bnot 0)
        # We use decimal 4294967295 to represent a full 32-bit mask (255.255.255.255)
        if ($PrefixLength -eq 0) {
            $maskUint = [uint32]0 # Mask is all zeros for /0 prefix
        } else {
            # Shift left by (32 - $PrefixLength) to set the leading subnet bits, casting all operands to uint32
            $maskUint = [uint32]([uint32]4294967295 -shl [uint32](32 - $PrefixLength))
        }

        # 5. Calculate network boundary address
        # Perform bitwise AND to extract the network address from the IP address
        $networkUint = [uint32]([uint32]$ipUint -band [uint32]$maskUint)

        # Validate that the provided IP address matches the calculated subnet boundary
        if ($networkUint -ne [uint32]$ipUint) {
            $netBytes = [BitConverter]::GetBytes([uint32]$networkUint)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($netBytes)
            }
            $expectedNetwork = ([System.Net.IPAddress]::new($netBytes)).ToString()
            throw [System.ArgumentException]::new("The IP address '$IPAddress' is not a valid subnet boundary for a /$PrefixLength prefix. The expected network boundary address is '$expectedNetwork'.")
        }

        # 6. Calculate broadcast address (no bare hex, no -bnot 0)
        # Invert the subnet mask using bitwise XOR with 4294967295 (replaces -bnot)
        $invertedMask = [uint32]([uint32]4294967295 -bxor [uint32]$maskUint)
        # Perform bitwise OR with network address to get the broadcast address
        $broadcastUint = [uint32]([uint32]$networkUint -bor [uint32]$invertedMask)

        # 7. Generate array list for the final IP address strings
        $hosts = [System.Collections.Generic.List[string]]::new()

        # Prepend network address if the IncludeNetwork switch is specified
        if ($IncludeNetwork) {
            $netBytes = [BitConverter]::GetBytes([uint32]$networkUint)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($netBytes)
            }
            $hosts.Add(([System.Net.IPAddress]::new($netBytes)).ToString())
        }

        # Standard subnets below /31 contain hosts between the network and broadcast addresses
        if ($PrefixLength -lt 31) {
            # First host IP address is (Network Address + 1)
            $startUint = [uint32]([uint32]$networkUint + [uint32]1)
            # Last host IP address is (Broadcast Address - 1)
            $endUint = [uint32]([uint32]$broadcastUint - [uint32]1)

            for ($i = $startUint; $i -le $endUint; $i++) {
                $hostBytes = [BitConverter]::GetBytes([uint32]$i)
                if ([BitConverter]::IsLittleEndian) {
                    [Array]::Reverse($hostBytes)
                }
                $hosts.Add(([System.Net.IPAddress]::new($hostBytes)).ToString())
            }
        }

        # Append broadcast address if the IncludeNetwork switch is specified
        if ($IncludeNetwork) {
            # For a /32, network and broadcast are identical. Only add once or add both as requested.
            # To strictly follow "prepend network address, append broadcast address", we add it.
            $bcastBytes = [BitConverter]::GetBytes([uint32]$broadcastUint)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bcastBytes)
            }
            $hosts.Add(([System.Net.IPAddress]::new($bcastBytes)).ToString())
        }

        # Output the host list as a [string[]]
        Write-Output $hosts.ToArray()
    }
}
