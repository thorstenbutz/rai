function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates a list of usable host IP addresses within an IPv4 subnet.

    .DESCRIPTION
        Get-SubnetHost calculates and returns all valid host IP addresses for a given IPv4 subnet
        specified by its network address and CIDR prefix length. By default, it excludes the network
        and broadcast addresses, returning only usable host addresses. Use the -IncludeBoundaries
        switch to include network and broadcast addresses in the output.

        The function validates that the IPv4 address is well-formed, the CIDR prefix is within valid
        range (0-32), and that the provided address represents the actual network address (not a host
        address within the subnet). Invalid input will terminate with an exception.

    .PARAMETER SubnetAddress
        The IPv4 network address in dotted-decimal notation (e.g., "192.168.1.0").
        This must be the actual network address, not a host address within the subnet.

    .PARAMETER PrefixLength
        The CIDR prefix length (subnet mask bits), ranging from 0 to 32.
        Common values: 24 (/24 = 255.255.255.0), 16 (/16 = 255.255.0.0), 8 (/8 = 255.0.0.0).

    .PARAMETER IncludeBoundaries
        When specified, includes the network address (first) and broadcast address (last)
        in the returned array of IP addresses.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29

        Returns the six usable host addresses in the 192.168.1.0/29 subnet:
        192.168.1.1, 192.168.1.2, 192.168.1.3, 192.168.1.4, 192.168.1.5, 192.168.1.6

    .EXAMPLE
        @{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHost -IncludeBoundaries

        Demonstrates pipeline input by property name with the -IncludeBoundaries switch.
        Returns all four addresses in the 10.0.0.0/30 subnet:
        10.0.0.0 (network), 10.0.0.1, 10.0.0.2, 10.0.0.3 (broadcast)

    .EXAMPLE
        Import-Csv subnets.csv | Get-SubnetHost

        Processes multiple subnets from a CSV file containing 'SubnetAddress' and 'PrefixLength' columns.
        Returns host addresses for each subnet in the pipeline.

    .LINK
        https://tools.ietf.org/html/rfc950

    .LINK
        https://tools.ietf.org/html/rfc1878

    .LINK
        https://tools.ietf.org/html/rfc4632

    .OUTPUTS
        System.String[]
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(Mandatory = $false)]
        [switch]$IncludeBoundaries
    )

    process {
        # Validate IPv4 address format
        $ipAddr = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddr)) {
            throw "Invalid IPv4 address format: $SubnetAddress"
        }

        # Ensure address family is IPv4
        if ($ipAddr.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: $SubnetAddress"
        }

        # Convert IP address to uint32 (network byte order to host byte order)
        $ipBytes = $ipAddr.GetAddressBytes()
        [Array]::Reverse($ipBytes)  # Convert from big-endian to little-endian
        $ipUint32 = [System.BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate subnet mask as uint32
        # Create mask by shifting: (0xFFFFFFFF << (32 - PrefixLength))
        $hostBits = 32 - $PrefixLength
        if ($hostBits -eq 32) {
            # Special case: /0 prefix has no network bits, mask is 0
            $subnetMask = [uint32]0
        } else {
            # Shift all bits left by host bits count to create mask
            $subnetMask = [uint32]0xFFFFFFFF -shl $hostBits
        }

        # Calculate network address by ANDing IP with subnet mask
        $networkUint32 = $ipUint32 -band $subnetMask

        # Validate that provided address is the actual network address
        if ($ipUint32 -ne $networkUint32) {
            throw "Address $SubnetAddress is not the network address for /$PrefixLength subnet. Expected: $(ConvertTo-IPString $networkUint32)"
        }

        # Calculate broadcast address by ORing network with inverted mask
        # Invert mask: XOR with all 1s (0xFFFFFFFF XOR mask)
        $hostMask = [uint32]0xFFFFFFFF -bxor $subnetMask
        $broadcastUint32 = $networkUint32 -bor $hostMask

        # Determine range of addresses to return
        if ($IncludeBoundaries) {
            $firstAddr = $networkUint32
            $lastAddr = $broadcastUint32
        } else {
            $firstAddr = $networkUint32 + [uint32]1  # First host (network + 1)
            $lastAddr = $broadcastUint32 - [uint32]1  # Last host (broadcast - 1)
        }

        # Generate array of IP address strings
        $results = @()
        for ($addr = $firstAddr; $addr -le $lastAddr; $addr++) {
            $results += ConvertTo-IPString -IpUint32 $addr
        }

        return $results
    }

    begin {
        # Helper function to convert uint32 to IP string
        function ConvertTo-IPString {
            param([uint32]$IpUint32)
            
            # Convert uint32 to bytes (little-endian)
            $bytes = [System.BitConverter]::GetBytes($IpUint32)
            # Reverse to big-endian (network byte order) for IPAddress
            [Array]::Reverse($bytes)
            # Create IPAddress object and return string representation
            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }
    }
}
