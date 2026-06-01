<#
.SYNOPSIS
    Calculates the host IP addresses within a given IPv4 CIDR subnet.

.DESCRIPTION
    This function takes an IPv4 subnet address and a CIDR prefix length to calculate the range of IP addresses.
    It can return only the usable host addresses or include the network and broadcast addresses as well.
    The function validates that the provided IP address is a valid subnet boundary for the given CIDR prefix.
    It supports pipeline input by property name for easy integration into scripts.

.EXAMPLE
    PS C:\> Get-SubnetHosts -SubnetAddress 192.168.1.0 -CidrPrefix 30

    192.168.1.1
    192.168.1.2

    This command calculates the two usable host IP addresses in the /30 subnet 192.168.1.0.

.EXAMPLE
    PS C:\> @{ SubnetAddress = '10.0.0.0'; CidrPrefix = 24 } | Get-SubnetHosts -IncludeNetwork

    10.0.0.0
    10.0.0.1
    10.0.0.2
    ...
    10.0.0.254
    10.0.0.255

    This command pipes a hashtable to the function. It calculates all addresses in the 10.0.0.0/24 subnet,
    including the network (10.0.0.0) and broadcast (10.0.0.255) addresses because of the -IncludeNetwork switch.

.EXAMPLE
    PS C:\> Get-SubnetHosts -SubnetAddress 172.16.0.0 -CidrPrefix 16

    This command calculates and returns all 65,534 usable host IP addresses for the 172.16.0.0/16 subnet.
    The network (172.16.0.0) and broadcast (172.16.255.255) addresses are excluded.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
    https://datatracker.ietf.org/doc/html/rfc1878
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHosts {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        # The IPv4 subnet address (e.g., '192.168.0.0'). Must be the network address, not a host address within the subnet.
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        # The CIDR prefix length (e.g., 24). Must be an integer between 0 and 32.
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefix,

        # If specified, the output will include the network address at the beginning and the broadcast address at the end.
        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Define uint32 max value for bitwise operations.
        $UINT32_MAX = [uint32]::MaxValue
    }

    process {
        try {
            # Attempt to parse the string as a valid IP address object.
            $ipAddressObject = [System.Net.IPAddress]::Parse($SubnetAddress)

            # Ensure the provided address is an IPv4 address.
            if ($ipAddressObject.AddressFamily -ne 'InterNetwork') {
                throw "The provided IP address '$SubnetAddress' is not a valid IPv4 address."
            }

            # Convert the IP address object to its 32-bit unsigned integer representation.
            $ipAddressBytes = $ipAddressObject.GetAddressBytes()
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($ipAddressBytes)
            }
            $ipAddressUInt = [System.BitConverter]::ToUInt32($ipAddressBytes, 0)

            # Calculate the subnet mask from the CIDR prefix.
            # This creates a mask of N leading 1s by left-shifting the max uint value.
            $maskUInt = $UINT32_MAX -sh (32 - $CidrPrefix)

            # Validate that the provided address is on a subnet boundary.
            # A bitwise AND between the IP and the mask should result in the IP itself.
            $networkAddressUInt = $ipAddressUInt -band $maskUInt
            if ($networkAddressUInt -ne $ipAddressUInt) {
                $CorrectNetworkAddress = [System.Net.IPAddress]([System.BitConverter]::GetBytes($networkAddressUInt) | ForEach-Object { [System.Array]::Reverse($_); $_ }).IPAddressToString
                throw "The provided IP address '$SubnetAddress' is not a valid network address for a /$CidrPrefix subnet. Did you mean '$CorrectNetworkAddress'?"
            }

            # For /31 and /32, the concept of network/broadcast/host is special.
            # /32 is a single host, /31 is a two-host point-to-point link.
            # We treat them as having only "hosts" per RFC 3021.
            if ($CidrPrefix -ge 31) {
                $firstAddress = $networkAddressUInt
                $lastAddress = $networkAddressUInt -bor (-bnot $maskUInt)
                for ($i = $firstAddress; $i -le $lastAddress; $i++) {
                    $ipBytes = [System.BitConverter]::GetBytes($i)
                    if ([System.BitConverter]::IsLittleEndian) {
                        [System.Array]::Reverse($ipBytes)
                    }
                    $ip = [System.Net.IPAddress]::new($ipBytes)
                    $ip.ToString()
                }
                return # Exit processing for this block
            }

            # Determine the first and last IP addresses in the subnet range.
            $broadcastAddressUInt = $networkAddressUInt -bor (-bnot $maskUInt) # The broadcast address is the network address with host bits set to 1.

            $firstHostUInt = $networkAddressUInt + 1 # The first usable host is one greater than the network address.
            $lastHostUInt = $broadcastAddressUInt - 1   # The last usable host is one less than the broadcast address.

            # If -IncludeNetwork is specified, output the network and broadcast addresses.
            if ($IncludeNetwork.IsPresent) {
                $networkIpBytes = [System.BitConverter]::GetBytes($networkAddressUInt)
                if ([System.BitConverter]::IsLittleEndian) {
                    [System.Array]::Reverse($networkIpBytes)
                }
                ([System.Net.IPAddress]::new($networkIpBytes)).ToString()
            }

            # Loop through all host IPs, convert back to string format, and output.
            for ($i = $firstHostUInt; $i -le $lastHostUInt; $i++) {
                $ipBytes = [System.BitConverter]::GetBytes($i)
                if ([System.BitConverter]::IsLittleEndian) {
                    [System.Array]::Reverse($ipBytes)
                }
                $ip = [System.Net.IPAddress]::new($ipBytes)
                $ip.ToString()
            }

            if ($IncludeNetwork.IsPresent) {
                $broadcastIpBytes = [System.BitConverter]::GetBytes($broadcastAddressUInt)
                if ([System.BitConverter]::IsLittleEndian) {
                    [System.Array]::Reverse($broadcastIpBytes)
                }
                ([System.Net.IPAddress]::new($broadcastIpBytes)).ToString()
            }
        }
        catch {
            $PSCmdlet.WriteError($_)
        }
    }
}
