<#
.SYNOPSIS
    Returns all valid host IP addresses for a specified IPv4 subnet.

.DESCRIPTION
    This function enumerates the usable host IP addresses in an IPv4 subnet specified by address and CIDR prefix length. The result excludes the subnet's network and broadcast addresses by default, unless -IncludeNetwork is specified, in which case they are included in the output. All subnet and bitwise calculations are strictly validated and performed per RFC 950, 1878, and 4632. Input validation throws terminating errors on misalignment or format issues.

.PARAMETER SubnetAddress
    IPv4 subnet address in dotted-decimal notation. Must match the subnet boundary for the specified prefix.

.PARAMETER PrefixLength
    CIDR prefix length (number of leading bits in subnet mask). Valid range: 0 - 32.

.PARAMETER IncludeNetwork
    If specified, the output array will include the subnet's network and broadcast addresses at the beginning and end, respectively.

.EXAMPLE
    Get-SubnetHost -SubnetAddress 192.168.1.0 -PrefixLength 24
    Returns all host addresses in the 192.168.1.0/24 subnet, excluding network and broadcast.

.EXAMPLE
    @{'SubnetAddress'='10.0.0.0';'PrefixLength'=16} | Get-SubnetHost
    Demonstrates pipeline input with property names.

.EXAMPLE
    Get-SubnetHost -SubnetAddress 172.16.5.0 -PrefixLength 30 -IncludeNetwork
    Returns the network and broadcast addresses as well as all hosts in the 172.16.5.0/30 subnet.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>

function Get-SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?:\.(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$')]
        [string]$SubnetAddress,
        
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )
    
    begin {
        function ConvertTo-UInt32 {
            param([string]$IPv4)
            # Convert dotted IPv4 to uint32
            $parts = $IPv4 -split '\.'
            return ([uint32]$parts[0] -shl 24) -bor ([uint32]$parts[1] -shl 16) -bor ([uint32]$parts[2] -shl 8) -bor [uint32]$parts[3]
        }
        function ConvertTo-IPv4String {
            param([uint32]$Ip)
            # Convert uint32 to dotted IPv4 string
            return ([System.Net.IPAddress]$Ip).ToString()
        }
    }
    process {
        # Calculate subnet mask as uint32
        $mask = if ($PrefixLength -eq 0) { [uint32]0 } else { ([uint32]0xffffffff) -shl (32 - $PrefixLength) }
        # Convert address to uint32
        $net = ConvertTo-UInt32 $SubnetAddress
        # Ensure provided address is on network boundary
        if (($net -band $mask) -ne $net) {
            throw "SubnetAddress '$SubnetAddress' is not a valid network address for /$PrefixLength."
        }
        # Calculate broadcast address (network + inverted mask)
        $broadcast = $net -bor ((-bnot $mask) -band 0xffffffff)
        # Check mask sanity (should not wrap). $broadcast >= $net
        if ($broadcast -lt $net) {
            throw "Calculated broadcast address is before the network address. Check subnet inputs."
        }
        # For /31 and /32 special cases
        $hostStart = $net + 1
        $hostEnd = $broadcast - 1
        if ($PrefixLength -ge 31) {
            $hostStart = $net
            $hostEnd = $broadcast
        }
        $hosts = @()
        if ($IncludeNetwork) {
            $hosts += ConvertTo-IPv4String $net
        }
        for ($h = $hostStart; $h -le $hostEnd; $h++) {
            # Standard usable hosts loop
            $hosts += ConvertTo-IPv4String $h
        }
        if ($IncludeNetwork) {
            if ($broadcast -ne $net) { $hosts += ConvertTo-IPv4String $broadcast }
        }
        elseif ($PrefixLength -lt 31) {
            # Default: exclude network and broadcast
            # Already excluded in hostStart/hostEnd settings.
        }
        return $hosts
    }
}
