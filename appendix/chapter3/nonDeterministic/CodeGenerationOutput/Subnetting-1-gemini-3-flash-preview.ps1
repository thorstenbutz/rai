function Get-Ipv4SubnetHost {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 format
        [System.Net.IPAddress]$parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress) -or $parsedAddress.AddressFamily -ne 'InterNetwork') {
            throw "The address '$SubnetAddress' is not a valid IPv4 address."
        }

        # Convert IP to Big-Endian UInt32 for intuitive bitwise calculation
        [byte[]]$ipBytes = $parsedAddress.GetAddressBytes()
        if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($ipBytes) }
        [uint32]$ipUint = [BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate Subnet Mask using bitwise shift
        # No bare hex literals: [uint32]::MaxValue is used as the bit-fountain
        [uint32]$allOnes = [uint32]::MaxValue
        [uint32]$mask = 0
        if ($PrefixLength -gt 0) {
            $mask = [uint32]($allOnes -shl [uint32](32 - $PrefixLength)) # Shift 1s to the left to create mask
        }

        # Validate that the provided address is the network boundary (Network ID)
        if (($ipUint -band $mask) -ne $ipUint) { # Bitwise AND must equal original to be a boundary
            throw "The address '$SubnetAddress' is not a valid subnet boundary for a /$PrefixLength prefix."
        }

        # Calculate Broadcast Address
        # No -bnot: XOR with all-ones to flip bits
        [uint32]$wildcardMask = $mask -bxor $allOnes # Flip mask bits to get wildcard
        [uint32]$broadcastUint = $ipUint -bor $wildcardMask # Bitwise OR network with wildcard for broadcast

        [string[]]$results = @()

        # Helper to convert UInt32 back to IP string
        $ToIpString = {
            param([uint32]$uint)
            [byte[]]$bytes = [BitConverter]::GetBytes($uint)
            if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bytes) }
            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }

        # Prepend Network Address if switch is present
        if ($IncludeNetwork) {
            $results += &$ToIpString $ipUint
        }

        # Calculate Usable Host Range
        # Traditional networking: usable hosts are between Network and Broadcast
        if ($PrefixLength -lt 31) {
            [uint32]$firstHost = $ipUint + [uint32]1 # Add 1 to Network ID
            [uint32]$lastHost = $broadcastUint - [uint32]1 # Subtract 1 from Broadcast

            for ([uint32]$i = $firstHost; $i -le $lastHost; $i++) {
                $results += &$ToIpString $i
            }
        }
        elseif ($PrefixLength -eq 31) {
            # RFC 3021: /31 subnets have 2 usable IPs, no network/broadcast in traditional sense
            # But per requirements "excluding network and broadcast", /31 and /32 have no "hosts"
        }

        # Append Broadcast Address if switch is present
        if ($IncludeNetwork) {
            $results += &$ToIpString $broadcastUint
        }

        return $results
    }

    <#
    .SYNOPSIS
        Generates a list of IPv4 host addresses for a given subnet and prefix.

    .DESCRIPTION
        The Get-Ipv4SubnetHost function calculates the usable host addresses within an IPv4 subnet.
        It validates that the provided address matches the subnet boundary. It performs 
        calculations using bitwise operators on UInt32 values.

    .PARAMETER SubnetAddress
        The IPv4 network address (e.g., '192.168.1.0').

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32).

    .PARAMETER IncludeNetwork
        If specified, the output will include the Network ID as the first element 
        and the Broadcast address as the last element.

    .EXAMPLE
        Get-Ipv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29
        Returns the 6 usable host addresses for the /29 subnet.

    .EXAMPLE
        PS C:\> [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 24 } | Get-Ipv4SubnetHost
        Processes subnet parameters from the pipeline.

    .EXAMPLE
        Get-Ipv4SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork
        Returns: 172.16.0.0, 172.16.0.1, 172.16.0.2, 172.16.0.3

    .LINK
        https://datatracker.ietf.org/doc/html/rfc950
    .LINK
        https://datatracker.ietf.org/doc/html/rfc1878
    .LINK
        https://datatracker.ietf.org/doc/html/rfc4632
    #>
}
