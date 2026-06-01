<#
.SYNOPSIS
    Calculates and returns host IP addresses for a given IPv4 subnet and prefix length.

.DESCRIPTION
    The Get-SubnetRange cmdlet calculates the usable host IP addresses within a specified IPv4 subnet CIDR block.
    It validates that the input is a valid IPv4 address and that it represents the correct subnet boundary for the specified prefix length.
    By default, it excludes the network and broadcast addresses. The -IncludeNetwork switch (aliased as -IncludeBoundaries) can be used to include these boundaries.

.PARAMETER SubnetAddress
    The starting IPv4 subnet address (e.g., 192.168.1.0). Must match the network boundary of the CIDR prefix.

.PARAMETER PrefixLength
    The CIDR prefix length (0 to 32).

.PARAMETER IncludeNetwork
    If specified, prepends the network address and appends the broadcast address to the output array.

.EXAMPLE
    Get-SubnetRange -SubnetAddress "192.168.1.0" -PrefixLength 24
    Returns the 254 usable host IP addresses in the 192.168.1.0/24 subnet (192.168.1.1 to 192.168.1.254).

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = "10.0.0.0"; PrefixLength = 30 } | Get-SubnetRange
    Accepts subnet parameters from the pipeline and returns the hosts (10.0.0.1 and 10.0.0.2).

.EXAMPLE
    Get-SubnetRange -SubnetAddress "172.16.0.0" -PrefixLength 29 -IncludeNetwork
    Returns the network address (172.16.0.0), hosts (172.16.0.1 to 172.16.0.6), and broadcast address (172.16.0.7).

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
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    begin {
        # Helper script block to safely convert [uint32] back to [string] via [System.Net.IPAddress].ToString()
        $UintToIp = {
            param([uint32]$uintVal)
            # Shift and mask bits to extract byte components using only uint32 operands
            [byte]$octet0 = [byte]([uint32]([uint32]$uintVal -shr [uint32]24) -band [uint32]255) # Extract byte 0 via shift and bitwise AND
            [byte]$octet1 = [byte]([uint32]([uint32]$uintVal -shr [uint32]16) -band [uint32]255) # Extract byte 1 via shift and bitwise AND
            [byte]$octet2 = [byte]([uint32]([uint32]$uintVal -shr [uint32]8) -band [uint32]255)  # Extract byte 2 via shift and bitwise AND
            [byte]$octet3 = [byte]([uint32]$uintVal -band [uint32]255)                           # Extract byte 3 via bitwise AND

            # Construct system IPAddress from bytes to preserve platform independence
            $bytes = [byte[]]($octet0, $octet1, $octet2, $octet3)
            $ip = [System.Net.IPAddress]::new($bytes)
            return $ip.ToString()
        }
    }

    process {
        # ---------------------------------------------------------------------
        # Validation Block
        # ---------------------------------------------------------------------
        if ($null -eq $SubnetAddress -or [string]::IsNullOrWhiteSpace($SubnetAddress)) {
            throw "Subnet address cannot be null or empty."
        }

        # Regex validation to ensure classic dotted-quad format
        if ($SubnetAddress -notmatch '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$') {
            throw "Invalid IPv4 address format. Must be in dotted-quad format (e.g., 192.168.1.0)."
        }

        # Individual octet range validation (0-255)
        $octets = $SubnetAddress -split '\.'
        foreach ($octet in $octets) {
            $val = [int]$octet
            if ($val -lt 0 -or $val -gt 255) {
                throw "Invalid IPv4 address octet: $octet. Each octet must be between 0 and 255."
            }
        }

        # IPAddress class parsing validation
        [System.Net.IPAddress]$parsedIP = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIP) -or $parsedIP.AddressFamily -ne 'InterNetwork') {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        # Prefix range validation
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "CIDR prefix length must be between 0 and 32 inclusive."
        }

        # ---------------------------------------------------------------------
        # Subnet Calculations (Bitwise Operations)
        # ---------------------------------------------------------------------
        $ipBytes = $parsedIP.GetAddressBytes()
        # Convert IPv4 bytes to big-endian [uint32] with explicit casts and bitwise shifts
        [uint32]$byte0Shifted = [uint32]([uint32]$ipBytes[0] -shl [uint32]24) # Bitwise left shift byte 0 by 24 bits
        [uint32]$byte1Shifted = [uint32]([uint32]$ipBytes[1] -shl [uint32]16) # Bitwise left shift byte 1 by 16 bits
        [uint32]$byte2Shifted = [uint32]([uint32]$ipBytes[2] -shl [uint32]8)  # Bitwise left shift byte 2 by 8 bits
        [uint32]$byte3Uint    = [uint32]$ipBytes[3]                           # Byte 3 representation as uint32

        [uint32]$temp1 = [uint32]([uint32]$byte0Shifted -bor [uint32]$byte1Shifted) # Bitwise OR byte 0 and byte 1
        [uint32]$temp2 = [uint32]([uint32]$temp1 -bor [uint32]$byte2Shifted)        # Bitwise OR with byte 2
        [uint32]$ipUint = [uint32]([uint32]$temp2 -bor [uint32]$byte3Uint)          # Bitwise OR with byte 3 to form full IP uint32

        # Calculate Subnet Mask (Avoid shift-by-32 behavior for /0)
        if ($PrefixLength -eq 0) {
            $mask = [uint32]0
        } else {
            # Subtracting PrefixLength from 32 determines host bits. Shifting 4294967295 yields the subnet mask.
            $mask = [uint32]([uint32]4294967295 -shl [uint32](32 - $PrefixLength)) # Bitwise left shift of MaxValue to create subnet mask
        }

        # Validate that the provided IP address is a true subnet/network boundary
        [uint32]$calculatedNetwork = [uint32]([uint32]$ipUint -band [uint32]$mask) # Bitwise AND to find the network boundary
        if ($ipUint -ne $calculatedNetwork) {
            $suggestedIp = &$UintToIp $calculatedNetwork
            throw "The IP address $SubnetAddress is not a valid subnet boundary for prefix /$PrefixLength. Did you mean $suggestedIp/$PrefixLength?"
        }

        # Calculate Wildcard and Broadcast addresses using bitwise ops
        # Inverting mask by XORing with [uint32]::MaxValue (4294967295) avoids using -bnot 0
        [uint32]$wildcard = [uint32]([uint32]4294967295 -bxor [uint32]$mask) # Bitwise XOR with MaxValue to get inverse mask (wildcard)
        [uint32]$broadcastUint = [uint32]([uint32]$calculatedNetwork -bor [uint32]$wildcard) # Bitwise OR of network and wildcard to get broadcast

        # ---------------------------------------------------------------------
        # Range Construction
        # ---------------------------------------------------------------------
        $output = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $networkIp = &$UintToIp $calculatedNetwork
            $output.Add($networkIp)
        }

        # Standard subnets /0 to /30 have usable hosts between network and broadcast boundaries
        if ($PrefixLength -le 30) {
            [uint32]$firstHost = [uint32]([uint32]$calculatedNetwork + [uint32]1) # Add 1 to network address to get first host IP
            [uint32]$lastHost = [uint32]([uint32]$broadcastUint - [uint32]1)      # Subtract 1 from broadcast address to get last host IP
            for ([uint32]$i = $firstHost; $i -le $lastHost; $i++) {
                $output.Add((&$UintToIp $i))
            }
        } elseif ($PrefixLength -eq 31) {
            # RFC 3021: /31 subnets have no standard network/broadcast; both addresses are hosts.
            # In default mode (excluding network/broadcast boundaries), standard mathematical subtraction yields no hosts.
            # If -IncludeNetwork is requested, both boundary IPs are added.
        } elseif ($PrefixLength -eq 32) {
            # For /32, standard hosts are none. Prepend network (if requested) returns the single IP.
        }

        if ($IncludeNetwork) {
            # Only append broadcast address if it's strictly greater than the network address (handles /32 cleanly)
            if ($broadcastUint -gt $calculatedNetwork) {
                $broadcastIp = &$UintToIp $broadcastUint
                $output.Add($broadcastIp)
            }
        }

        [string[]]$results = $output.ToArray()
        Write-Output $results
    }
}
