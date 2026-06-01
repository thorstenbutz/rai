function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates host IP addresses from an IPv4 subnet.

    .DESCRIPTION
        Calculates and returns all valid host IP addresses within the specified IPv4 subnet.
        By default, excludes the network and broadcast addresses. Use -IncludeNetwork to include them.
        
        Validates that the subnet address matches the network boundary for the given CIDR prefix length.
        Uses bitwise operations to calculate subnet boundaries and enumerate hosts.

    .PARAMETER SubnetAddress
        The IPv4 subnet address in dotted-decimal notation (e.g., "192.168.1.0").
        Must match the network boundary for the specified CIDR prefix length.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32). Determines the subnet mask and number of hosts.

    .PARAMETER IncludeNetwork
        When specified, includes the network address at the beginning and broadcast address at the end of the output.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress "192.168.1.0" -PrefixLength 29
        
        Returns host addresses: 192.168.1.1 through 192.168.1.6 (excludes .0 and .7)

    .EXAMPLE
        [PSCustomObject]@{SubnetAddress="10.0.0.0"; PrefixLength=30} | Get-SubnetHost
        
        Returns host addresses from pipeline input: 10.0.0.1 and 10.0.0.2

    .EXAMPLE
        Get-SubnetHost -SubnetAddress "172.16.0.0" -PrefixLength 24 -IncludeNetwork
        
        Returns all 256 addresses including network (172.16.0.0) and broadcast (172.16.0.255)

    .LINK
        https://tools.ietf.org/html/rfc950

    .LINK
        https://tools.ietf.org/html/rfc1878

    .LINK
        https://tools.ietf.org/html/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 address format
        $ipObject = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipObject)) {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        # Ensure it's IPv4 (not IPv6)
        if ($ipObject.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4: $SubnetAddress"
        }

        # Convert IP address to uint32 (network byte order to host byte order)
        $ipBytes = $ipObject.GetAddressBytes()
        [Array]::Reverse($ipBytes)
        $ipUint32 = [System.BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate subnet mask as uint32
        $subnetMask = [uint32]0
        if ($PrefixLength -gt 0) {
            # Create mask by shifting: (2^32 - 1) << (32 - PrefixLength)
            $subnetMask = [uint32]([uint32]::MaxValue -shl (32 - $PrefixLength))
        }

        # Calculate network address by ANDing IP with subnet mask
        $networkUint32 = [uint32]($ipUint32 -band $subnetMask)

        # Validate that provided address matches network boundary
        if ($ipUint32 -ne $networkUint32) {
            throw "Subnet address $SubnetAddress does not match network boundary for /$PrefixLength. Expected: $([System.Net.IPAddress]::new([System.BitConverter]::GetBytes([uint32]$networkUint32) | ForEach-Object { [Array]::Reverse($_); $_ }).ToString())"
        }

        # Calculate broadcast address by ORing network address with inverted mask
        $invertedMask = [uint32]($subnetMask -bxor [uint32]::MaxValue)
        $broadcastUint32 = [uint32]($networkUint32 -bor $invertedMask)

        # Determine start and end addresses for enumeration
        $startAddress = $networkUint32
        $endAddress = $broadcastUint32

        if (-not $IncludeNetwork) {
            # Exclude network and broadcast addresses for host-only enumeration
            $startAddress = [uint32]($networkUint32 + [uint32]1)
            $endAddress = [uint32]($broadcastUint32 - [uint32]1)
        }

        # Generate array of IP addresses
        $results = @()
        
        for ($current = $startAddress; $current -le $endAddress; $current = [uint32]($current + [uint32]1)) {
            # Convert uint32 back to IP address (host byte order to network byte order)
            $currentBytes = [System.BitConverter]::GetBytes([uint32]$current)
            [Array]::Reverse($currentBytes)
            $currentIP = [System.Net.IPAddress]::new($currentBytes)
            
            # Add string representation to results
            $results += $currentIP.ToString()
        }

        # Return string array
        return $results
    }
}
