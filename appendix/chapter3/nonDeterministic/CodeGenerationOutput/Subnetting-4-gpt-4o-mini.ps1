<#+
.SYNOPSIS
    Generates a list of usable IP addresses in a given IPv4 subnet.

.DESCRIPTION
    This advanced function takes an IPv4 subnet address and a CIDR prefix length to validate and calculate the usable host addresses within the specified subnet.
    It includes an option to also return the network and broadcast addresses if requested.

.PARAMETER SubnetAddress
    The IPv4 subnet address in standard dot notation (e.g. 192.168.1.0).

.PARAMETER PrefixLength
    The CIDR prefix length indicating the size of the subnet (0-32).

.PARAMETER IncludeNetwork
    If specified, will include the network and broadcast addresses in the output.

.EXAMPLE
    Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24

.EXAMPLE
    '192.168.1.0' | Get-SubnetHosts -PrefixLength 24

.EXAMPLE
    Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24 -IncludeNetwork

.LINK
    RFC 950: https://tools.ietf.org/html/rfc950
    RFC 1878: https://tools.ietf.org/html/rfc1878
    RFC 4632: https://tools.ietf.org/html/rfc4632
#>

function Get-SubnetHosts {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, Position = 1, ValueFromPipelineByPropertyName = $true)]
        [int]$PrefixLength,

        [switch]$IncludeNetwork
    )

    begin {
        # Validate the CIDR prefix range
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "Prefix length must be between 0 and 32."
        }
        # Convert subnet address to uint32 and validate
        $ipAddress = [System.Net.IPAddress]::Parse($SubnetAddress)
        $subnetBytes = $ipAddress.GetAddressBytes()
        $subnetAsUInt32 = [BitConverter]::ToUInt32($subnetBytes, 0) 
        
        # Calculate the subnet mask using bitwise operations
        $mask = [uint32]::MaxValue - (1 -shl (32 - $PrefixLength)) + 1
        # Get the network address and broadcast address
        $networkAddress = $subnetAsUInt32 -band $mask
        $broadcastAddress = $networkAddress -bor -bnot $mask  
        
        # Create an array to return the host addresses
        $hosts = @()
        
        # Calculate the range of usable host addresses
        for ($host = $networkAddress + 1; $host -lt $broadcastAddress; $host++) {
            $hosts += [System.Net.IPAddress]::new($host).ToString()
        }
        
        # Include network and broadcast addresses if the switch is set
        if ($IncludeNetwork) {
            $hosts = , [System.Net.IPAddress]::new($networkAddress).ToString(), $hosts, [System.Net.IPAddress]::new($broadcastAddress).ToString()
        }
    }

    end {
        return $hosts
    }
}