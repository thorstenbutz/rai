function Get-SubnetHosts {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $IPv4,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0,32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    <#
    .SYNOPSIS
    Return the host addresses for an IPv4 subnet.

    .DESCRIPTION
    Get-SubnetHosts accepts an IPv4 subnet address and a CIDR prefix length and returns all host
    addresses contained in that subnet (network and broadcast addresses excluded by default).
    Validation is strict: the IPv4 string must parse, the CIDR prefix must be 0-32, and the provided
    IPv4 address must be the subnet network boundary (host bits zero). On validation failure the
    function terminates with a thrown exception.

    The function performs all bitwise and masking operations using unsigned 32-bit integers
    ([uint32]) as required.

    .EXAMPLE
    PS> Get-SubnetHosts -IPv4 '192.0.2.0' -PrefixLength 29
    Returns the usable hosts for the 192.0.2.0/29 network.

    .EXAMPLE
    PS> @{ IPv4 = '10.0.0.0'; PrefixLength = 24 } | Get-SubnetHosts
    Demonstrates ValueFromPipelineByPropertyName working with input objects containing matching
    property names.

    .EXAMPLE
    PS> Get-SubnetHosts -IPv4 '198.51.100.0' -PrefixLength 30 -IncludeNetwork
    Returns the two usable host addresses and includes the network and broadcast addresses in the
    returned array.

    .LINK https://datatracker.ietf.org/doc/html/rfc950
    .LINK https://datatracker.ietf.org/doc/html/rfc1878
    .LINK https://datatracker.ietf.org/doc/html/rfc4632
    #>

    begin {
        # Helper to throw consistent validation errors
        $throwParamError = {
            param($msg)
            throw [System.ArgumentException]::new($msg)
        }
    }

    process {
        # Validate IPv4 parse
        $parsed = [System.Net.IPAddress]::TryParse($IPv4, [ref]$null)
        if (-not $parsed) {
            & $throwParamError "Invalid IPv4 address string: '$IPv4'"
        }

        # Parse to IPAddress instance
        try {
            $ipObj = [System.Net.IPAddress]::Parse($IPv4)
        } catch {
            & $throwParamError "Failed to parse IPv4 address: '$IPv4'"
        }

        # Ensure IPv4 (and not IPv6-mapped)
        if ($ipObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            & $throwParamError "Address is not IPv4: '$IPv4'"
        }

        # Convert IP bytes (network order) to a uint32 in host (little-endian) order via BitConverter
        $bytes = $ipObj.GetAddressBytes()
        [Array]::Reverse($bytes) # Reverse to little-endian for BitConverter
        $ipUint = [uint32][System.BitConverter]::ToUInt32($bytes, 0)

        # Compute a 32-bit all-ones value without using hex literals
        # (1 -shl 32) - 1 => 2^32 - 1 = 4294967295
        $allOnes = [uint32](((1 -shl 32) - 1))

        # Calculate netmask as unsigned 32-bit. Host bits = 32 - PrefixLength
        $hostBits = [int](32 - $PrefixLength)
        # Shift the all-ones left by hostBits to produce the network mask
        # Cast to [uint32] after shift to ensure 32-bit operations for subsequent bitwise ops
        $mask = [uint32]($allOnes -shl $hostBits)  # mask: network portion ones, host portion zeros

        # Calculate hostmask (inverse of mask) using XOR with all-ones
        $hostMask = [uint32]($allOnes -bxor $mask) # hostMask: host portion ones

        # Derive the network and broadcast addresses as uint32 values
        $networkUint = [uint32]($ipUint -band $mask)   # network = ip & mask
        $broadcastUint = [uint32]($networkUint -bor $hostMask) # broadcast = network | hostMask

        # Verify provided IP is the subnet boundary (i.e. equals the computed network address)
        if ($ipUint -ne $networkUint) {
            & $throwParamError "IPv4 address '$IPv4' is not the network boundary for /$PrefixLength"
        }

        # Determine host address range (exclude network and broadcast)
        if ($PrefixLength -ge 31) {
            # /31 and /32 have no usable host addresses when excluding network/broadcast
            $hosts = @()
        }
        else {
            $firstHost = [uint32]($networkUint + 1)
            $lastHost  = [uint32]($broadcastUint - 1)

            # Build array of uint32 host addresses
            $hosts = New-Object System.Collections.Generic.List[uint32]
            $addr = [uint32]$firstHost
            while ($addr -le $lastHost) {
                $hosts.Add([uint32]$addr)
                $addr = [uint32]($addr + 1)
            }
        }

        # Convert uint32 addresses to dotted-quad strings
        $toDotted = {
            param([uint32]$u)
            # BitConverter.GetBytes returns little-endian; reverse for network order
            $b = [System.BitConverter]::GetBytes([uint32]$u)
            [Array]::Reverse($b)
            return ([System.Net.IPAddress]::new($b)).ToString()
        }

        $resultList = @()

        if ($IncludeNetwork.IsPresent) {
            # Include network address at beginning
            $netStr = & $toDotted $networkUint
            $resultList += $netStr
        }

        foreach ($h in $hosts) {
            $resultList += (& $toDotted $h)
        }

        if ($IncludeNetwork.IsPresent) {
            # Include broadcast address at end
            $bcastStr = & $toDotted $broadcastUint

            # If network and broadcast are identical (e.g. /32) avoid duplicate entries
            if ($resultList.Count -gt 0 -and $resultList[0] -eq $bcastStr) {
                # already present as first element, do nothing
            } else {
                $resultList += $bcastStr
            }
        }

        # Output as an array of strings
        ,([string[]]$resultList)
    }
}
