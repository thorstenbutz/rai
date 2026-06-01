<#
.SYNOPSIS
    Calculates all usable host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    Get-SubnetHosts is an advanced PowerShell function that takes an IPv4 subnet address and a CIDR prefix length to generate a list of all valid host IP addresses within that subnet.

    The function validates the provided subnet address and CIDR prefix. It ensures that the prefix is within the valid 0-32 range and that the provided address is a valid IPv4 address and a true network address for that prefix (i.e., all host bits are zero).

    By default, it returns only the usable host IP addresses. The -IncludeNetwork switch can be used to include the network (base) address and the broadcast address in the output array.

    The function supports pipeline input by property name for the SubnetAddress and CidrPrefix parameters.

.EXAMPLE
    PS D:\> Get-SubnetHosts -SubnetAddress '192.168.1.0' -CidrPrefix 29

    192.168.1.1
    192.168.1.2
    192.168.1.3
    192.168.1.4
    192.168.1.5
    192.168.1.6

    This command calculates the usable host IP addresses for the 192.168.1.0/29 subnet.

.EXAMPLE
    PS D:\> [PSCustomObject]@{SubnetAddress='10.0.0.240'; CidrPrefix=30} | Get-SubnetHosts

    10.0.0.241
    10.0.0.242

    This command demonstrates pipeline input. A custom object with properties matching the parameter names is piped to the function, which then calculates the hosts for the 10.0.0.240/30 subnet.

.EXAMPLE
    PS D:\> Get-SubnetHosts -SubnetAddress 172.16.0.0 -CidrPrefix 22 -IncludeNetwork

    172.16.0.0
    172.16.0.1
    ...
    172.16.3.254
    172.16.3.255

    This command calculates all IP addresses for the 172.16.0.0/22 subnet, including the network address (172.16.0.0) at the beginning and the broadcast address (172.16.3.255) at the end of the output array.

.LINK
    https://www.rfc-editor.org/rfc/rfc950.html
.LINK
    https://www.rfc-editor.org/rfc/rfc1878.html
.LINK
    https://www.rfc-editor.org/rfc/rfc4632.html
#>
function Get-SubnetHosts {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        # The IPv4 subnet address (e.g., '192.168.0.0'). Must be a valid network boundary address for the given CIDR prefix.
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SubnetAddress,

        # The CIDR prefix length (e.g., 24). Must be an integer between 0 and 32.
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$CidrPrefix,

        # If specified, includes the network and broadcast addresses in the output array.
        [Parameter(Mandatory = $false)]
        [switch]$IncludeNetwork
    )

    begin {
        # Create a reusable IPAddress object for validation
        $ipAddressInstance = [System.Net.IPAddress]::new(0)
    }

    process {
        try {
            # Validate that SubnetAddress is a valid IPv4 string and parse it.
            if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddressInstance)) {
                throw "Invalid IPv4 Address: '$SubnetAddress' is not a valid IPv4 address."
            }

            # Convert the IP address to its 32-bit unsigned integer representation.
            $networkAddressBytes = $ipAddressInstance.GetAddressBytes()
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($networkAddressBytes)
            }
            [uint32]$networkAddressUInt = [System.BitConverter]::ToUInt32($networkAddressBytes, 0) # Bitwise math operand

            # Calculate the subnet mask from the CIDR prefix.
            [uint32]$maskUInt = [uint32]0 # Bitwise math operand
            if ($CidrPrefix -gt 0) {
                # $maskUInt = ([uint32]::MaxValue) << (32 - $CidrPrefix)
                $maskUInt = ([uint32]4294967295) -shl (32 - $CidrPrefix) # Bitwise math: Left-shift max value to create the mask
            }

            # Validate that the provided SubnetAddress is a valid network boundary address.
            # $calculatedNetworkAddress = $networkAddressUInt -band $maskUInt
            [uint32]$calculatedNetworkAddress = [uint32]($networkAddressUInt) -band ([uint32]$maskUInt) # Bitwise math: Isolate network portion of the input address
            if ($calculatedNetworkAddress -ne $networkAddressUInt) {
                $expectedAddressBytes = [System.BitConverter]::GetBytes($calculatedNetworkAddress)
                if ([System.BitConverter]::IsLittleEndian) {
                    [System.Array]::Reverse($expectedAddressBytes)
                }
                $expectedAddress = [System.Net.IPAddress]::new($expectedAddressBytes).ToString()
                throw "Invalid Subnet Address: '$SubnetAddress' is not a valid network boundary for a /$CidrPrefix prefix. The correct network address is '$expectedAddress'."
            }

            # Determine the range of addresses to generate.
            # Start is the network address itself.
            [uint32]$startAddressUInt = $networkAddressUInt # Bitwise math operand

            # Broadcast address is the network address plus the inverted mask.
            # $broadcastAddressUInt = $networkAddressUInt -bor (-bnot $maskUInt)
            [uint32]$broadcastAddressUInt = ([uint32]$networkAddressUInt) -bor (([uint32]$maskUInt) -bxor ([uint32]4294967295)) # Bitwise math: Calculate the broadcast address

            # For /31 and /32, there are no "usable" hosts in the traditional sense.
            # RFC 3021 defines /31 for point-to-point links. Here, we follow the simple model.
            # If -IncludeNetwork is off, a /31 or /32 will produce no output.
            $firstHostUInt = if ($CidrPrefix -lt 31) { $startAddressUInt + 1 } else { $startAddressUInt }
            $lastHostUInt = if ($CidrPrefix -lt 31) { $broadcastAddressUInt - 1 } else { $broadcastAddressUInt }

            $addresses = [System.Collections.Generic.List[string]]::new()

            # Prepend the network address if requested.
            if ($IncludeNetwork.IsPresent) {
                $addressBytes = [System.BitConverter]::GetBytes($startAddressUInt)
                if ([System.BitConverter]::IsLittleEndian) {
                    [System.Array]::Reverse($addressBytes)
                }
                $addresses.Add(([System.Net.IPAddress]::new($addressBytes)).ToString())
            }
            
            # Generate the host addresses. Loop from the first host to the last host.
            # For prefixes >= /31, this loop might not run if -IncludeNetwork is false, which is correct.
            if($lastHostUInt -ge $firstHostUInt) {
                for ([uint32]$i = $firstHostUInt; $i -le $lastHostUInt; $i++) {
                    $addressBytes = [System.BitConverter]::GetBytes($i)
                    if ([System.BitConverter]::IsLittleEndian) {
                        [System.Array]::Reverse($addressBytes)
                    }
                    $addresses.Add(([System.Net.IPAddress]::new($addressBytes)).ToString())
                }
            }

            # Append the broadcast address if requested, ensuring it's not the same as the network address (for /32).
            if ($IncludeNetwork.IsPresent -and $CidrPrefix -lt 32) {
                $addressBytes = [System.BitConverter]::GetBytes($broadcastAddressUInt)
                if ([System.BitConverter]::IsLittleEndian) {
                    [System.Array]::Reverse($addressBytes)
                }
                $addresses.Add(([System.Net.IPAddress]::new($addressBytes)).ToString())
            }
            
            # Output the results to the pipeline as a string array.
            $addresses.ToArray()

        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
