<#
.SYNOPSIS
    Retrieves IPv4 host addresses within a given subnet boundary.

.DESCRIPTION
    The Get-SubnetHost cmdlet calculates and returns the valid assignable host IP addresses for a specified IPv4 subnet address and CIDR prefix length.
    It excludes the network and broadcast addresses by default. With the -IncludeNetwork switch (aliased as -IncludeBoundaries), the network and broadcast addresses are included in the output.
    All inputs are validated to ensure they form a valid subnet boundary, and bitwise operations are used for performance and accuracy.

.PARAMETER IPAddress
    The IPv4 subnet network address. Must represent the exact network boundary for the given prefix length.

.PARAMETER PrefixLength
    The CIDR prefix length (0 to 32).

.PARAMETER IncludeNetwork
    A switch to prepend the network address and append the broadcast address to the output list.
    Alias: IncludeBoundaries.

.EXAMPLE
    Get-SubnetHost -IPAddress "192.168.1.0" -PrefixLength 29
    
    This example retrieves all assignable host IP addresses in the 192.168.1.0/29 subnet.
    Output:
    192.168.1.1
    192.168.1.2
    192.168.1.3
    192.168.1.4
    192.168.1.5
    192.168.1.6

.EXAMPLE
    [PSCustomObject]@{ IPAddress = "10.0.0.0"; PrefixLength = 30 } | Get-SubnetHost
    
    This example demonstrates pipeline input by property name, returning the two assignable hosts for 10.0.0.0/30.
    Output:
    10.0.0.1
    10.0.0.2

.EXAMPLE
    Get-SubnetHost -IPAddress "172.16.0.0" -PrefixLength 30 -IncludeBoundaries
    
    This example uses the -IncludeBoundaries alias to prepend the network address and append the broadcast address.
    Output:
    172.16.0.0
    172.16.0.1
    172.16.0.2
    172.16.0.3

.LINK
    https://tools.ietf.org/html/rfc950

.LINK
    https://tools.ietf.org/html/rfc1878

.LINK
    https://tools.ietf.org/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [string]
        $IPAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, Position = 1)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('IncludeBoundaries')]
        [switch]
        $IncludeNetwork
    )

    Begin {
        # Initialization block
    }

    Process {
        # Validate that IPAddress parameter matches standard IPv4 dotted-quad format
        if ($IPAddress -notmatch '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$') {
            throw [System.ArgumentException]::new("The provided IP address '$IPAddress' is not in a valid 4-octet IPv4 format.")
        }

        # Attempt to parse IP address to a System.Net.IPAddress object
        [System.Net.IPAddress]$parsedIp = $null
        if (-not [System.Net.IPAddress]::TryParse($IPAddress, [ref]$parsedIp) -or $parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw [System.ArgumentException]::new("The IP address '$IPAddress' is not a valid IPv4 address.")
        }

        # Extract address bytes
        $bytes = $parsedIp.GetAddressBytes()
        if ([System.BitConverter]::IsLittleEndian) {
            [System.Array]::Reverse($bytes)
        }
        
        # Convert IP address bytes to a 32-bit unsigned integer (host byte order representation)
        $ipUint = [uint32][System.BitConverter]::ToUInt32($bytes, 0)

        # Initialize subnet mask
        $mask = [uint32]0
        if ([uint32]$PrefixLength -gt [uint32]0) {
            # Calculate subnet mask by left-shifting MaxValue. Shift count is cast to uint32.
            $mask = [uint32]([uint32]([uint32]::MaxValue) -bshl [uint32]([uint32]32 - [uint32]$PrefixLength))
        }

        # Perform bitwise AND to determine the expected network boundary address
        $networkUint = [uint32]([uint32]$ipUint -bAnd [uint32]$mask)

        # Verify if the provided IP address matches the calculated network boundary
        if ([uint32]$ipUint -ne [uint32]$networkUint) {
            $expectedBytes = [System.BitConverter]::GetBytes([uint32]$networkUint)
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($expectedBytes)
            }
            $expectedIp = ([System.Net.IPAddress]::new($expectedBytes)).ToString()
            throw [System.ArgumentException]::new("The IP address '$IPAddress' is not a valid subnet boundary for prefix /$PrefixLength. Expected network boundary address is '$expectedIp'.")
        }

        # Perform bitwise XOR with MaxValue to obtain the wildcard (inverted) mask
        $wildcard = [uint32]([uint32]([uint32]::MaxValue) -bxor [uint32]$mask)

        # Perform bitwise OR to calculate the broadcast address representation
        $broadcastUint = [uint32]([uint32]$networkUint -bOr [uint32]$wildcard)

        # Reconstruct network address string
        $netIPBytes = [System.BitConverter]::GetBytes([uint32]$networkUint)
        if ([System.BitConverter]::IsLittleEndian) { [System.Array]::Reverse($netIPBytes) }
        $netIPStr = ([System.Net.IPAddress]::new($netIPBytes)).ToString()

        # Reconstruct broadcast address string
        $bcIPBytes = [System.BitConverter]::GetBytes([uint32]$broadcastUint)
        if ([System.BitConverter]::IsLittleEndian) { [System.Array]::Reverse($bcIPBytes) }
        $bcIPStr = ([System.Net.IPAddress]::new($bcIPBytes)).ToString()

        # Prepare list for hosts
        $hostIPStrs = [System.Collections.Generic.List[string]]::new()
        
        # Assignable hosts exist for CIDR subnets of prefix length 30 or less
        if ([uint32]$PrefixLength -le [uint32]30) {
            # Compute first host IP address using addition
            $startHost = [uint32]([uint32]$networkUint + [uint32]1)
            # Compute last host IP address using subtraction
            $endHost = [uint32]([uint32]$broadcastUint - [uint32]1)
            
            for ($u = $startHost; $u -le $endHost; $u++) {
                $b = [System.BitConverter]::GetBytes([uint32]$u)
                if ([System.BitConverter]::IsLittleEndian) { [System.Array]::Reverse($b) }
                $hostIPStrs.Add(([System.Net.IPAddress]::new($b)).ToString())
            }
        }

        # Build output array depending on -IncludeNetwork / -IncludeBoundaries switch
        $result = [System.Collections.Generic.List[string]]::new()
        if ($IncludeNetwork) {
            $result.Add($netIPStr)
        }
        $result.AddRange($hostIPStrs)
        if ($IncludeNetwork) {
            # Ensure broadcast is added if it differs from the network address
            if ([uint32]$networkUint -ne [uint32]$broadcastUint) {
                $result.Add($bcIPStr)
            }
        }

        # Output the array of strings
        return [string[]]$result.ToArray()
    }

    End {
        # Cleanup if needed
    }
}
