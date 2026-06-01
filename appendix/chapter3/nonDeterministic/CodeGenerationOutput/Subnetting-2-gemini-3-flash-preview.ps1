function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates a list of host IPv4 addresses within a specified subnet.

    .DESCRIPTION
        This function calculates the range of valid host IP addresses for a given IPv4 subnet and prefix length (CIDR).
        By default, it returns only host addresses (excluding the network and broadcast addresses). 
        Validation is performed to ensure the provided address is a valid network boundary for the given prefix.

    .PARAMETER SubnetAddress
        The IPv4 address representing the start of the subnet (the network address).

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32).

    .PARAMETER IncludeNetwork
        If specified, the output will include the network address (first) and the broadcast address (last).

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 24
        Returns strings for 192.168.1.1 through 192.168.1.254.

    .EXAMPLE
        [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHost
        Returns 10.0.0.1 and 10.0.0.2 via pipeline input.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 24 -IncludeNetwork
        Returns 172.16.0.0 through 172.16.0.255.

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
        # Validate IPv4 Format
        $ipParsed = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipParsed) -or $ipParsed.AddressFamily -ne 'InterNetwork') {
            throw "The address '$SubnetAddress' is not a valid IPv4 address."
        }

        # Convert IP to UInt32 using bitwise shifts (Big-Endian interpretation)
        $bytes = $ipParsed.GetAddressBytes()
        $ipInt = ([uint32]$bytes[0] -shl [uint32]24) -bor ([uint32]$bytes[1] -shl [uint32]16) -bor ([uint32]$bytes[2] -shl [uint32]8) -bor ([uint32]$bytes[3]) # Cast all operands to uint32

        # Calculate Subnet Mask
        # If PrefixLength is 0, mask is 0. Otherwise shift MaxValue.
        $mask = [uint32]0
        if ($PrefixLength -gt 0) {
            $mask = [uint32]4294967295 -shl ([uint32]32 - [uint32]$PrefixLength) # 4294967295 is 2^32-1
        }

        # Validate Network Boundary
        if (($ipInt -band $mask) -ne $ipInt) {
            throw "The address '$SubnetAddress' is not a valid network boundary for a /$PrefixLength prefix."
        }

        # Calculate Wildcard and Broadcast
        $wildcard = [uint32]0
        if ($PrefixLength -lt 32) {
            $wildcard = [uint32]4294967295 -shr [uint32]$PrefixLength # Use shifts instead of -bnot
        }
        $broadcastInt = $ipInt -bor $wildcard # Broadcast is Network OR Wildcard

        # Define result collection
        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]($ipInt -as [int64])).ToString())
        }

        # Host range logic: /31 and /32 have no hosts by traditional definition (excluding boundary)
        if ($PrefixLength -le 30) {
            $firstHost = $ipInt + [uint32]1 # First host is Network + 1
            $lastHost = $broadcastInt - [uint32]1 # Last host is Broadcast - 1
            
            for ($i = $firstHost; $i -le $lastHost; $i++) {
                $results.Add(([System.Net.IPAddress]($i -as [int64])).ToString())
            }
        }

        if ($IncludeNetwork -and ($ipInt -ne $broadcastInt)) {
            $results.Add(([System.Net.IPAddress]($broadcastInt -as [int64])).ToString())
        }

        return $results.ToArray()
    }
}
