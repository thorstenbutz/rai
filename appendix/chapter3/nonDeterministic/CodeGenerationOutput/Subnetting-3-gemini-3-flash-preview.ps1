function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates a list of host IPv4 addresses for a given subnet.

    .DESCRIPTION
        Calculates the network range based on an IPv4 address and CIDR prefix length.
        Validates that the provided address is a valid network boundary.
        Returns host addresses by default. Can optionally include network and broadcast addresses.

    .PARAMETER IPv4Address
        The IPv4 subnet address (e.g., '192.168.1.0'). Must be the network boundary.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32).

    .PARAMETER IncludeNetwork
        If specified, includes the network address at the start and the broadcast address at the end of the output.

    .EXAMPLE
        Get-SubnetHost -IPv4Address '192.168.1.0' -PrefixLength 29
        Returns: 192.168.1.1, 192.168.1.2, 192.168.1.3, 192.168.1.4, 192.168.1.5, 192.168.1.6

    .EXAMPLE
        [PSCustomObject]@{IPv4Address='10.0.0.0'; PrefixLength=30} | Get-SubnetHost
        Returns the two host addresses for the 10.0.0.0/30 subnet via pipeline.

    .EXAMPLE
        Get-SubnetHost -IPv4Address '172.16.0.0' -PrefixLength 30 -IncludeNetwork
        Returns: 172.16.0.0, 172.16.0.1, 172.16.0.2, 172.16.0.3

    .LINK
        https://datatracker.ietf.org/doc/html/rfc950
    .LINK
        https://datatracker.ietf.org/doc/html/rfc1878
    .LINK
        https://datatracker.ietf.org/doc/html/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    Param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$IPv4Address,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    Process {
        # Validate IPv4 Format
        $ipObj = [System.Net.IPAddress]::None
        if (-not [System.Net.IPAddress]::TryParse($IPv4Address, [ref]$ipObj)) {
            throw "The value '$IPv4Address' is not a valid IPv4 address."
        }

        # Convert IP Bytes to UInt32 (Big Endian)
        $bytes = $ipObj.GetAddressBytes()
        [uint32]$ipUint = ([uint32]$bytes[0] -shl [int]24) -bor 
                          ([uint32]$bytes[1] -shl [int]16) -bor 
                          ([uint32]$bytes[2] -shl [int]8) -bor 
                          ([uint32]$bytes[3])

        # Calculate Subnet Mask
        # We use 4294967295 as [uint32]::MaxValue to avoid bare hex literals
        [uint32]$maxVal = [uint32]4294967295
        [uint32]$mask = [uint32]0
        if ($PrefixLength -gt 0) {
            # Shift max value left to create mask. Use [uint32] for all operands.
            $mask = [uint32]($maxVal -shl ([uint32]32 - [uint32]$PrefixLength))
        }
        if ($PrefixLength -eq 32) {
            $mask = $maxVal
        }

        # Validate Network Boundary
        # Bitwise AND between IP and Mask must equal the IP itself for it to be a boundary
        if (([uint32]($ipUint -band $mask)) -ne $ipUint) {
            throw "Address $IPv4Address is not the valid network boundary for a /$PrefixLength subnet."
        }

        # Calculate Broadcast Address
        # Wildcard is bits inverted from mask. We use subtraction/shifting to avoid -bnot 0.
        [uint32]$wildcard = [uint32]0
        if ($PrefixLength -lt 32) {
            $wildcard = [uint32]($maxVal -shr [uint32]$PrefixLength)
        }
        [uint32]$broadcastUint = [uint32]($ipUint -bor $wildcard)

        # Define Range
        [uint32]$start = $ipUint
        [uint32]$end = $broadcastUint

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            # Helper to convert UInt32 back to String via IPAddress
            $bNet = [System.BitConverter]::GetBytes([uint32]$start)
            if ([System.BitConverter]::IsLittleEndian) { [System.Array]::Reverse($bNet) }
            $results.Add(([System.Net.IPAddress]::new($bNet)).ToString())
        }

        # Standard host range logic (exclude network/broadcast if prefix < 31)
        # RFC 3021 defines /31 as having no host addresses in the traditional sense, 
        # but for this cmdlet we follow the "hosts only" instruction.
        [uint32]$firstHost = [uint32]($ipUint + [uint32]1)
        [uint32]$lastHost = [uint32]($broadcastUint - [uint32]1)

        if ($PrefixLength -le 30) {
            for ([uint32]$i = $firstHost; $i -le $lastHost; $i++) {
                $bHost = [System.BitConverter]::GetBytes([uint32]$i)
                if ([System.BitConverter]::IsLittleEndian) { [System.Array]::Reverse($bHost) }
                $results.Add(([System.Net.IPAddress]::new($bHost)).ToString())
            }
        }
        # For /31 and /32, standard "host" definitions result in 0 hosts.

        if ($IncludeNetwork) {
            # Only add broadcast if it's different from network or we specifically want boundaries
            if ($broadcastUint -gt $ipUint) {
                $bBroad = [System.BitConverter]::GetBytes([uint32]$end)
                if ([System.BitConverter]::IsLittleEndian) { [System.Array]::Reverse($bBroad) }
                $results.Add(([System.Net.IPAddress]::new($bBroad)).ToString())
            }
        }

        return [string[]]$results.ToArray()
    }
}
