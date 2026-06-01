<#
.SYNOPSIS
Expands an IPv4 subnet address into a list of usable host addresses.

.DESCRIPTION
The Get-SubnetHost function calculates all usable host addresses within a specified IPv4 subnet.
It validates the subnet address against the CIDR prefix length, ensures proper address boundaries,
and returns an array of host IP addresses as strings. Optionally includes the network and broadcast
addresses. All operations use bitwise manipulation on 32-bit unsigned integers for precision.

.PARAMETER SubnetAddress
The IPv4 subnet address in dotted-decimal notation. Must be a valid IPv4 address that aligns
with the network boundary defined by the CIDR prefix length.

.PARAMETER CIDRPrefix
The CIDR prefix length indicating the number of network bits. Must be an integer between 0 and 32.
Valid ranges: 0 (entire Internet), 1-30 (standard subnets), 31 (point-to-point), 32 (single host).

.PARAMETER IncludeNetwork
Switch parameter. When specified, prepends the network address and appends the broadcast address
to the returned array of usable hosts.

.INPUTS
System.String (via pipeline by property name for SubnetAddress)
System.Int32 (via pipeline by property name for CIDRPrefix)

.OUTPUTS
System.String[]
Array of IPv4 addresses as dotted-decimal strings representing usable hosts, or with boundaries
if -IncludeNetwork is specified.

.EXAMPLE
Get-SubnetHost -SubnetAddress 192.168.1.0 -CIDRPrefix 24
Returns usable hosts from 192.168.1.1 through 192.168.1.254 for a /24 network.

.EXAMPLE
[PSCustomObject]@{SubnetAddress='10.0.0.0'; CIDRPrefix=8} | Get-SubnetHost
Demonstrates pipeline input using ValueFromPipelineByPropertyName for both parameters.

.EXAMPLE
Get-SubnetHost -SubnetAddress 172.16.0.0 -CIDRPrefix 12 -IncludeNetwork
Returns network address 172.16.0.0 first, all usable hosts, then broadcast address 172.31.255.255.

.LINK
RFC 950 - Internet Standard Subnetting Procedure
https://tools.ietf.org/html/rfc950

.LINK
RFC 1878 - Variable Length Subnet Table for IPv4
https://tools.ietf.org/html/rfc1878

.LINK
RFC 4632 - Classless Inter-domain Routing (CIDR)
https://tools.ietf.org/html/rfc4632

.NOTES
Author: PowerShell Expert
Version: 1.0
Requires: PowerShell 5.1+

#>
[CmdletBinding()]
function Get-SubnetHost {
    [OutputType([string[]])]
    param(
        [Parameter(
            Mandatory = $true,
            Position = 0,
            ValueFromPipelineByPropertyName = $true
        )]
        [ValidateNotNullOrEmpty()]
        [string]
        $SubnetAddress,

        [Parameter(
            Mandatory = $true,
            Position = 1,
            ValueFromPipelineByPropertyName = $true
        )]
        [ValidateRange(0, 32)]
        [int]
        $CIDRPrefix,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate and parse the IPv4 address
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        $addressObj = [System.Net.IPAddress]::Parse($SubnetAddress)
        
        # Ensure we have an IPv4 address
        if ($addressObj.AddressFamily -ne 'InterNetwork') {
            throw "Address must be IPv4 (InterNetwork). Received: $($addressObj.AddressFamily)"
        }

        # Convert IPv4 address bytes to uint32 (network byte order: big-endian)
        [uint32]$addressBytes = 0
        $addressObj.GetAddressBytes() | ForEach-Object {
            $addressBytes = ($addressBytes -shl 8) -bor [uint32]$_
        }

        # Calculate network mask: cast operands to uint32, create mask from prefix
        [uint32]$maskBits = [uint32]32 - [uint32]$CIDRPrefix
        [uint32]$hostMask = if ($maskBits -eq 32) { [uint32]0xFFFFFFFF } else { ([uint32]1 -shl $maskBits) - [uint32]1 }
        [uint32]$networkMask = [uint32]0xFFFFFFFF -bxor $hostMask

        # Validate that the subnet address aligns with the network boundary
        [uint32]$networkAddress = $addressBytes -band $networkMask
        if ($addressBytes -ne $networkAddress) {
            throw "Subnet address '$SubnetAddress' does not align with /$CIDRPrefix boundary. Network address should be '$([System.Net.IPAddress]::new($networkAddress).ToString())'"
        }

        # Calculate broadcast address (cast to uint32, add host mask)
        [uint32]$broadcastAddress = $networkAddress -bor $hostMask

        # Determine the range of usable hosts
        [uint32]$firstHost = $networkAddress + [uint32]1
        [uint32]$lastHost = $broadcastAddress - [uint32]1

        $result = @()

        # Handle special cases: /31 (point-to-point) and /32 (single host)
        if ($CIDRPrefix -eq 31) {
            # RFC 3021: /31 subnets have 2 usable addresses, no network/broadcast distinction
            $result += [System.Net.IPAddress]::new($networkAddress).ToString()
            $result += [System.Net.IPAddress]::new($broadcastAddress).ToString()
        }
        elseif ($CIDRPrefix -eq 32) {
            # Single host: only the address itself
            $result += [System.Net.IPAddress]::new($networkAddress).ToString()
        }
        elseif ($firstHost -le $lastHost) {
            # Standard subnets: enumerate usable hosts (cast loop counter to uint32)
            for ([uint32]$hostAddress = $firstHost; $hostAddress -le $lastHost; $hostAddress = $hostAddress + [uint32]1) {
                $result += [System.Net.IPAddress]::new($hostAddress).ToString()
            }
        }

        # Prepend network and append broadcast if -IncludeNetwork is specified
        if ($IncludeNetwork) {
            $result = @([System.Net.IPAddress]::new($networkAddress).ToString()) + $result + @([System.Net.IPAddress]::new($broadcastAddress).ToString())
        }

        return $result
    }
}
