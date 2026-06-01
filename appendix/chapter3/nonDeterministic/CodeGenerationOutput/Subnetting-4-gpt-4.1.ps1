function Get-SubnetHost {
<#!
.SYNOPSIS
    Returns all usable IPv4 host addresses in a subnet.

.DESCRIPTION
    Given a subnet IPv4 address and a CIDR prefix length, this function calculates all valid "host" addresses in the subnet (excluding network and broadcast addresses by default). The function optionally includes network and broadcast addresses when the -IncludeNetwork switch is used. Input parameters are validated for IPv4 format, prefix length, and subnet boundary alignment per RFC standards. All math uses strict bitwise operations with [uint32] casts.

.EXAMPLE
    Get-SubnetHost -Subnet 192.168.1.0 -PrefixLength 24
    # Lists all usable host addresses in 192.168.1.0/24

.EXAMPLE
    @{Subnet="10.0.8.0";PrefixLength=21} | Get-SubnetHost
    # Pipeline support using property names "Subnet" and "PrefixLength"

.EXAMPLE
    Get-SubnetHost -Subnet 172.16.200.0 -PrefixLength 29 -IncludeNetwork
    # Includes network and broadcast addresses for a /29 subnet

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(25[0-5]|2[0-4]\d|1\d{2}|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d{2}|[1-9]?\d)){3}$')]
        [string]$Subnet,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )
    Begin {
        function ConvertTo-UInt32IP {
            param ([Parameter(Mandatory)][string]$IPAddress)
            $bytes = [System.Net.IPAddress]::Parse($IPAddress).GetAddressBytes()
            [Array]::Reverse($bytes)
            return [BitConverter]::ToUInt32($bytes,0)
        }
        function ConvertFrom-UInt32IP {
            param ([Parameter(Mandatory)][UInt32]$IntIP)
            $bytes = [BitConverter]::GetBytes($IntIP)
            [Array]::Reverse($bytes)
            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }
    }
    Process {
        try {
            # Validate Subnet address parses
            $null = [System.Net.IPAddress]::Parse($Subnet)
        } catch {
            throw "Subnet is not a valid IPv4 address: $Subnet"
        }

        # Build mask via bitwise math, no literals
        $mask = if ($PrefixLength -eq 0) {
            [uint32]0
        } else {
            # 0xFFFFFFFF = ([math]::Pow(2,32)-1). Use math, not bare hex.
            $allOnes = [uint32]([math]::Pow(2,32) - 1)
            $mask = $allOnes - ([uint32]([math]::Pow(2,(32-$PrefixLength))) - 1)
        }

        $subnetInt = ConvertTo-UInt32IP $Subnet
        
        # Validate subnet is a boundary address: bits masked off must be zero
        if (($subnetInt -band (-bnot $mask)) -ne 0) {
            throw "Subnet $Subnet is not on a $PrefixLength boundary. (Bits masked off must be zero.)"
        }

        # Calculate first and last IP (UInt32s)
        $firstIP = $subnetInt
        $lastIP  = $subnetInt -bor (([uint32]([math]::Pow(2,(32-$PrefixLength)))-1))
        
        $addresses = @()
        
        if ($IncludeNetwork) { $addresses += ConvertFrom-UInt32IP $firstIP }
        # Exclude network and broadcast unless /31 or /32
        
        if ($PrefixLength -ge 31) {
            # Only hosts are network/broadcast (special case RFC 3021 for /31)
            for ($i = $firstIP; $i -le $lastIP; $i++) {
                $addresses += ConvertFrom-UInt32IP $i
            }
        } else {
            for ($i = $firstIP + 1; $i -lt $lastIP; $i++) {
                $addresses += ConvertFrom-UInt32IP $i
            }
            if ($IncludeNetwork) {
                $addresses += ConvertFrom-UInt32IP $lastIP
            }
        }
        return $addresses
    }
}
