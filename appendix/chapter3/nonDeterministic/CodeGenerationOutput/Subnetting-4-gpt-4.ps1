<#
.SYNOPSIS
    Returns the usable host addresses in an IPv4 subnet.

.DESCRIPTION
    This advanced function calculates all valid host addresses within a specified IPv4 subnet, excluding the network and broadcast addresses by default. Optionally, with the -IncludeNetwork switch, the boundary addresses can be included in the output. Addresses are returned as strings via the [System.Net.IPAddress]::ToString() method.

.EXAMPLE
    Get-SubnetHost -Subnet '192.168.1.0' -PrefixLength 24
    Returns usable host addresses for the 192.168.1.0/24 subnet.

.EXAMPLE
    @{Subnet='10.0.0.0'; PrefixLength=30} | Get-SubnetHost
    Uses pipeline input by property name to process subnet details.

.EXAMPLE
    Get-SubnetHost -Subnet '172.16.0.0' -PrefixLength 16 -IncludeNetwork
    Returns all addresses in the 172.16.0.0/16 subnet including network and broadcast.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
    https://datatracker.ietf.org/doc/html/rfc1878
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Subnet,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32IP {
            param([string]$Address)
            # Parse IPv4 string and convert to [uint32] number
            $bytes = [System.Net.IPAddress]::Parse($Address).GetAddressBytes()
            if ($bytes.Length -ne 4) { throw "Only IPv4 supported." }
            return [uint32]($bytes[0] -shl 24 -bor $bytes[1] -shl 16 -bor $bytes[2] -shl 8 -bor $bytes[3])
        }

        function ConvertTo-IPv4String {
            param([uint32]$Address)
            $b1 = ($Address -shr 24) -band 0xFF
            $b2 = ($Address -shr 16) -band 0xFF
            $b3 = ($Address -shr 8) -band 0xFF
            $b4 = $Address -band 0xFF
            return ([System.Net.IPAddress]::new(($b1, $b2, $b3, $b4))).ToString()
        }
    }

    process {
        try {
            # Validate prefix
            if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
                throw "PrefixLength must be from 0 to 32."
            }

            # Validate IPv4 format
            try {
                $subnetIP = [System.Net.IPAddress]::Parse($Subnet)
                if ($subnetIP.AddressFamily -ne 'InterNetwork') { throw }
            } catch { throw "Invalid IPv4 address: $Subnet" }

            # Calculate subnet mask as [uint32].
            $mask = if ($PrefixLength -eq 0) { [uint32]0 } else { [uint32]0xFFFFFFFF -shl (32 - $PrefixLength) }
            # Inline comment: 0xFFFFFFFF is 32 bits set, left-shift zeroes bits for host part

            # Convert subnet to [uint32] and mask
            $subnetUInt32 = ConvertTo-UInt32IP $Subnet
            $networkAddress = $subnetUInt32 -band $mask # Inline: Ensures address is network boundary
            if ($subnetUInt32 -ne $networkAddress) {
                throw "Subnet address $Subnet does not match network boundary for prefix /$PrefixLength."
            }

            $broadcastAddress = $networkAddress -bor ([uint32]0xFFFFFFFF - $mask) # Inline: host bits all 1s

            $hostAddresses = @()
            $first = $networkAddress + 1
            $last = $broadcastAddress - 1
            
            if ($PrefixLength -eq 32) {
                # Single host subnet
                if ($IncludeNetwork) {
                    $hostAddresses = ,(ConvertTo-IPv4String $networkAddress)
                } else {
                    $hostAddresses = @()
                }
            } elseif ($PrefixLength -eq 31) {
                # RFC 3021: only two addresses, both usable
                if ($IncludeNetwork) {
                    $hostAddresses += ConvertTo-IPv4String $networkAddress
                }
                $hostAddresses += ConvertTo-IPv4String ($networkAddress + 1)
                if ($IncludeNetwork) {
                    # Both addresses included already
                }
            } else {
                # Add usable hosts (exclude network/broadcast)
                for ($addr = $first; $addr -le $last; $addr++) {
                    $hostAddresses += ConvertTo-IPv4String $addr
                }
                if ($IncludeNetwork) {
                    $hostAddresses = ,(ConvertTo-IPv4String $networkAddress) + $hostAddresses + (ConvertTo-IPv4String $broadcastAddress)
                }
            }
            return $hostAddresses
        } catch {
            throw $_
        }
    }
}
