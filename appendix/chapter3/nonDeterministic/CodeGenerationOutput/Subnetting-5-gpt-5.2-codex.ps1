function Get-SubnetHostAddress {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32 {
            param (
                [Parameter(Mandatory = $true)]
                [byte[]]$Bytes
            )
            # Combine bytes into a 32-bit integer (network order) using bitwise shifts
            return [uint32]((( [uint32]$Bytes[0] -shl 24) -bor ([uint32]$Bytes[1] -shl 16)) -bor (([uint32]$Bytes[2] -shl 8) -bor [uint32]$Bytes[3]))
        }
    }

    process {
        $ipAddress = $null
        try {
            $ipAddress = [System.Net.IPAddress]::Parse($SubnetAddress)
        }
        catch {
            throw "Invalid IPv4 address: $SubnetAddress"
        }

        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Only IPv4 addresses are supported: $SubnetAddress"
        }

        $ipUInt32 = ConvertTo-UInt32 -Bytes $ipAddress.GetAddressBytes()

        if ($PrefixLength -eq 0) {
            $maskUInt32 = [uint32]0
        }
        else {
            # Build subnet mask from prefix length using bitwise shift
            $maskUInt32 = [uint32]([uint32]::MaxValue -shl (32 - $PrefixLength))
        }

        # Ensure the address is the subnet boundary by masking host bits
        if (([uint32]$ipUInt32 -band [uint32]$maskUInt32) -ne [uint32]$ipUInt32) {
            throw "Subnet address $SubnetAddress is not aligned to /$PrefixLength boundary."
        }

        # Calculate network and broadcast addresses using bitwise math
        $networkUInt32 = [uint32]$ipUInt32
        $hostMaskUInt32 = [uint32]([uint32]::MaxValue -bxor [uint32]$maskUInt32) # Invert mask with XOR for host bits
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $hostMaskUInt32) # Set host bits to 1 for broadcast

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork.IsPresent) {
            $results.Add(([System.Net.IPAddress]::new([uint32]$networkUInt32)).ToString())
        }

        if ($PrefixLength -le 30) {
            # Enumerate usable host addresses between network and broadcast
            for ($addr = [uint32]($networkUInt32 + 1); $addr -lt [uint32]$broadcastUInt32; $addr++) {
                $results.Add(([System.Net.IPAddress]::new([uint32]$addr)).ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $results.Add(([System.Net.IPAddress]::new([uint32]$broadcastUInt32)).ToString())
        }

        return $results.ToArray()
    }
}

<#
.SYNOPSIS
Returns IPv4 host addresses for a subnet.

.DESCRIPTION
Get-SubnetHostAddress returns a list of usable IPv4 host addresses for a subnet defined by
an IPv4 subnet address and CIDR prefix length. It validates the IPv4 input, enforces the
prefix range, and ensures the subnet address is aligned to the subnet boundary. By default,
the output excludes network and broadcast addresses. Use -IncludeNetwork to include them.

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress 192.168.10.0 -PrefixLength 24

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddress

.EXAMPLE
Get-SubnetHostAddress -SubnetAddress 172.16.1.0 -PrefixLength 29 -IncludeNetwork

.LINK
https://www.rfc-editor.org/rfc/rfc950

.LINK
https://www.rfc-editor.org/rfc/rfc1878

.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>
