<#
.SYNOPSIS
    Returns the usable host IP addresses in an IPv4 subnet.
.DESCRIPTION
    Computes the list of host IP addresses for a specified IPv4 subnet and CIDR prefix length.
    Excludes the network and broadcast addresses unless the -IncludeNetwork switch is used.
.EXAMPLE
    Get-SubnetHost -Subnet '192.168.1.0' -PrefixLength 24
    Returns the usable host addresses for subnet 192.168.1.0/24.
.EXAMPLE
    @(@{Subnet='10.10.10.0'; PrefixLength=30}, @{Subnet='10.10.20.0'; PrefixLength=29}) | Get-SubnetHost
    Demonstrates pipeline use with objects by property name.
.EXAMPLE
    Get-SubnetHost -Subnet '172.16.5.0' -PrefixLength 29 -IncludeNetwork
    Includes network and broadcast addresses in output.
.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $Subnet,
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int] $PrefixLength,
        [Parameter(ValueFromPipelineByPropertyName)]
        [switch] $IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32 {
            param ([string]$IPv4)
            $bytes = [System.Net.IPAddress]::Parse($IPv4).GetAddressBytes()
            if ($bytes.Length -ne 4) {
                throw "Only IPv4 addresses are supported."
            }
            [uint32]($bytes[0] -shl 24 -bor $bytes[1] -shl 16 -bor $bytes[2] -shl 8 -bor $bytes[3])
        }
        function ConvertTo-IPv4 {
            param ([uint32]$Int)
            [System.Net.IPAddress] (($Int -shr 24) -band 0xFF, ($Int -shr 16) -band 0xFF, ($Int -shr 8) -band 0xFF, $Int -band 0xFF)
        }
    }
    process {
        # Validate IPv4 format
        if (-not [System.Net.IPAddress]::TryParse($Subnet, [ref]([void]$null))) {
            throw "Subnet must be a valid IPv4 address string."
        }
        $subnetBytes = [System.Net.IPAddress]::Parse($Subnet).GetAddressBytes()
        if ($subnetBytes.Length -ne 4) {
            throw "Subnet must be an IPv4 address."
        }
        
        # Netmask as uint32 (PrefixLength bits set to 1 leftmost)
        $netmask = if ($PrefixLength -eq 0) { [uint32]0 } else { ([uint32]0xFFFFFFFF -shl (32 - $PrefixLength)) -band 0xFFFFFFFF } # zeroed lower bits
        # Inline subnet math and bitwise ops explanations
        #   - Compute as uint32 to support bitwise
        $subnetInt = ConvertTo-UInt32 $Subnet
        # Verify subnet is on boundary
        if (($subnetInt -band (-bnot $netmask)) -ne 0) {
            throw "Subnet address must be the network address for the specified prefix length."
        }
        $broadcastInt = ($subnetInt -bor (-bnot $netmask)) -band 0xFFFFFFFF # All host bits 1
        
        # Host address range (exclude network and broadcast unless switch)
        $hosts = @()
        $firstHost = $subnetInt + 1
        $lastHost  = $broadcastInt - 1
        if ($PrefixLength -ge 31) {
            # /31 and /32 per RFC 3021 (for /31, both are usable; /32 only one IP)
            if ($PrefixLength -eq 31) {
                $hosts += ConvertTo-IPv4 $subnetInt
                $hosts += ConvertTo-IPv4 $broadcastInt
            } elseif ($PrefixLength -eq 32) {
                $hosts += ConvertTo-IPv4 $subnetInt
            }
        } else {
            for ($i = $firstHost; $i -le $lastHost; $i++) {
                $hosts += ConvertTo-IPv4 $i
            }
        }
        # Convert IPAddress objects to string
        $hostStrings = $hosts | ForEach-Object { $_.ToString() }

        if ($IncludeNetwork) {
            $networkStr   = (ConvertTo-IPv4 $subnetInt).ToString()
            $broadcastStr = (ConvertTo-IPv4 $broadcastInt).ToString()
            $hostStrings = ,$networkStr + $hostStrings + $broadcastStr
        }
        $hostStrings
    }
}
