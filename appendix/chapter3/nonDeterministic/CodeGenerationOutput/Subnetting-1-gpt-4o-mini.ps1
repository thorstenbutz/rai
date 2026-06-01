<###- PowerShell Advanced Function - Subnetting - 1.0.0 - Author: GPT-4o###>

[CmdletBinding()]
param (
    [Parameter(Mandatory)][ValidatePattern('^(\d{1,3}\.){3}\d{1,3}$')]
    [string]$SubnetAddress,  # Valid IPv4 subnet address

    [Parameter(Mandatory)]
    [ValidateRange(0, 32)]
    [int]$CidrPrefixLength  # CIDR prefix length
)

# [Switch] to include network and broadcast addresses
[CmdletBinding()]
param(
    [switch]$IncludeNetwork
)

begin {
    # Convert subnet address to uint32 for bitwise operations
    [uint32]$Subnet = [System.Net.IPAddress]::Parse($SubnetAddress).Address
    # Calculate the subnet mask using bitwise operations and left shift
    [uint32]$Mask = [uint32]::MaxValue - ((1 -shl (32 - $CidrPrefixLength)) - 1) 

    # Validate if the subnet address is correct by checking the network address
    if (($Subnet -band $Mask) -ne $Subnet) {
        throw "The provided subnet address does not align with the CIDR prefix length."
    }
}

process {
    # Calculate the network and broadcast addresses
    [uint32]$NetworkAddress = $Subnet -band $Mask  # Network address
    [uint32]$BroadcastAddress = $NetworkAddress -bor -bnot $Mask  # Broadcast address

    # Prepare an array to hold the resulting IP addresses:
    $Result = @()

    # Generate hosts in the range excluding network and broadcast addresses:
    for ($i = 1; $i -lt [math]::Pow(2, (32 - $CidrPrefixLength)) - 1; $i++) {
        [uint32]$Host = $NetworkAddress + $i
        $Result += [System.Net.IPAddress]::Parse([System.Net.IPAddress]::HostToNetworkOrder($Host)).ToString()
    }

    # Include network and broadcast addresses if specified
    if ($IncludeNetwork) {
        $Result = @([System.Net.IPAddress]::Parse([System.Net.IPAddress]::HostToNetworkOrder($NetworkAddress)).ToString()) + $Result + [System.Net.IPAddress]::Parse([System.Net.IPAddress]::HostToNetworkOrder($BroadcastAddress)).ToString())
    }

    # Output the results
    return $Result
}

### Examples:
# 1. Get hosts for subnet 192.168.1.0/24:
# Get-Hosts -SubnetAddress '192.168.1.0' -CidrPrefixLength 24
# 2. Using pipeline:
# '192.168.2.0/24' | Get-Hosts
# 3. Include network and broadcast addresses:
# Get-Hosts -SubnetAddress '10.0.0.0' -CidrPrefixLength 8 -IncludeNetwork

### .LINK 
# RFC 950: https://tools.ietf.org/html/rfc950
# RFC 1878: https://tools.ietf.org/html/rfc1878
# RFC 4632: https://tools.ietf.org/html/rfc4632
