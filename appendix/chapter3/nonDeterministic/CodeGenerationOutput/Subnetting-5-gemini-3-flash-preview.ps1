function Get-SubnetHost {
    <#
    .SYNOPSIS
        Generates a list of usable IPv4 host addresses within a specified subnet.

    .DESCRIPTION
        The Get-SubnetHost function calculates the range of host addresses for a given IPv4 subnet and prefix length.
        By default, it excludes the network and broadcast addresses. It validates that the provided IP address
        is the actual network boundary for the given prefix.

    .PARAMETER IPv4Address
        The IPv4 network address (e.g., 192.168.1.0). Must be a valid network boundary.

    .PARAMETER PrefixLength
        The CIDR prefix length (0-32).

    .PARAMETER IncludeNetwork
        If specified, includes the network and broadcast addresses in the output array.

    .EXAMPLE
        Get-SubnetHost -IPv4Address '192.168.1.0' -PrefixLength 24
        Returns strings for 192.168.1.1 through 192.168.1.254.

    .EXAMPLE
        [PSCustomObject]@{ IPv4Address = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHost
        Returns strings for 10.0.0.1 and 10.0.0.2 using pipeline input.

    .EXAMPLE
        Get-SubnetHost -IPv4Address '172.16.0.0' -PrefixLength 24 -IncludeNetwork
        Returns strings for 172.16.0.0 through 172.16.0.255.

    .LINK
        https://datatracker.ietf.org/doc/html/rfc950
    .LINK
        https://datatracker.ietf.org/doc/html/rfc1878
    .LINK
        https://datatracker.ietf.org/doc/html/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$IPv4Address,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 Format
        if (-not [System.Net.IPAddress]::TryParse($IPv4Address, [ref]$null)) {
            throw "The value '$IPv4Address' is not a valid IPv4 address."
        }

        # Convert IP string to uint32 for bitwise math
        $ipObj = [System.Net.IPAddress]::Parse($IPv4Address)
        $ipBytes = $ipObj.GetAddressBytes()
        if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($ipBytes) }
        $ipUint = [uint32][BitConverter]::ToUInt32($ipBytes, 0) # Cast to uint32 for bitwise ops

        # Calculate Subnet Mask
        # If Prefix is 0, mask is 0. Otherwise shift 32-bit max value.
        $allOnes = [uint32]4294967295 # Decimal for 0xFFFFFFFF
        $maskUint = [uint32]0
        if ($PrefixLength -gt 0) {
            $shiftBits = [int]32 - $PrefixLength
            $maskUint = [uint32]($allOnes -shl $shiftBits) # Shift all ones left to create mask
        }

        # Validate Subnet Boundary
        # (IP AND Mask) must equal IP for it to be a valid network address
        if (([uint32]($ipUint -band $maskUint)) -ne $ipUint) {
            throw "Address $IPv4Address is not a valid network boundary for a /$PrefixLength subnet."
        }

        # Calculate Wildcard and Broadcast
        $wildcardUint = [uint32]($maskUint -bxor $allOnes) # XOR with all ones to flip mask bits
        $broadcastUint = [uint32]($ipUint -bor $wildcardUint) # OR network address with wildcard for broadcast

        $results = New-Object System.Collections.Generic.List[string]

        # Prepend Network Address if switch is set
        if ($IncludeNetwork) {
            $results.Add($ipObj.ToString())
        }

        # Calculate Host Range (exclude .0 and .255 unless /31 or /32 logic overrides)
        $startUint = [uint32]($ipUint + 1)
        $endUint = [uint32]($broadcastUint - 1)

        # Standard processing for subnets where hosts exist between boundary addresses
        if ($startUint -le $endUint) {
            for ($i = $startUint; $i -le $endUint; $i++) {
                # Convert uint32 back to IP string
                $currentBytes = [BitConverter]::GetBytes([uint32]$i)
                if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($currentBytes) }
                $results.Add(([System.Net.IPAddress]::new($currentBytes)).ToString())
            }
        }

        # Append Broadcast Address if switch is set
        if ($IncludeNetwork) {
            # Ensure we don't duplicate if network == broadcast (/32)
            if ($broadcastUint -ne $ipUint) {
                $bBytes = [BitConverter]::GetBytes([uint32]$broadcastUint)
                if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bBytes) }
                $results.Add(([System.Net.IPAddress]::new($bBytes)).ToString())
            }
        }

        return [string[]]$results
    }
}
