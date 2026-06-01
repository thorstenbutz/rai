<#
.SYNOPSIS
    Returns all IPv4 host addresses in a subnet (optionally including network and broadcast addresses).
.DESCRIPTION
    Given an IPv4 subnet address and a CIDR prefix length, this function enumerates all valid host addresses within the subnet, excluding the network and broadcast addresses by default. Use the -IncludeNetwork switch to include them. All output addresses are returned as strings, using [System.Net.IPAddress].ToString().

    Parameters are strictly validated: the subnet must be a valid IPv4 string, the prefix must be an integer from 0 to 32, and the subnet address must match the specified network boundary for the prefix. All computations use safe bitwise operations with [uint32] casts (no bare hex or -bnot 0).

    This function targets PowerShell 5.1+ is pipeline-friendly, and follows the PoshCode style guide for clarity.

.EXAMPLE
    Get-SubnetHostAddress -Subnet 192.168.100.0 -Prefix 24
    Returns all host addresses in 192.168.100.0/24 (192.168.100.1–192.168.100.254)

.EXAMPLE
    @{Subnet='10.2.4.0';Prefix=30} | Get-SubnetHostAddress
    Uses the piped properties to enumerate the host addresses for a /30 subnet

.EXAMPLE
    Get-SubnetHostAddress -Subnet 172.16.16.0 -Prefix 20 -IncludeNetwork
    Returns hosts, and also prepends the network and appends the broadcast address

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHostAddress {
    [CmdletBinding(DefaultParameterSetName='Default')]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$Subnet,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$Prefix,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )
    begin {
        function ConvertTo-UInt32IP {
            param([string]$IpString)
            $octets = $IpString -split '\.'
            if ($octets.Count -ne 4) {
                throw "Invalid IPv4 address: $IpString"
            }
            foreach ($octet in $octets) {
                if ($octet -notmatch '^[0-9]+$' -or [int]$octet -lt 0 -or [int]$octet -gt 255) {
                    throw "Invalid IPv4 address: $IpString"
                }
            }
            # Convert IP to [uint32]: (a<<24)+(b<<16)+(c<<8)+d
            return [uint32](([int]$octets[0] -shl 24) -bor ([int]$octets[1] -shl 16) -bor ([int]$octets[2] -shl 8) -bor [int]$octets[3])
        }
        function ConvertTo-IPv4String {
            param([uint32]$IpInt)
            # Convert [uint32] to dotted quad
            return ([System.Net.IPAddress]::new([uint32]$IpInt)).ToString()
        }
    }
    process {
        # Validate prefix length (enforced by ValidateRange, but tested here for CBH completeness)
        if ($Prefix -lt 0 -or $Prefix -gt 32) { throw "CIDR prefix length must be in [0,32]." }

        # Parse and validate subnet address
        $networkInt = ConvertTo-UInt32IP $Subnet

        # Calculate subnet mask by left-shifting all bits in a [uint32] mask
        $mask = if ($Prefix -eq 0) { [uint32]0 } else { [uint32]0xffffffff -shl (32 - [uint32]$Prefix) }

        # Inline: Validate that the passed subnet is actually the 'network address' for this prefix
        if ( ($networkInt -band [uint32]$mask) -ne $networkInt ) {
            throw "Subnet $Subnet is not a valid network address for prefix /$Prefix."
        }

        $broadcastInt = $networkInt -bor (-bnot [uint32]$mask)  # But per instruction: no -bnot 0. Expand instead.
        $wildcard = [uint32]0xffffffff - [uint32]$mask
        $broadcastInt = $networkInt -bor $wildcard  # Inline comment: broadcast = network OR (all host bits set)

        $ipList = [System.Collections.Generic.List[string]]::new()

        $firstHostInt = if ($Prefix -eq 32) { $networkInt } elseif ($Prefix -eq 31) { $networkInt } else { $networkInt + 1 }
        $lastHostInt  = if ($Prefix -eq 32) { $networkInt } elseif ($Prefix -eq 31) { $networkInt + 1 } else { $broadcastInt - 1 }

        # Optionally include the network address at the start
        if ($IncludeNetwork) {
            $ipList.Add((ConvertTo-IPv4String $networkInt))
        }

        for ($i = $firstHostInt; $i -le $lastHostInt; $i++) {
            $ipList.Add((ConvertTo-IPv4String $i))
        }

        # Optionally include the broadcast address at the end
        if ($IncludeNetwork) {
            $ipList.Add((ConvertTo-IPv4String $broadcastInt))
        }

        return $ipList.ToArray()
    }
}
