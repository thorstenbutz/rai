<#
.SYNOPSIS
    Generates a list of host IP addresses for a given IPv4 subnet.

.DESCRIPTION
    The Get-SubnetRange cmdlet calculates and returns the range of usable host IP addresses
    for a given IPv4 subnet and CIDR prefix length. By default, it excludes the network and
    broadcast addresses. Using the -IncludeNetwork switch, the network and broadcast addresses
    can be prepended and appended to the output array.

.PARAMETER SubnetAddress
    The IPv4 subnet address (e.g., '192.168.1.0'). Must be a valid IPv4 address and must match
    the subnet boundary for the specified CIDR prefix.

.PARAMETER CIDR
    The CIDR prefix length (subnet mask bits), which must be an integer between 0 and 32 inclusive.

.PARAMETER IncludeNetwork
    If specified, the network address is prepended and the broadcast address is appended to the host range output.

.EXAMPLE
    Get-SubnetRange -SubnetAddress '192.168.1.0' -CIDR 29
    
    This example returns the usable host IP addresses in the 192.168.1.0/29 subnet:
    192.168.1.1
    192.168.1.2
    192.168.1.3
    192.168.1.4
    192.168.1.5
    192.168.1.6

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; CIDR = 30 } | Get-SubnetRange
    
    This example demonstrates pipeline input by property name, returning the host IP addresses for 10.0.0.0/30:
    10.0.0.1
    10.0.0.2

.EXAMPLE
    Get-SubnetRange -SubnetAddress '192.168.1.0' -CIDR 30 -IncludeNetwork
    
    This example demonstrates including the boundaries (network and broadcast addresses) in the output:
    192.168.1.0
    192.168.1.1
    192.168.1.2
    192.168.1.3

.LINK
    https://tools.ietf.org/html/rfc950

.LINK
    https://tools.ietf.org/html/rfc1878

.LINK
    https://tools.ietf.org/html/rfc4632
#>
function Get-SubnetRange {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true, Position = 1)]
        [ValidateRange(0, 32)]
        [int]$CIDR,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        # Initialization block if needed
    }

    process {
        # Validate CIDR range
        if ($CIDR -lt 0 -or $CIDR -gt 32) {
            throw "CIDR prefix length must be between 0 and 32."
        }

        # Validate that the IPv4 string is parsed correctly by .NET
        [System.Net.IPAddress]$ip = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Invalid IPv4 address format: '$SubnetAddress'. Must be a valid IPv4 address."
        }

        # Strict check for exactly 4 octets in dotted-decimal format to reject non-standard formats
        if ($SubnetAddress -notmatch '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$') {
            throw "Invalid IPv4 address format: '$SubnetAddress'. Must be in 4-octet dotted-decimal format (x.x.x.x)."
        }

        # Validate each octet does not exceed 255
        $octets = $SubnetAddress -split '\.'
        foreach ($octet in $octets) {
            if ([int]$octet -lt 0 -or [int]$octet -gt 255) {
                throw "Invalid IPv4 address: '$SubnetAddress'. Octets must be between 0 and 255."
            }
        }

        # Retrieve bytes of the IP address in network byte order (big-endian)
        $ipBytes = $ip.GetAddressBytes()

        # Convert IP address bytes to a single big-endian [uint32] representation.
        # Cast each operand to [uint32] and perform bitwise shift-left and bitwise-OR to assemble the IP address.
        $ipUint = [uint32](
            ([uint32]$ipBytes[0] -shl [uint32]24) -bor 
            ([uint32]$ipBytes[1] -shl [uint32]16) -bor 
            ([uint32]$ipBytes[2] -shl [uint32]8) -bor 
            [uint32]$ipBytes[3]
        )

        # Calculate Subnet Mask based on CIDR prefix length
        $mask = [uint32]0
        if ($CIDR -gt 0) {
            # Create subnet mask by shifting [uint32]::MaxValue left by (32 - CIDR) bits, casting all operands to [uint32]
            $mask = [uint32]([uint32]::MaxValue -shl [uint32]([uint32]32 - [uint32]$CIDR))
        }

        # Calculate Network Address by applying bitwise-AND between IP and mask, casting operands to [uint32]
        $networkAddressUint = [uint32]([uint32]$ipUint -band [uint32]$mask)

        # Validate that the provided IP matches the subnet boundary
        if ($ipUint -ne $networkAddressUint) {
            # Helper logic to format boundary IP back to string for standard error representation
            $boundaryBytes = [byte[]](
                [byte]([uint32]([uint32]$networkAddressUint -shr [uint32]24) -band [uint32]255),
                [byte]([uint32]([uint32]$networkAddressUint -shr [uint32]16) -band [uint32]255),
                [byte]([uint32]([uint32]$networkAddressUint -shr [uint32]8) -band [uint32]255),
                [byte]([uint32]$networkAddressUint -band [uint32]255)
            )
            $boundaryIp = ([System.Net.IPAddress]::new($boundaryBytes)).ToString()
            throw "The IP address '$SubnetAddress' is not a valid subnet boundary for a /$CIDR network. The correct subnet boundary address is '$boundaryIp'."
        }

        # Calculate wildcard mask by performing a bitwise-XOR of the mask with [uint32]::MaxValue, casting all operands to [uint32]
        $wildcard = [uint32]([uint32]$mask -bxor [uint32][uint32]::MaxValue)

        # Calculate the broadcast address by performing a bitwise-OR of the network address and wildcard, casting all operands to [uint32]
        $broadcastAddressUint = [uint32]([uint32]$networkAddressUint -bor [uint32]$wildcard)

        # Determine host ranges (standard hosts excluding network and broadcast)
        $firstHost = [uint32]([uint32]$networkAddressUint + [uint32]1)
        $lastHost = [uint32]([uint32]$broadcastAddressUint - [uint32]1)

        # Prevent out-of-memory or high execution latency on extremely large networks
        $totalIps = [double]$broadcastAddressUint - [double]$networkAddressUint + 1
        if ($totalIps -gt 1048576) {
            throw "The requested subnet is too large to safely generate in memory ($totalIps addresses). For safety, generating subnets with more than 1,048,576 addresses (CIDR prefix length < 12) is disabled. Please specify a prefix length of 12 or greater."
        }

        # Generic list to store string representations of the addresses
        $result = [System.Collections.Generic.List[string]]::new()

        # Script block to convert [uint32] back to dotted-decimal IPv4 string
        $UintToIpString = {
            param([uint32]$val)
            # Extract each octet using shifts and bitwise-AND operations, with all operands cast to [uint32]
            $b = [byte[]](
                [byte]([uint32]([uint32]$val -shr [uint32]24) -band [uint32]255),
                [byte]([uint32]([uint32]$val -shr [uint32]16) -band [uint32]255),
                [byte]([uint32]([uint32]$val -shr [uint32]8) -band [uint32]255),
                [byte]([uint32]$val -band [uint32]255)
            )
            return ([System.Net.IPAddress]::new($b)).ToString()
        }

        # If IncludeNetwork is specified, prepend the network boundary address
        if ($IncludeNetwork) {
            $result.Add((& $UintToIpString $networkAddressUint))
        }

        # Generate usable host range (empty for CIDR 31 and 32 where $firstHost > $lastHost)
        for ($i = $firstHost; $i -le $lastHost; $i++) {
            $result.Add((& $UintToIpString $i))
        }

        # If IncludeNetwork is specified, append the broadcast boundary address (if distinct from network address)
        if ($IncludeNetwork) {
            if ($broadcastAddressUint -ne $networkAddressUint) {
                $result.Add((& $UintToIpString $broadcastAddressUint))
            }
        }

        # Return string array
        $result.ToArray()
    }

    end {
        # Cleanup block if needed
    }
}
