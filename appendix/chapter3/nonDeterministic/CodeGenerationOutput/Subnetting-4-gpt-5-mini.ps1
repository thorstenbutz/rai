function Get-SubnetHosts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$IPv4,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0,32)]
        [int]$PrefixLength
    )

    <#
    .SYNOPSIS
    Returns the host IP addresses for an IPv4 subnet (CIDR).

    .DESCRIPTION
    Get-SubnetHosts accepts an IPv4 address that represents a subnet and a CIDR prefix
    length. It validates the inputs, ensures the provided IPv4 address is an IPv4
    address and that it matches the subnet boundary (network address). The function
    returns the usable host addresses (strings) in the subnet, excluding the network
    and broadcast addresses. Use -IncludeNetwork to include the network and broadcast
    addresses as the first and last elements of the returned array.

    .LINK
    https://tools.ietf.org/html/rfc950
    https://tools.ietf.org/html/rfc1878
    https://tools.ietf.org/html/rfc4632

    .EXAMPLE
    # Basic usage
    Get-SubnetHosts -IPv4 192.0.2.0 -PrefixLength 24

    .EXAMPLE
    # Using pipeline by property name (object with IPv4 and PrefixLength properties)
    @{ IPv4 = '10.0.0.0'; PrefixLength = 28 } | Get-SubnetHosts

    .EXAMPLE
    # Include network and broadcast addresses
    Get-SubnetHosts -IPv4 198.51.100.0 -PrefixLength 30 -IncludeNetwork
    # Note: for very small prefixes (31,32) the host list may be empty.
    #>

    [switch]$IncludeNetwork

    begin {
        # helper: parse dotted-quad into four 0-255 integers
        function Convert-IPv4ToUint32 {
            param([string]$addr)
            $parts = $addr -split '\.'
            if ($parts.Count -ne 4) { return $null }
            $bytes = @()
            foreach ($p in $parts) {
                if (-not ($p -as [int] -and $p -ge 0 -and $p -le 255)) { return $null }
                $bytes += [byte]$p
            }
            # assemble into uint32 (network byte order: a.b.c.d -> 0xAABBCCDD)
            # cast operands to [uint32] for bitwise ops
            $u = ([uint32]$bytes[0] -shl [uint32]24) -bor ([uint32]$bytes[1] -shl [uint32]16) -bor ([uint32]$bytes[2] -shl [uint32]8) -bor ([uint32]$bytes[3])
            return [uint32]$u
        }

        function Convert-Uint32ToIPv4String {
            param([uint32]$val)
            # Extract octets with shifts and masks; cast operands to [uint32]
            $o1 = ([uint32]($val -shr 24)) -band ([uint32]255)
            $o2 = ([uint32]($val -shr 16)) -band ([uint32]255)
            $o3 = ([uint32]($val -shr 8)) -band ([uint32]255)
            $o4 = ([uint32]($val)) -band ([uint32]255)
            return ([System.Net.IPAddress]::new([byte]$o1, [byte]$o2, [byte]$o3, [byte]$o4)).ToString()
        }
    }

    process {
        # Validate prefix range (ValidateRange attribute enforces 0-32 but double-check)
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength must be in range 0..32. Provided: $PrefixLength"
        }

        # Validate IPv4 formatting and parse to uint32
        $ipUint = Convert-IPv4ToUint32 -addr $IPv4
        if ($null -eq $ipUint) {
            throw "IPv4 must be a valid dotted-quad IPv4 address. Provided: $IPv4"
        }

        # Compute mask via arithmetic to avoid bare hex literals; will use bitwise later
        if ($PrefixLength -eq 0) {
            $mask = [uint32]0
        }
        else {
            # ones = (2^PrefixLength - 1)
            $ones = [uint64]([math]::Pow(2, $PrefixLength) - 1)
            # shift ones left by (32-PrefixLength) to form the mask
            $mask = [uint32]($ones * [math]::Pow(2, (32 - $PrefixLength)))
        }

        # Validate that the provided IPv4 address is the subnet boundary (network address)
        # Use bitwise AND between ip and mask; cast both operands to [uint32]
        $network = ([uint32]$ipUint) -band ([uint32]$mask)  # network address computed by ip & mask
        if ($network -ne $ipUint) {
            throw "IPv4 address is not the network boundary for prefix /$PrefixLength. Network would be: $(Convert-Uint32ToIPv4String -val $network)"
        }

        # Calculate broadcast address: network | (~mask)
        # Instead of using -bnot, compute host mask = (2^(32-PrefixLength) - 1)
        if ($PrefixLength -eq 32) {
            $hostMask = [uint32]0
        }
        else {
            $hostMask = [uint32]([math]::Pow(2, (32 - $PrefixLength)) - 1)
        }
        # broadcast = network + hostMask (safe arithmetic on uint32)
        $broadcast = [uint32]([uint64]$network + [uint64]$hostMask)

        # Determine host range (exclude network and broadcast)
        $firstHost = [uint32]([uint64]$network + 1)
        $lastHost = [uint32]([uint64]$broadcast - 1)

        $results = @()

        if ($IncludeNetwork) {
            $results += Convert-Uint32ToIPv4String -val $network
        }

        # If there are usable hosts (i.e., prefix <= 30), generate them
        if ($PrefixLength -le 30) {
            for ($addr = $firstHost; $addr -le $lastHost; $addr = [uint32]([uint64]$addr + 1)) {
                $results += Convert-Uint32ToIPv4String -val $addr
            }
        }

        if ($IncludeNetwork) {
            $results += Convert-Uint32ToIPv4String -val $broadcast
        }

        # Output as string[] (each entry already string via ToString())
        Write-Output -InputObject $results
    }
}

Export-ModuleMember -Function Get-SubnetHosts
