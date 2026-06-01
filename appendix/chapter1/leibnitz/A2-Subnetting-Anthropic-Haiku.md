---

Model: claude-haiku-4-5-20251001
InputTokens: 279
OutputTokens: 1492
Price(Input): 0.8
Price(Output): 4
EstimatedCost(USD): 0.006191
StopReason: end_turn

---
```powershell
<#
.SYNOPSIS
Gets all usable IP addresses in an IPv4 subnet.

.DESCRIPTION
The Get-SubnetAddress function calculates and returns all usable host IP addresses 
within a specified IPv4 subnet. It validates the subnet address against the CIDR 
prefix length and supports inclusion of network and broadcast addresses via the 
-IncludeNetwork switch parameter.

Input validation ensures the provided address is a valid IPv4 address that matches 
the subnet boundary for the given prefix length. Results are returned as an array 
of IP address strings.

.PARAMETER IPAddress
The IPv4 subnet address in dotted decimal notation (e.g., 192.168.1.0). 
This parameter accepts pipeline input by property name.

.PARAMETER PrefixLength
The CIDR prefix length indicating the number of network bits (0-32).
This parameter accepts pipeline input by property name.

.PARAMETER IncludeNetwork
When specified, the output array is prepended with the network address and 
appended with the broadcast address.

.EXAMPLE
Get-SubnetAddress -IPAddress 192.168.1.0 -PrefixLength 24
Returns all 254 usable host addresses from 192.168.1.1 to 192.168.1.254.

.EXAMPLE
@{IPAddress='10.0.0.0'; PrefixLength=8} | Get-SubnetAddress
Demonstrates pipeline input by property name using a hashtable object.

.EXAMPLE
Get-SubnetAddress -IPAddress 172.16.0.0 -PrefixLength 22 -IncludeNetwork
Returns all usable hosts plus the network address (172.16.0.0) and broadcast 
address (172.16.3.255) as the first and last elements respectively.

.INPUTS
System.String, System.Int32

.OUTPUTS
System.String[]

.LINK
https://tools.ietf.org/html/rfc950

.LINK
https://tools.ietf.org/html/rfc1878

.LINK
https://tools.ietf.org/html/rfc4632
#>
function Get-SubnetAddress {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $IPAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength
    )

    process {
        # Validate IPv4 address format and convert to IPAddress object
        $parsedIP = $null
        if (-not [System.Net.IPAddress]::TryParse($IPAddress, [ref]$parsedIP)) {
            throw "Invalid IPv4 address format: '$IPAddress'"
        }

        if ($parsedIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$IPAddress' is not an IPv4 address"
        }

        # Convert IPAddress to uint32 for bitwise operations
        $ipBytes = $parsedIP.GetAddressBytes()
        [Array]::Reverse($ipBytes)
        $ipUint32 = [System.BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate network mask: create all 1s, shift left by host bits
        $hostBits = [uint32](32 - $PrefixLength)
        $maskUint32 = [uint32](0xFFFFFFFF -shl $hostBits)

        # Validate that the provided address matches the subnet boundary
        $networkUint32 = $ipUint32 -band $maskUint32
        if ($ipUint32 -ne $networkUint32) {
            throw "Address '$IPAddress' does not match the subnet boundary for /$PrefixLength"
        }

        # Calculate broadcast address: network OR inverted mask
        $invertedMask = -bnot $maskUint32
        $broadcastUint32 = $networkUint32 -bor $invertedMask

        # Handle special cases
        if ($PrefixLength -eq 32) {
            # Single host /32 subnet
            if ($IncludeNetwork) {
                return @($parsedIP.ToString())
            }
            return @()
        }

        if ($PrefixLength -eq 31) {
            # Point-to-point /31 subnet (RFC 3021)
            $result = @()
            if ($IncludeNetwork) {
                $result += [System.Net.IPAddress]([System.BitConverter]::GetBytes([uint32]$networkUint32)).ToString()
            }
            $result += [System.Net.IPAddress]([System.BitConverter]::GetBytes([uint32]$broadcastUint32)).ToString()
            if ($IncludeNetwork) {
                return $result
            }
            return $result
        }

        # Calculate usable host range
        $firstHostUint32 = $networkUint32 + [uint32]1
        $lastHostUint32 = $broadcastUint32 - [uint32]1

        # Build result array
        $result = @()

        if ($IncludeNetwork) {
            $result += [System.Net.IPAddress]([System.BitConverter]::GetBytes([uint32]$networkUint32)).ToString()
        }

        # Add all usable host addresses
        for ($current = $firstHostUint32; $current -le $lastHostUint32; $current++) {
            $result += [System.Net.IPAddress]([System.BitConverter]::GetBytes([uint32]$current)).ToString()
        }

        if ($IncludeNetwork) {
            $result += [System.Net.IPAddress]([System.BitConverter]::GetBytes([uint32]$broadcastUint32)).ToString()
        }

        return $result
    }
}
```
