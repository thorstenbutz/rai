<#
.SYNOPSIS
Enumerates all usable host addresses within a given IPv4 subnet.

.DESCRIPTION
The Get-SubnetHost function calculates and returns all usable host addresses within an IPv4 
subnet defined by a network address and CIDR prefix length. It validates the subnet address, 
CIDR range, and confirms the address is on a subnet boundary. Usable hosts exclude the network 
and broadcast addresses by default; use -IncludeNetwork to include them.

The function uses bitwise operations on [uint32] operands to perform subnet calculations 
per RFC 950 and RFC 1878. All IP addresses are returned as strings via [System.Net.IPAddress].ToString().

.PARAMETER SubnetAddress
The IPv4 network address in dotted-decimal notation (e.g., 192.168.1.0).
Validates that the address is a valid IPv4 and lies on the subnet boundary for the given CIDR.

.PARAMETER CIDRPrefix
The number of bits in the network mask (0-32). Common values: 24 (/24 = 256 addresses), 
25 (/25 = 128 addresses), 30 (/30 = 4 addresses, 2 usable hosts).

.PARAMETER IncludeNetwork
Switch parameter. When specified, prepends the network address and appends the broadcast 
address to the output array.

.EXAMPLE
Get-SubnetHost -SubnetAddress '192.168.1.0' -CIDRPrefix 24
Returns all 254 usable host addresses from 192.168.1.1 to 192.168.1.254.

.EXAMPLE
'10.0.0.0' | Get-SubnetHost -CIDRPrefix 8
Demonstrates pipeline input for SubnetAddress with a /8 network. Returns 16,777,214 usable hosts.

.EXAMPLE
Get-SubnetHost -SubnetAddress '10.20.30.0' -CIDRPrefix 30 -IncludeNetwork
For a /30 network (4 total addresses), returns 10.20.30.0, 10.20.30.1, 10.20.30.2, 10.20.30.3.

.LINK
RFC 950 - Internet Standard Subnetting Procedure
https://tools.ietf.org/html/rfc950

.LINK
RFC 1878 - Variable Length Subnet Table For IPv4
https://tools.ietf.org/html/rfc1878

.LINK
RFC 4632 - Classless Inter-domain Routing (CIDR)
https://tools.ietf.org/html/rfc4632

.NOTES
Author: PowerShell Expert
Requires: PowerShell 5.1 or later
Bitwise operations cast all operands to [uint32] for consistent behavior.
#>

function Get-SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(
            Mandatory = $true,
            ValueFromPipelineByPropertyName = $true,
            Position = 0
        )]
        [ValidateNotNullOrEmpty()]
        [string]
        $SubnetAddress,

        [Parameter(
            Mandatory = $true,
            ValueFromPipelineByPropertyName = $true,
            Position = 1
        )]
        [ValidateRange(0, 32)]
        [int]
        $CIDRPrefix,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate IPv4 address format and parse to bytes
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "Invalid IPv4 address: '$SubnetAddress'"
        }

        # Ensure the parsed address is IPv4 (not IPv6)
        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: '$SubnetAddress'"
        }

        # Convert IPv4 address to uint32 for bitwise operations
        [byte[]]$addressBytes = $ipAddress.GetAddressBytes()
        # Reverse for little-endian to big-endian conversion
        [Array]::Reverse($addressBytes)
        [uint32]$networkAsUint32 = [System.BitConverter]::ToUInt32($addressBytes, 0)

        # Calculate host bits (32 - CIDR prefix)
        [int]$hostBits = 32 - $CIDRPrefix

        # Calculate network mask: cast 0xFFFFFFFF to uint32, left-shift by host bits, then AND
        [uint32]$netMask = [uint32]0xFFFFFFFF -shl $hostBits
        [uint32]$hostMask = -bnot $netMask

        # Validate that provided address is on subnet boundary
        [uint32]$calculatedNetwork = $networkAsUint32 -band $netMask
        if ($networkAsUint32 -ne $calculatedNetwork) {
            throw "Address '$SubnetAddress' is not on subnet boundary for /$CIDRPrefix. Network should be $(ConvertFrom-UInt32ToIPAddress -UInt32Value $calculatedNetwork)"
        }

        # Calculate broadcast address
        [uint32]$broadcastAddress = $calculatedNetwork -bor $hostMask

        # Determine range of addresses
        [uint32]$firstHost = if ($IncludeNetwork) { $calculatedNetwork } else { $calculatedNetwork + 1 }
        [uint32]$lastHost = if ($IncludeNetwork) { $broadcastAddress } else { $broadcastAddress - 1 }

        # Build output array
        [string[]]$result = @()

        # Generate all usable (or requested) host addresses
        for ([uint32]$current = $firstHost; $current -le $lastHost; $current++) {
            # Convert uint32 back to IPv4 dotted-decimal notation
            [byte[]]$resultBytes = [System.BitConverter]::GetBytes($current)
            [Array]::Reverse($resultBytes)
            $result += [System.Net.IPAddress]::new($resultBytes).ToString()
        }

        return $result
    }
}

# Helper function to convert uint32 back to dotted-decimal IPv4 notation
function ConvertFrom-UInt32ToIPAddress {
    param(
        [uint32]$UInt32Value
    )
    [byte[]]$bytes = [System.BitConverter]::GetBytes($UInt32Value)
    [Array]::Reverse($bytes)
    return [System.Net.IPAddress]::new($bytes).ToString()
}

# Export functions
Export-ModuleMember -Function Get-SubnetHost
