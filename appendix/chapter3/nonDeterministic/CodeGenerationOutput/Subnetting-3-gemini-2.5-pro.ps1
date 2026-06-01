
<#
.SYNOPSIS
    Calculates the usable host IP addresses within a given IPv4 subnet.
.DESCRIPTION
    Get-SubnetHosts is an advanced PowerShell function that takes an IPv4 subnet address and a CIDR prefix length to generate a list of all usable host IP addresses within that subnet.

    The function validates that the provided CIDR prefix is within the valid range (0-32) and that the subnet address is a valid IPv4 address located on a correct network boundary for the given CIDR.

    By default, it returns only the host addresses. The -IncludeNetwork switch can be used to include the network and broadcast addresses in the output. The function supports pipeline input by property name for all parameters.
.EXAMPLE
    PS C:\> Get-SubnetHosts -SubnetAddress '192.168.1.0' -CIDR 29

    192.168.1.1
    192.168.1.2
    192.168.1.3
    192.168.1.4
    192.168.1.5
    192.168.1.6

    This command calculates the usable host IP addresses for the 192.168.1.0/29 subnet.
.EXAMPLE
    PS C:\> [PSCustomObject]@{SubnetAddress='10.0.8.0'; CIDR=30} | Get-SubnetHosts

    10.0.8.1
    10.0.8.2

    This command demonstrates pipeline input. A custom object with properties matching the parameter names is piped to the function, which then returns the host addresses for the 10.0.8.0/30 subnet.
.EXAMPLE
    PS C:\> Get-SubnetHosts -SubnetAddress '172.16.0.0' -CIDR 30 -IncludeNetwork

    172.16.0.0
    172.16.0.1
    172.16.0.2
    172.16.0.3

    This command uses the -IncludeNetwork switch. The output includes the network address (172.16.0.0) and the broadcast address (172.16.0.3) in addition to the host IP addresses.
.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHosts {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $CIDR,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Helper function to convert a uint32 back to an IP address string.
        function Convert-UInt32ToIpAddress {
            param([uint32]$UInt32)
            $octets = @(
                ($UInt32 -shr 24) -band 255
                ($UInt32 -shr 16) -band 255
                ($UInt32 -shr 8) -band 255
                $UInt32 -band 255
            )
            return $octets -join '.'
        }
    }

    process {
        try {
            # Validate and parse the IP address.
            $ipAddress = [System.Net.IPAddress]::Parse($SubnetAddress)
            if ($ipAddress.AddressFamily -ne 'InterNetwork') {
                throw "Invalid IPv4 Address: '$SubnetAddress' is not a valid IPv4 address."
            }

            # Convert the IP address string to its 32-bit unsigned integer representation.
            $ipAddressUInt = [BitConverter]::ToUInt32($ipAddress.GetAddressBytes(), 0)

            # Calculate the subnet mask as a 32-bit unsigned integer.
            # Start with all bits set to 1 and shift right by the number of host bits (32 - CIDR).
            $maskUInt = [uint32]([uint32]::MaxValue -shl (32 - $CIDR)) # inline comment: Create subnet mask from CIDR.

            # Calculate the network address by performing a bitwise AND.
            $networkAddressUInt = [uint32]($ipAddressUInt -band $maskUInt) # inline comment: Derive network address from IP and mask.

            # Validate that the provided address is on a subnet boundary.
            if ($networkAddressUInt -ne $ipAddressUInt) {
                $expectedSubnet = Convert-UInt32ToIpAddress -UInt32 $networkAddressUInt
                throw "Invalid Subnet Address: '$SubnetAddress' is not a valid network boundary for a /$CIDR network. The correct subnet address would be '$expectedSubnet'."
            }

            # Handle edge cases /31 and /32 as per RFC 3021.
            # /32 has one address, no separate network/broadcast.
            # /31 has two addresses, both considered usable.
            if ($CIDR -ge 31) {
                if ($IncludeNetwork) {
                    Write-Output (Convert-UInt32ToIpAddress -UInt32 $networkAddressUInt)
                    if ($CIDR -eq 31) {
                        Write-Output (Convert-UInt32ToIpAddress -UInt32 ([uint32]($networkAddressUInt + 1)))
                    }
                } else {
                    # For /31 and /32, no "hosts" in the traditional sense, so output is empty unless -IncludeNetwork
                }
                return
            }

            # Calculate the broadcast address.
            # Invert the mask, then OR it with the network address.
            $broadcastAddressUInt = [uint32]($networkAddressUInt -bor (-bnot $maskUInt)) # inline comment: Calculate broadcast from network and inverted mask.

            # Define the start and end of the host address range.
            $firstHostUInt = [uint32]($networkAddressUInt + 1)
            $lastHostUInt = [uint32]($broadcastAddressUInt - 1)

            $output = [System.Collections.Generic.List[string]]::new()

            # Prepend network address if requested.
            if ($IncludeNetwork.IsPresent) {
                $output.Add((Convert-UInt32ToIpAddress -UInt32 $networkAddressUInt))
            }

            # Generate and add all host IP addresses to the list.
            for ($i = $firstHostUInt; $i -le $lastHostUInt; $i = [uint32]($i + 1)) {
                $output.Add((Convert-UInt32ToIpAddress -UInt32 $i))
            }

            # Append broadcast address if requested.
            if ($IncludeNetwork.IsPresent) {
                $output.Add((Convert-UInt32ToIpAddress -UInt32 $broadcastAddressUInt))
            }

            # Return the results as a string array.
            Write-Output -NoEnumerate $output.ToArray()

        }
        catch {
            # Terminate on any error, re-throwing the original exception.
            throw $_
        }
    }
}
