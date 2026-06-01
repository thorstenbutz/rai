#requires -Version 5.1

<##
.SYNOPSIS
Gets the usable host addresses for an IPv4 subnet.

.DESCRIPTION
Get-SubnetHostAddress validates an IPv4 subnet address and CIDR prefix length,
confirms that the supplied address is the subnet boundary, and returns the usable
host addresses as [string[]]. By default, network and broadcast addresses are
excluded. Use -IncludeNetwork to prepend the network address and append the
broadcast address to the returned array.

The function is designed for PowerShell 5.1+ and supports pipeline input by
property name for all parameters.

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress '192.168.1.0' -PrefixLength 24

Returns the usable host addresses for the 192.168.1.0/24 subnet.

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress

Reads subnet data from the pipeline by property name and returns the usable hosts.

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress '172.16.0.0' -PrefixLength 16 -IncludeBoundaries

Returns the network address, usable host addresses, and broadcast address.

.LINK
https://www.rfc-editor.org/rfc/rfc950
.LINK
https://www.rfc-editor.org/rfc/rfc1878
.LINK
https://www.rfc-editor.org/rfc/rfc4632
##>
function Get-SubnetHostAddress {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('IPAddress', 'Address', 'NetworkAddress', 'Subnet')]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('CIDR', 'Prefix', 'CidrPrefixLength')]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength must be between 0 and 32 inclusive. Value: $PrefixLength"
        }

        $parsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedAddress)) {
            throw "SubnetAddress must be a valid IPv4 address. Value: $SubnetAddress"
        }

        if ($parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress must be IPv4. Value: $SubnetAddress"
        }

        $addressBytes = $parsedAddress.GetAddressBytes()
        [Array]::Reverse($addressBytes)
        $addressAsUInt32 = [System.BitConverter]::ToUInt32($addressBytes, 0)

        # Build the subnet mask from the CIDR prefix length.
        $subnetMask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            [uint32]([uint32]::MaxValue -shl [uint32](32 - $PrefixLength))
        }

        # Apply the mask to confirm the supplied address is the subnet boundary.
        $networkAddressAsUInt32 = [uint32]$addressAsUInt32 -band [uint32]$subnetMask
        if ($networkAddressAsUInt32 -ne [uint32]$addressAsUInt32) {
            throw "SubnetAddress must be the network address for the supplied prefix length. Value: $SubnetAddress/$PrefixLength"
        }

        # Derive the host mask from the prefix length.
        $hostMask = if ($PrefixLength -eq 32) {
            [uint32]0
        }
        else {
            [uint32]([uint32]::MaxValue -shr [uint32]$PrefixLength)
        }

        # Compute the broadcast address from the network address and host mask.
        $broadcastAddressAsUInt32 = [uint32]$networkAddressAsUInt32 -bor [uint32]$hostMask

        $results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $networkBytes = [System.BitConverter]::GetBytes([uint32]$networkAddressAsUInt32)
            [Array]::Reverse($networkBytes)
            $results.Add(([System.Net.IPAddress]::new($networkBytes)).ToString())
        }

        $firstHostAsUInt32 = [uint32]$networkAddressAsUInt32 + [uint32]1
        $lastHostAsUInt32 = [uint32]$broadcastAddressAsUInt32 - [uint32]1

        if ($firstHostAsUInt32 -le $lastHostAsUInt32) {
            for ($currentHostAsUInt32 = $firstHostAsUInt32; $currentHostAsUInt32 -le $lastHostAsUInt32; $currentHostAsUInt32++) {
                $hostBytes = [System.BitConverter]::GetBytes([uint32]$currentHostAsUInt32)
                [Array]::Reverse($hostBytes)
                $results.Add(([System.Net.IPAddress]::new($hostBytes)).ToString())
            }
        }

        if ($IncludeNetwork) {
            $broadcastBytes = [System.BitConverter]::GetBytes([uint32]$broadcastAddressAsUInt32)
            [Array]::Reverse($broadcastBytes)
            $results.Add(([System.Net.IPAddress]::new($broadcastBytes)).ToString())
        }

        [string[]]$results.ToArray()
    }
}
