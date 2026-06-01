<#
.SYNOPSIS
Calculates the usable host addresses for an IPv4 subnet.

.DESCRIPTION
This function takes an IPv4 subnet address and a CIDR prefix length, validates the inputs, and calculates
all usable host addresses within the subnet. It excludes the network and broadcast addresses unless the
-IncludeNetwork switch is used.

This implementation adheres to RFC 950, RFC 1878, and RFC 4632 for subnet calculations.

.EXAMPLE
Get-UsableHostAddresses -SubnetAddress "192.168.1.0" -PrefixLength 24

Returns all usable host addresses in the 192.168.1.0/24 subnet.

.EXAMPLE
[PSCustomObject]@{ SubnetAddress = "192.168.1.128"; PrefixLength = 25 } | Get-UsableHostAddresses

Calculates usable host addresses from pipeline input.

.EXAMPLE
Get-UsableHostAddresses -SubnetAddress "10.0.0.0" -PrefixLength 8 -IncludeNetwork

Returns all host addresses, including the network and broadcast addresses, in the 10.0.0.0/8 subnet.

.LINK
https://tools.ietf.org/html/rfc950
https://tools.ietf.org/html/rfc1878
https://tools.ietf.org/html/rfc4632
#>
function Get-UsableHostAddresses {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern("^((25[0-5]|2[0-4][0-9]|[0-1]?[0-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|[0-1]?[0-9]?[0-9])$")]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [switch]$IncludeNetwork
    )
    begin {
        # Helper function to convert a dotted-decimal IP to a 32-bit integer
        function ConvertTo-UInt32 {
            param ([string]$IPAddress)
            return ([uint32][System.Net.IPAddress]::Parse($IPAddress).Address)
        }

        # Helper function to convert a 32-bit integer to a dotted-decimal IP
        function ConvertTo-IPString {
            param ([uint32]$IPAddress)
            return ([System.Net.IPAddress]::new($IPAddress)).ToString()
        }

        # Precompute the subnet mask and important derived values
        $SubnetMask = -shl 32 -shr $PrefixLength # Subnet mask in integer form
        $NetworkInt = (ConvertTo-UInt32 -IPAddress $SubnetAddress) -band $SubnetMask # Network address
        if ((ConvertTo-UInt32 -IPAddress $SubnetAddress) -ne $NetworkInt) {
            throw "Specified address $SubnetAddress is not the network boundary for /$PrefixLength"
        }
        $BroadcastInt = $NetworkInt -bor (-bnot $SubnetMask) # Broadcast address
    }
    process {
        $Results = @()

        # Iterate through all usable host addresses (excluding network and broadcast)
        for ($CurrentInt = $NetworkInt + 1; $CurrentInt -lt $BroadcastInt; $CurrentInt++) {
            $Results += ConvertTo-IPString -IPAddress $CurrentInt
        }

        # Include network and broadcast if requested
        if ($IncludeNetwork.IsPresent) {
            $Results = @(
                ConvertTo-IPString -IPAddress $NetworkInt
            ) + $Results + @(
                ConvertTo-IPString -IPAddress $BroadcastInt
            )
        }

        $Results
    }
}