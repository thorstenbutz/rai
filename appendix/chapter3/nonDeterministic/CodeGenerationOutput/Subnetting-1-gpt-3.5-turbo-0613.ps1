<#
.SYNOPSIS
   Generates a list of IP addresses within a specified CIDR subnet.
.DESCRIPTION
   This function takes an IPv4 subnet address and CIDR prefix length as input and returns all usable IP addresses within that subnet, excluding the network and broadcast addresses. 
   It can optionally include the network and broadcast addresses in the output.
.PARAMETER SubnetAddress
   The subnet address in IPv4 format (e.g., 192.168.1.0).
.PARAMETER PrefixLength
   The CIDR prefix length, which determines the size of the subnet (0-32).
.PARAMETER IncludeNetwork
   Switch to include the network address and the broadcast address in the output list.
.EXAMPLE
   Get-SubnetHosts -SubnetAddress "192.168.1.0" -PrefixLength 24
   Returns all usable IP addresses in the 192.168.1.0/24 subnet.
.EXAMPLE
   "192.168.1.0" | Get-SubnetHosts -PrefixLength 24
   Example using pipeline input for the subnet address.
.EXAMPLE
   Get-SubnetHosts -SubnetAddress "192.168.1.0" -PrefixLength 24 -IncludeNetwork
   Returns all IP addresses including network and broadcast for the 192.168.1.0/24 subnet.
.LINK
   RFC 950, RFC 1878, RFC 4632
#>

function Get-SubnetHosts {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [int][ValidateRange(0,32)]$PrefixLength,

        [switch]$IncludeNetwork
    )

    process {
        # Validate the subnet address
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }
        # Convert subnet address to uint32
        $subnetIP = [System.Net.IPAddress]::Parse($SubnetAddress).GetAddressBytes()
        $subnetUInt = [uint32]::Parse("{0}" -f [BitConverter]::ToUInt32($subnetIP,0))

        # Calculate the number of addresses in the subnet
        $numberOfAddresses = [uint32](1 -shl (32 - $PrefixLength))
        $startAddress = $subnetUInt -band ([-uint32]::MaxValue -shr $PrefixLength)  # Network address
        $endAddress = $startAddress + $numberOfAddresses - 1  # Broadcast address

        # Generate the list of IP addresses
        $ipAddresses = @()
        for ($ip = $startAddress + 1; $ip -lt $endAddress; $ip++) {
            $ipAddresses += [System.Net.IPAddress]::Parse([BitConverter]::GetBytes([uint32]$ip))
        }

        # Optionally include the network and broadcast addresses
        if ($IncludeNetwork) {
            $ipAddresses = , [System.Net.IPAddress]::Parse([BitConverter]::GetBytes([uint32]$startAddress)), $ipAddresses,
            [System.Net.IPAddress]::Parse([BitConverter]::GetBytes([uint32]$endAddress))
        }

        # Return the IP addresses as strings
        return $ipAddresses | ForEach-Object { $_.ToString() }
    }
}