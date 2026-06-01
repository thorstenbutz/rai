<#
.SYNOPSIS
Generates all usable host IP addresses for a given IPv4 subnet.

.DESCRIPTION
This function returns a list of all host IP addresses in an IPv4 subnet, excluding the network and broadcast addresses by default. It validates input for correct IPv4 format, CIDR prefix (0-32), and ensures the subnet address aligns with the network boundary. Use -IncludeNetwork to add the network and broadcast addresses in the output array.

.EXAMPLE
Get-SubnetHost -SubnetAddress '192.168.10.0' -PrefixLength 24

Returns host addresses for 192.168.10.0/24, excluding network & broadcast.

.EXAMPLE
@{SubnetAddress='10.0.8.0';PrefixLength=21} | Get-SubnetHost

Pipeline example using property names.

.EXAMPLE
Get-SubnetHost -SubnetAddress 172.16.100.0 -PrefixLength 30 -IncludeNetwork

Returns all 172.16.100.0/30 addresses, including network and broadcast.

.LINK
https://www.rfc-editor.org/rfc/rfc950
.LINK
https://www.rfc-editor.org/rfc/rfc1878
.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32 {
            param([string]$IPAddress)
            # Use System.Net.IPAddress to parse and reverse byte order for integer arithmetic
            $bytes = [System.Net.IPAddress]::Parse($IPAddress).GetAddressBytes()
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bytes)
            }
            return [BitConverter]::ToUInt32($bytes, 0)
        }
        function ConvertTo-IPv4 {
            param([uint32]$IntIP)
            # Convert back to IPv4 string
            $bytes = [BitConverter]::GetBytes($IntIP)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($bytes)
            }
            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }
    }
    process {
        # Validate IPv4 address format
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "'$SubnetAddress' is not a valid IPv4 address."
        }
        
        # Reject non-IPv4 family
        $ipObj = [System.Net.IPAddress]::Parse($SubnetAddress)
        if ($ipObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Only IPv4 addresses are supported."
        }

        # Calculate mask: shift 1 to leftmost, then shift remaining to create mask
        $mask = $PrefixLength -eq 0 ? 0u : ((0xffffffffu) -shl (32 - $PrefixLength)) -shr (32 - $PrefixLength)
        # Explanation: left shift 0xffffffff by prefix deficit, then right shift it back

        # Get as uint32
        $ipInt = ConvertTo-UInt32 $SubnetAddress
        $networkInt = $ipInt -band $mask # Calculate network address
        if ($ipInt -ne $networkInt) {
            throw "SubnetAddress $SubnetAddress does not match network boundary for /$PrefixLength."
        }
        $broadcastInt = $networkInt -bor (-bnot [uint32]$mask) # Calculate broadcast address

        $results = @()
        if ($IncludeNetwork) {
            $results += ConvertTo-IPv4 $networkInt
        }

        $start = if ($PrefixLength -eq 32) { $networkInt } else { $networkInt + 1u } # Host range starts after network address
        $end   = if ($PrefixLength -eq 31) { $broadcastInt } elseif ($PrefixLength -eq 32) { $networkInt } else { $broadcastInt - 1u } # Host range ends before broadcast

        if ($PrefixLength -lt 31) {
            for ($i = $start; $i -le $end; $i++) {
                $results += ConvertTo-IPv4 $i
            }
        }
        elseif ($PrefixLength -eq 31) {
            # Both addresses are usable hosts in /31 per RFC 3021
            $results += ConvertTo-IPv4 $networkInt
            $results += ConvertTo-IPv4 $broadcastInt
        }
        elseif ($PrefixLength -eq 32) {
            # Single host
            $results += ConvertTo-IPv4 $networkInt
        }

        if ($IncludeNetwork) {
            $results += ConvertTo-IPv4 $broadcastInt
        }
        
        return $results
    }
}
