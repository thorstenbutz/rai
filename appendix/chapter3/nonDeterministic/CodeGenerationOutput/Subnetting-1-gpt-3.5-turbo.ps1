<#
.SYNOPSIS  
Generates a list of usable IP addresses from a given IPv4 subnet.

.DESCRIPTION  
This function takes an IPv4 subnet address and a CIDR prefix length,
validates them, and returns a list of usable hosts within that subnet.
The network and broadcast addresses can be included in the output if specified.

.PARAMETER SubnetAddress  
The IPv4 subnet address in standard dot notation.

.PARAMETER PrefixLength  
CIDR prefix length (0-32) for the specified subnet.

.PARAMETER IncludeNetwork  
Switch to include the network and broadcast addresses in the output.

.EXAMPLE  
Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24  
Returns usable hosts in the 192.168.1.0/24 subnet.

.EXAMPLE  
Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24 -IncludeNetwork  
Returns all addresses including the network and broadcast addresses.

.EXAMPLE  
'192.168.2.0/24' | Get-SubnetHosts  
Pipes a subnet string directly to the function, returning usable hosts.

.LINK  
https://tools.ietf.org/html/rfc950  
https://tools.ietf.org/html/rfc1878  
https://tools.ietf.org/html/rfc4632  
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string]$SubnetAddress,

    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [int]$PrefixLength,

    [switch]$IncludeNetwork
)

begin {
    $addresses = @()  # Initialize an empty array for IP addresses
}

process {
    # Validate the IPv4 address format
    if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
        throw "Invalid IPv4 address format: $SubnetAddress"
    }

    # Validate the CIDR prefix length
    if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
        throw "Prefix length must be between 0 and 32: $PrefixLength"
    }

    # Convert to uint32 to perform bitwise operations
    $subnet = [System.Net.IPAddress]::Parse($SubnetAddress).Address
    $subnetMask = [uint32](0xffffffff << (32 - $PrefixLength))

    # Calculate the network address
    $networkAddress = [uint32]$subnet -band $subnetMask

    # Calculate the broadcast address
    $broadcastAddress = $networkAddress -bor -bnot $subnetMask

    # Loop through the IP address range
    for ($i = 1; $i -lt ([math]::Pow(2, (32 - $PrefixLength)) - 1); $i++) {
        $currentAddress = [System.Net.IPAddress]::Parse(($networkAddress + $i) -as [string])
        $addresses += $currentAddress.ToString()
    }

    # Include network and broadcast addresses if specified
    if ($IncludeNetwork) {
        $addresses = @([System.Net.IPAddress]::Parse($networkAddress)) + $addresses + @([System.Net.IPAddress]::Parse($broadcastAddress))
    }

    # Output the results
    $addresses
}
