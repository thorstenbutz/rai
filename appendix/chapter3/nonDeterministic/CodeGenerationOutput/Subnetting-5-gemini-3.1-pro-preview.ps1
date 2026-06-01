<#
.SYNOPSIS
    Calculates and returns the IPv4 host addresses for a given subnet.

.DESCRIPTION
    Get-IPv4Subnet calculates the usable host IP addresses for an IPv4 subnet given the network address and CIDR prefix length.
    It verifies that the provided address is a valid network boundary and a valid IPv4 address.
    By default, it returns only host addresses (excluding network and broadcast).
    Use the -IncludeNetwork switch to prepend the network address and append the broadcast address to the output array.

.PARAMETER SubnetAddress
    The IPv4 subnet address. This must be a valid IPv4 address and must match the exact network boundary for the provided PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length. Valid values are 0 through 32.

.PARAMETER IncludeNetwork
    If specified, includes the network address at the beginning and the broadcast address at the end of the output array.

.EXAMPLE
    Get-IPv4Subnet -SubnetAddress "192.168.1.0" -PrefixLength 24
    Gets all host addresses in the 192.168.1.0/24 subnet (192.168.1.1 to 192.168.1.254).

.EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4Subnet
    Demonstrates passing parameters via the pipeline by property name to get hosts in a /30 subnet.

.EXAMPLE
    Get-IPv4Subnet -SubnetAddress "172.16.0.0" -PrefixLength 29 -IncludeNetwork
    Gets all addresses in the subnet, including the network boundary (172.16.0.0) and broadcast (172.16.0.7), in addition to the hosts.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-IPv4Subnet {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        function Convert-UInt32ToIPString {
            param([uint32]$IpValue)
            [byte[]]$bytes = [byte[]]::new(4)
            
            # Extract octets by shifting right and applying bitwise AND with 255 (using [uint32] for all operands)
            $bytes[0] = [byte]([uint32]([uint32]$IpValue -shr [uint32]24) -band [uint32]255)
            $bytes[1] = [byte]([uint32]([uint32]$IpValue -shr [uint32]16) -band [uint32]255)
            $bytes[2] = [byte]([uint32]([uint32]$IpValue -shr [uint32]8)  -band [uint32]255)
            $bytes[3] = [byte]([uint32]([uint32]$IpValue)                 -band [uint32]255)
            
            return [System.Net.IPAddress]::new($bytes).ToString()
        }
    }

    process {
        [System.Net.IPAddress]$ipObj = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObj) -or $ipObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "The provided SubnetAddress '$SubnetAddress' is not a valid IPv4 address."
        }

        [byte[]]$ipBytes = $ipObj.GetAddressBytes()
        
        # Calculate the integer representation of the IP address by shifting octets left (all operands cast to [uint32])
        [uint32]$octet1 = [uint32]([uint32]$ipBytes[0] -shl [uint32]24)
        [uint32]$octet2 = [uint32]([uint32]$ipBytes[1] -shl [uint32]16)
        [uint32]$octet3 = [uint32]([uint32]$ipBytes[2] -shl [uint32]8)
        [uint32]$octet4 = [uint32]$ipBytes[3]
        
        # Combine the octets using bitwise OR to form the full 32-bit IP address
        [uint32]$ipUint = [uint32]([uint32]([uint32]$octet1 -bor [uint32]$octet2) -bor [uint32]([uint32]$octet3 -bor [uint32]$octet4))

        [uint32]$maskUint = [uint32]0
        if ($PrefixLength -gt 0) {
            [uint32]$maxUint = [uint32]::MaxValue
            [uint32]$shiftAmount = [uint32]([uint32]32 - [uint32]$PrefixLength)
            
            # Calculate the subnet mask by left shifting the maximum uint32 value by the inverse prefix length
            $maskUint = [uint32]([uint32]$maxUint -shl [uint32]$shiftAmount)
        }

        # Calculate the network address using a bitwise AND between the IP address and the subnet mask
        [uint32]$networkUint = [uint32]([uint32]$ipUint -band [uint32]$maskUint)

        if ($networkUint -ne $ipUint) {
            throw "The provided address '$SubnetAddress' is not a valid network boundary for a /$PrefixLength subnet."
        }

        [uint32]$maxUintForInverse = [uint32]::MaxValue
        
        # Calculate the inverse subnet mask using bitwise XOR with MaxValue (avoids -bnot and hex literals)
        [uint32]$inverseMaskUint = [uint32]([uint32]$maxUintForInverse -bxor [uint32]$maskUint)
        
        # Calculate the broadcast address using bitwise OR between the network address and the inverse mask
        [uint32]$broadcastUint = [uint32]([uint32]$networkUint -bor [uint32]$inverseMaskUint)

        [System.Collections.Generic.List[string]]$output = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork -and ($PrefixLength -le 31)) {
            $output.Add((Convert-UInt32ToIPString -IpValue $networkUint))
        } elseif ($IncludeNetwork -and ($PrefixLength -eq 32)) {
            $output.Add((Convert-UInt32ToIPString -IpValue $networkUint))
        }

        if ($PrefixLength -le 30) {
            [uint32]$startHost = [uint32]([uint32]$networkUint + [uint32]1)
            [uint32]$endHost   = [uint32]([uint32]$broadcastUint - [uint32]1)
            
            [uint32]$current = $startHost
            while ($current -le $endHost) {
                $output.Add((Convert-UInt32ToIPString -IpValue $current))
                $current = [uint32]([uint32]$current + [uint32]1)
            }
        }

        if ($IncludeNetwork -and ($PrefixLength -le 30)) {
            $output.Add((Convert-UInt32ToIPString -IpValue $broadcastUint))
        } elseif ($IncludeNetwork -and ($PrefixLength -eq 31)) {
            $output.Add((Convert-UInt32ToIPString -IpValue $broadcastUint))
        }

        # Return the collected addresses as a strictly typed [string[]] array
        return [string[]]$output.ToArray()
    }
}
