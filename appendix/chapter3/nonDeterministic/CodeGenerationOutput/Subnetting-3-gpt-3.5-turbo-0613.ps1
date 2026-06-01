<#
.SYNOPSIS  
Generates a list of valid host IP addresses within a specified IPv4 subnet.

.DESCRIPTION  
This advanced function takes an IPv4 subnet address and a CIDR prefix length, validates them, and returns a list of host addresses within the subnet.
The optional switch parameter -IncludeNetwork allows the inclusion of the network and broadcast addresses in the results.

.PARAMETER SubnetAddress  
The IPv4 subnet address in standard notation (e.g., 192.168.1.0).

.PARAMETER CidrPrefix  
The CIDR prefix length (0-32) indicating the number of bits used for the network portion of the address.

.PARAMETER IncludeNetwork  
If specified, includes the network and broadcast addresses in the output.

.EXAMPLE  
Get-SubnetHosts -SubnetAddress "192.168.1.0" -CidrPrefix 24  
Returns all host addresses in the 192.168.1.0/24 subnet.

.EXAMPLE  
"192.168.1.0" | Get-SubnetHosts -CidrPrefix 24  
Illustrates using a pipeline to pass the subnet address to the function.

.EXAMPLE  
Get-SubnetHosts -SubnetAddress "192.168.1.0" -CidrPrefix 24 -IncludeNetwork  
Returns the network address, broadcast address, and all host addresses in the subnet.

.LINK  
https://tools.ietf.org/html/rfc950  
https://tools.ietf.org/html/rfc1878  
https://tools.ietf.org/html/rfc4632  
#>

function Get-SubnetHosts {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]$CidrPrefix,

        [switch]$IncludeNetwork
    )

    # Validate CIDR range
    if ($CidrPrefix -lt 0 -or $CidrPrefix -gt 32) {
        throw "CIDR prefix must be between 0 and 32."
    }

    # Validate the subnet address
    [System.Net.IPAddress]$subnetIp = [System.Net.IPAddress]::Parse($SubnetAddress)
    $ipBytes = $subnetIp.GetAddressBytes()
    if ($ipBytes.Length -ne 4) {
        throw "Invalid IPv4 address." 
    }

    # Convert to uint32 to perform bitwise operations
    $subnetUint = [uint32]::Parse(($ipBytes -join "."))
    $mask = [uint32]::MaxValue -bor 0 # all bits 1
    $mask -= [uint32]::MaxValue -bxor ([uint32]::MaxValue -shr $CidrPrefix) # apply mask
    $networkAddress = $subnetUint -band $mask # Network address
    $broadcastAddress = $subnetUint -bor -bnot $mask # Broadcast address

    # Prepare an array to hold the host addresses
    $hosts = @()

    # Iterate through the valid host range
    for ($i = 1; $i -lt ([uint32]::MaxValue -band -bnot $mask); $i++) {
        # Calculate the current IP address
        $currentIp = ($networkAddress -bor $i)
        if ($currentIp -ne $networkAddress -and $currentIp -ne $broadcastAddress) {
            $hosts += [System.Net.IPAddress]::Parse($currentIp)
        }
    }

    # Include network and broadcast addresses if the switch is specified
    if ($IncludeNetwork) {
        $hosts = , [System.Net.IPAddress]::Parse($networkAddress) + $hosts + , [System.Net.IPAddress]::Parse($broadcastAddress)
    }

    # Return array of host addresses
    return $hosts
}