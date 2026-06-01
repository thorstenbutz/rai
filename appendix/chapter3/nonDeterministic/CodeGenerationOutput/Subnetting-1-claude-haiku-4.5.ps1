<#
.SYNOPSIS
Calculates all usable host IP addresses within a specified subnet.

.DESCRIPTION
The Get-SubnetHost function accepts an IPv4 subnet address and CIDR prefix length,
validates the input, and returns an array of all usable host IP addresses within that subnet.
Optionally, it can include the network and broadcast addresses using the -IncludeNetwork switch.

The function validates that the provided address is a valid IPv4 address, that the CIDR prefix
is within valid range (0-32), and that the address represents a valid subnet boundary for the
given prefix length. All calculations use bitwise operations on uint32 values per RFC 950, 1878, and 4632.

.PARAMETER SubnetAddress
The network address of the subnet in dotted-decimal notation (e.g., 192.168.1.0).
This parameter is mandatory and accepts pipeline input by property name.

.PARAMETER PrefixLength
The CIDR prefix length (0-32) indicating the number of network bits.
This parameter is mandatory and accepts pipeline input by property name.

.PARAMETER IncludeNetwork
When specified, prepends the network address and appends the broadcast address to the output array.
By default, only usable host addresses are returned.

.EXAMPLE
Get-SubnetHost -SubnetAddress 192.168.1.0 -PrefixLength 24
Calculates and returns all 254 usable host addresses in the 192.168.1.0/24 subnet.

.EXAMPLE
[PSCustomObject]@{SubnetAddress='10.0.0.0'; PrefixLength=25} | Get-SubnetHost
Demonstrates pipeline input using property names. Returns 126 usable hosts from 10.0.0.0/25.

.EXAMPLE
Get-SubnetHost -SubnetAddress 172.16.0.0 -PrefixLength 22 -IncludeNetwork
Calculates hosts and includes the network address (172.16.0.0) and broadcast address (172.16.3.255)
in the output array, returning 1026 total addresses.

.LINK
https://tools.ietf.org/html/rfc950

.LINK
https://tools.ietf.org/html/rfc1878

.LINK
https://tools.ietf.org/html/rfc4632

.NOTES
Author: PowerShell Expert
Requires: PowerShell 5.1 or later
#>
function Get-SubnetHost
{
    [CmdletBinding()]
    param
    (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]
        $IncludeNetwork
    )

    process
    {
        # Validate and parse the subnet address
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null))
        {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        # Convert the dotted-decimal address to a uint32 (network byte order)
        $addressBytes = [System.Net.IPAddress]::Parse($SubnetAddress).GetAddressBytes()
        [Array]::Reverse($addressBytes)
        $networkAddressUint32 = [BitConverter]::ToUInt32($addressBytes, 0)

        # Calculate the network mask as uint32
        # Shift left by (32 - PrefixLength) bits to create the mask
        $hostBits = [uint32](32 - $PrefixLength)
        $networkMask = [uint32](0xFFFFFFFF -shl $hostBits)

        # Validate that the provided address is on a subnet boundary
        $calculatedNetworkAddress = [uint32]($networkAddressUint32 -band $networkMask)
        if ($networkAddressUint32 -ne $calculatedNetworkAddress)
        {
            throw "Address '$SubnetAddress' is not a valid subnet boundary for /$PrefixLength"
        }

        # Calculate total number of addresses in the subnet
        $totalAddresses = [uint32](1 -shl $hostBits)

        # Handle edge cases: /31 (RFC 3021) and /32 subnets
        if ($PrefixLength -eq 32)
        {
            # /32 is a single host; return only that address
            return @([System.Net.IPAddress]::new([uint32]$networkAddressUint32).ToString())
        }

        if ($PrefixLength -eq 31)
        {
            # /31 subnet has 2 addresses; both are usable per RFC 3021
            $firstHost = [System.Net.IPAddress]::new([uint32]$networkAddressUint32).ToString()
            $secondHost = [System.Net.IPAddress]::new([uint32]($networkAddressUint32 + 1)).ToString()
            if ($IncludeNetwork)
            {
                return @($firstHost, $secondHost)
            }
            else
            {
                return @($firstHost, $secondHost)
            }
        }

        # For standard subnets (/0 to /30):
        # First host is network address + 1
        # Last host is broadcast address - 1
        $firstHostAddress = [uint32]($calculatedNetworkAddress + 1)
        $broadcastAddress = [uint32]($calculatedNetworkAddress + $totalAddresses - 1)
        $lastHostAddress = [uint32]($broadcastAddress - 1)

        # Build the output array
        $hosts = @()

        if ($IncludeNetwork)
        {
            # Prepend the network address
            $hosts += [System.Net.IPAddress]::new([uint32]$calculatedNetworkAddress).ToString()
        }

        # Add all usable host addresses
        for ($i = $firstHostAddress; $i -le $lastHostAddress; $i++)
        {
            $hosts += [System.Net.IPAddress]::new([uint32]$i).ToString()
        }

        if ($IncludeNetwork)
        {
            # Append the broadcast address
            $hosts += [System.Net.IPAddress]::new([uint32]$broadcastAddress).ToString()
        }

        return @($hosts)
    }
}
