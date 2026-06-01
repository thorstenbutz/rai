function Convert-IPv4Subnet {
    <#
    .SYNOPSIS
    Returns the IPv4 host addresses for a CIDR-aligned subnet.

    .DESCRIPTION
    Converts an IPv4 subnet address and CIDR prefix length into the host addresses contained
    within that subnet. By default, the network and broadcast addresses are excluded.
    Use -IncludeNetwork to prepend the network address and append the broadcast address.

    .PARAMETER SubnetAddress
    The IPv4 subnet address in dotted-decimal notation. The value must match the CIDR boundary.

    .PARAMETER PrefixLength
    The CIDR prefix length, from 0 through 32.

    .PARAMETER IncludeNetwork
    Includes the network address at the start of the output and the broadcast address at the end.

    .EXAMPLE
    PS> Convert-IPv4Subnet -SubnetAddress '192.168.10.0' -PrefixLength 24
    192.168.10.1
    192.168.10.2
    192.168.10.3
    ...

    .EXAMPLE
    PS> [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Convert-IPv4Subnet
    10.0.0.1
    10.0.0.2

    .EXAMPLE
    PS> Convert-IPv4Subnet -SubnetAddress '172.16.4.0' -PrefixLength 30 -IncludeNetwork
    172.16.4.0
    172.16.4.1
    172.16.4.2
    172.16.4.3

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw 'PrefixLength must be in the range 0 through 32.'
        }

        [System.Net.IPAddress]$ipAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddress)) {
            throw 'SubnetAddress must be a valid IPv4 address in dotted-decimal notation.'
        }

        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw 'SubnetAddress must be an IPv4 address.'
        }

        [byte[]]$ipBytes = $ipAddress.GetAddressBytes()
        if ($ipBytes.Length -ne 4) {
            throw 'SubnetAddress must be an IPv4 address.'
        }

        [uint32]$ipValue = (([uint32]$ipBytes[0] -shl 24) -bor ([uint32]$ipBytes[1] -shl 16) -bor ([uint32]$ipBytes[2] -shl 8) -bor [uint32]$ipBytes[3]) # Convert dotted IPv4 bytes to a uint32 for subnet math

        [uint32]$allBits = [uint32]::MaxValue
        [uint32]$mask = if ($PrefixLength -eq 0) { [uint32]0 } else { [uint32](($allBits -shl ([uint32]32 - [uint32]$PrefixLength)) -band $allBits) } # Build the CIDR mask from leading network bits
        [uint32]$networkValue = ([uint32]$ipValue -band [uint32]$mask) # Apply the subnet mask to isolate the network address

        if ($ipValue -ne $networkValue) {
            throw "SubnetAddress must be the subnet boundary for /$PrefixLength."
        }

        [uint32]$broadcastValue = ([uint32]$networkValue -bor ([uint32]$allBits -bxor [uint32]$mask)) # Derive the broadcast address from the inverted mask bits

        $output = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork) {
            [byte[]]$networkBytes = [System.BitConverter]::GetBytes([uint32]$networkValue)
            if ([System.BitConverter]::IsLittleEndian) {
                [Array]::Reverse($networkBytes)
            }
            [void]$output.Add(([System.Net.IPAddress]::new($networkBytes)).ToString())
        }

        if ($PrefixLength -le 30) {
            [uint32]$firstHostValue = [uint32]($networkValue + [uint32]1) # First usable host is one above the network address
            [uint32]$lastHostValue = [uint32]($broadcastValue - [uint32]1) # Last usable host is one below the broadcast address

            for ([uint32]$currentValue = $firstHostValue; $currentValue -le $lastHostValue; $currentValue++) {
                [byte[]]$currentBytes = [System.BitConverter]::GetBytes([uint32]$currentValue)
                if ([System.BitConverter]::IsLittleEndian) {
                    [Array]::Reverse($currentBytes)
                }
                [void]$output.Add(([System.Net.IPAddress]::new($currentBytes)).ToString())
            }
        }

        if ($IncludeNetwork) {
            [byte[]]$broadcastBytes = [System.BitConverter]::GetBytes([uint32]$broadcastValue)
            if ([System.BitConverter]::IsLittleEndian) {
                [Array]::Reverse($broadcastBytes)
            }
            [void]$output.Add(([System.Net.IPAddress]::new($broadcastBytes)).ToString())
        }

        return [string[]]$output
    }
}
