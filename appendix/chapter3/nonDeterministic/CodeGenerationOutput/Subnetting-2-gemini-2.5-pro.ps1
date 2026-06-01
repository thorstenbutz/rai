
#requires -Version 5.1
<#
.SYNOPSIS
    Calculates the usable host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    This advanced function takes an IPv4 subnet address and a CIDR prefix length to calculate the range of IP addresses.
    It returns a string array of all usable host IP addresses within that subnet.
    The function validates that the provided address is a valid IPv4 address and that it corresponds to the network boundary for the given CIDR prefix.
    It supports pipeline input for batch processing.

.EXAMPLE
    PS C:\> Get-SubnetHost -SubnetAddress '192.168.1.0' -CidrPrefix 29

    192.168.1.1
    192.168.1.2
    192.168.1.3
    192.168.1.4
    192.168.1.5
    192.168.1.6

    This example calculates and displays the six usable host IP addresses for the 192.168.1.0/29 subnet.

.EXAMPLE
    PS C:\> @{ SubnetAddress='10.0.2.0'; CidrPrefix=28 } | Get-SubnetHost

    10.0.2.1
    10.0.2.2
    ...
    10.0.2.13
    10.0.2.14

    This example demonstrates pipeline input. A hash table is piped to the function, which automatically binds the properties to the corresponding parameters and returns the 14 usable host IPs for the 10.0.2.0/28 subnet.

.EXAMPLE
    PS C:\> Get-SubnetHost -SubnetAddress 172.16.30.0 -CidrPrefix 24 -IncludeNetwork

    172.16.30.0
    172.16.30.1
    ...
    172.16.30.254
    172.16.30.255

    This example uses the -IncludeNetwork switch. The output includes the network address (172.16.30.0) at the beginning and the broadcast address (172.16.30.255) at the end of the returned list.

.LINK
    https://www.rfc-editor.org/rfc/rfc950.html
.LINK
    https://www.rfc-editor.org/rfc/rfc1878.html
.LINK
    https://www.rfc-editor.org/rfc/rfc4632.html
#>
function Get-SubnetHost {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefix,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Helper function to convert a UInt32 back to an IPAddress object.
        function Convert-UInt32ToIPAddress {
            param($UInt32)
            $Octets = [byte[]]::new(4)
            $Octets[0] = ($UInt32 -shr 24) -band 0xFF
            $Octets[1] = ($UInt32 -shr 16) -band 0xFF
            $Octets[2] = ($UInt32 -shr 8) -band 0xFF
            $Octets[3] = $UInt32 -band 0xFF
            return [System.Net.IPAddress]::new($Octets)
        }
    }

    process {
        # Validate the input string is a valid IPv4 Address
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'. Please provide a valid IPv4 address string."
        }

        # Cast the IPv4 address string to an IPAddress object and then get its address bytes.
        $IpAddressBytes = ([System.Net.IPAddress]$SubnetAddress).GetAddressBytes()
        # Reverse the byte array for correct integer representation (network byte order to host byte order)
        [System.Array]::Reverse($IpAddressBytes)
        # Convert the 4-byte array into a single 32-bit unsigned integer.
        $IpAsUInt = [System.BitConverter]::ToUInt32($IpAddressBytes, 0)

        # Calculate the subnet mask as a 32-bit unsigned integer.
        # Create a 64-bit number with 32 ones, then shift right to create the mask.
        $MaskAsUInt = [System.Convert]::ToUInt32((0xFFFFFFFFL -shl (32 - $CidrPrefix)) -band 0xFFFFFFFF)

        # Verify that the provided address is a true subnet boundary address.
        # This is done by checking if the host portion of the address is all zeros.
        if (($IpAsUInt -band $MaskAsUInt) -ne $IpAsUInt) {
            $CorrectSubnet = Convert-UInt32ToIPAddress -UInt32 ($IpAsUInt -band $MaskAsUInt)
            throw "The address '$SubnetAddress' is not a valid subnet boundary for a /$CidrPrefix network. The correct subnet address would be '$CorrectSubnet'."
        }

        # Calculate the network and broadcast addresses as UInt32.
        $NetworkAddressUInt = $IpAsUInt
        # Calculate the broadcast address by inverting the mask and OR'ing it with the network address.
        $BroadcastAddressUInt = $NetworkAddressUInt -bor (-bnot $MaskAsUInt)

        # Determine the start and end of the address range to be output.
        # For /31 and /32, special handling is not strictly required by the loop logic,
        # but the conceptual start/end points change.
        $FirstHostUInt = if ($CidrPrefix -ge 31) { $NetworkAddressUInt } else { $NetworkAddressUInt + 1 }
        $LastHostUInt = if ($CidrPrefix -ge 31) { $BroadcastAddressUInt } else { $BroadcastAddressUInt - 1 }
        
        # Prepend the network address to the output if requested.
        if ($IncludeNetwork.IsPresent) {
            (Convert-UInt32ToIPAddress -UInt32 $NetworkAddressUInt).ToString()
        }

        # Loop from the first host to the last host, converting each back to a string.
        # The check ensures we don't loop if the range is invalid (e.g., first > last).
        if($LastHostUInt -ge $FirstHostUInt){
            for ($i = $FirstHostUInt; $i -le $LastHostUInt; $i++) {
                (Convert-UInt32ToIPAddress -UInt32 $i).ToString()
            }
        }

        # Append the broadcast address to the output if requested.
        # Avoids duplicating the network address for /31 and /32 subnets.
        if ($IncludeNetwork.IsPresent -and $NetworkAddressUInt -ne $BroadcastAddressUInt) {
            (Convert-UInt32ToIPAddress -UInt32 $BroadcastAddressUInt).ToString()
        }
    }
}
