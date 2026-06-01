function Get-SubnetHostAddress {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter()]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-IPv4String {
            param([Parameter(Mandatory)][uint32]$Address)
            $bytes = [System.BitConverter]::GetBytes([uint32]$Address)
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($bytes)
            }
            return ([System.Net.IPAddress]::new($bytes)).ToString()
        }
    }

    process {
        $ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }
        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address is not IPv4: '$SubnetAddress'."
        }

        $addressBytes = $ipAddress.GetAddressBytes()
        if ([System.BitConverter]::IsLittleEndian) {
            [System.Array]::Reverse($addressBytes)
        }
        $addressUInt32 = [System.BitConverter]::ToUInt32($addressBytes, 0)

        $hostBitCount = 32 - $PrefixLength
        $mask = if ($PrefixLength -eq 0) {
            [uint32]0
        } else {
            # Build subnet mask by shifting a 32-bit all-ones value into position.
            [uint32]::MaxValue -shl [int]$hostBitCount
        }

        # Ensure the provided address is aligned to the subnet boundary.
        if (($addressUInt32 -band [uint32]$mask) -ne $addressUInt32) {
            throw "Subnet address '$SubnetAddress/$PrefixLength' is not aligned to the subnet boundary."
        }

        # Calculate network and broadcast using uint32 bitwise operations.
        $network = [uint32]($addressUInt32 -band [uint32]$mask) # network address
        $wildcard = [uint32]::MaxValue -bxor [uint32]$mask      # wildcard mask
        $broadcast = [uint32]($network -bor [uint32]$wildcard)  # broadcast address

        $results = @()
        if ($IncludeNetwork) {
            $results += (ConvertTo-IPv4String -Address $network)
        }

        if ($PrefixLength -le 30) {
            # Hosts are the range between network and broadcast.
            $start = [uint32]($network + [uint32]1)
            $end = [uint32]($broadcast - [uint32]1)
            for ($addr = $start; $addr -le $end; $addr++) {
                $results += (ConvertTo-IPv4String -Address $addr)
            }
        }

        if ($IncludeNetwork) {
            $results += (ConvertTo-IPv4String -Address $broadcast)
        }

        return [string[]]$results
    }
}

<#[
.SYNOPSIS
Returns IPv4 host addresses for a subnet.

.DESCRIPTION
Get-SubnetHostAddress calculates the host addresses in an IPv4 subnet based on a subnet address and CIDR prefix length.
It validates IPv4 input, enforces subnet boundary alignment, and returns host addresses excluding the network and broadcast.
Use -IncludeNetwork to include network and broadcast addresses in the output.

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress 192.168.10.0 -PrefixLength 24

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress 172.16.0.0 -PrefixLength 29 -IncludeNetwork

.LINK
https://www.rfc-editor.org/rfc/rfc950

.LINK
https://www.rfc-editor.org/rfc/rfc1878

.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>
