<#
.SYNOPSIS
    Expands an IPv4 subnet into individual host addresses.

.DESCRIPTION
    The Get-SubnetAddress function takes an IPv4 subnet address and CIDR prefix length,
    validates the input, and returns an array of all usable host addresses within the subnet.
    Optionally includes network and broadcast addresses via the -IncludeNetwork switch.
    
    All bitwise operations use [uint32] casting for type safety. The function validates
    that the provided address matches the subnet boundary for the given CIDR prefix.

.PARAMETER SubnetAddress
    IPv4 subnet address in dotted decimal notation (e.g., "192.168.1.0").
    Must be a valid IPv4 address that represents the network address for the given CIDR prefix.
    
.PARAMETER PrefixLength
    CIDR prefix length between 0 and 32, inclusive. Defines the number of network bits.
    
.PARAMETER IncludeNetwork
    Switch parameter. When specified, prepends the network address and appends the broadcast
    address to the returned string array.

.EXAMPLE
    Get-SubnetAddress -SubnetAddress "192.168.1.0" -PrefixLength 24
    
    Returns all usable host addresses from 192.168.1.1 to 192.168.1.254 as [string[]].

.EXAMPLE
    "10.0.0.0" | Get-SubnetAddress -PrefixLength 8 -IncludeNetwork
    
    Accepts subnet via pipeline, returns array with network address (10.0.0.0) first,
    then all hosts (10.0.0.1 through 10.255.255.254), then broadcast (10.255.255.255).

.EXAMPLE
    Get-SubnetAddress -SubnetAddress "172.16.0.0" -PrefixLength 30
    
    Returns only two usable hosts from a /30 subnet: 172.16.0.1 and 172.16.0.2.

.LINK
    RFC 950 - Internet Standard Subnetting Procedure
    https://tools.ietf.org/html/rfc950

.LINK
    RFC 1878 - Variable Length Subnet Table for IPv4
    https://tools.ietf.org/html/rfc1878

.LINK
    RFC 4632 - Classless Inter-domain Routing (CIDR)
    https://tools.ietf.org/html/rfc4632

#>
function Get-SubnetAddress {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        # Validate IPv4 address format and convert to [uint32]
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "Invalid IPv4 address format: '$SubnetAddress'"
        }

        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address must be IPv4 (InterNetwork): '$SubnetAddress'"
        }

        # Convert IPAddress bytes to [uint32] in network byte order (big-endian)
        $addressBytes = $ipAddress.GetAddressBytes()
        $networkUint32 = ([uint32]$addressBytes[0] -shl 24) -bor `
                         ([uint32]$addressBytes[1] -shl 16) -bor `
                         ([uint32]$addressBytes[2] -shl 8) -bor `
                         ([uint32]$addressBytes[3])

        # Calculate host mask by shifting: (1 << (32 - PrefixLength)) - 1
        $hostBits = [uint32](32 - $PrefixLength)
        $hostMask = ([uint32]1 -shl $hostBits) - [uint32]1

        # Validate that provided address is on subnet boundary: address & hostMask must equal 0
        $addressHostPortion = $networkUint32 -band $hostMask
        if ($addressHostPortion -ne [uint32]0) {
            throw "Address '$SubnetAddress' does not align to /$PrefixLength subnet boundary"
        }

        # Calculate broadcast address: network | hostMask
        $broadcastUint32 = $networkUint32 -bor $hostMask

        # Build result array
        [string[]]$result = @()

        # Add network address if requested
        if ($IncludeNetwork) {
            $result += ConvertUint32ToIPAddress -Value $networkUint32
        }

        # Calculate and add host addresses
        $hostCount = [uint32]1 -shl $hostBits
        
        # Iterate from first usable host to last usable host
        for ($i = [uint32]1; $i -lt $hostCount; $i++) {
            $hostUint32 = $networkUint32 + $i
            $result += ConvertUint32ToIPAddress -Value $hostUint32
        }

        # Add broadcast address if requested
        if ($IncludeNetwork) {
            $result += ConvertUint32ToIPAddress -Value $broadcastUint32
        }

        return $result
    }
}

<#
.SYNOPSIS
    Helper function to convert [uint32] to dotted decimal IPv4 address string.

.DESCRIPTION
    Converts a [uint32] network byte order integer to standard IPv4 dotted decimal notation
    using [System.Net.IPAddress] as required.

.PARAMETER Value
    [uint32] value in network byte order (big-endian).

#>
function ConvertUint32ToIPAddress {
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [uint32]
        $Value
    )

    # Extract octets via bitwise shift and mask, cast to [byte] for each octet
    $octet1 = [byte](([uint32]$Value -shr 24) -band [uint32]0xFF)
    $octet2 = [byte](([uint32]$Value -shr 16) -band [uint32]0xFF)
    $octet3 = [byte](([uint32]$Value -shr 8) -band [uint32]0xFF)
    $octet4 = [byte](([uint32]$Value) -band [uint32]0xFF)

    # Construct IPAddress and return string via ToString()
    $ipAddress = New-Object System.Net.IPAddress @($octet1, $octet2, $octet3, $octet4)
    return $ipAddress.ToString()
}
