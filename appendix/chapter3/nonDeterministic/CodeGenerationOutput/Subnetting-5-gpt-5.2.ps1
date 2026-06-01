function Get-IPv4SubnetHostAddress {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]
        $IncludeNetwork
    )

    <#
    .SYNOPSIS
    Gets all IPv4 host addresses for a subnet.

    .DESCRIPTION
    Generates the list of IPv4 addresses in a subnet specified by a subnet (network) address and a CIDR prefix length.

    By default, returns host addresses only (excluding the network and broadcast addresses). Use -IncludeNetwork to include
    the network address at the beginning of the output and the broadcast address at the end.

    Input is validated to ensure:
    - The prefix length is in the range 0..32
    - The subnet address is a valid IPv4 dotted-quad
    - The subnet address aligns with the subnet boundary for the specified prefix length

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24

    Returns all host addresses (192.168.10.1 through 192.168.10.254).

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHostAddress

    Demonstrates pipeline input by property name.

    .EXAMPLE
    Get-IPv4SubnetHostAddress -SubnetAddress '172.16.1.0' -PrefixLength 25 -IncludeNetwork

    Returns the network address first, then host addresses, and finally the broadcast address.

    .LINK
    https://www.rfc-editor.org/rfc/rfc950

    .LINK
    https://www.rfc-editor.org/rfc/rfc1878

    .LINK
    https://www.rfc-editor.org/rfc/rfc4632
    #>

    begin {
        # No begin-time work required.
    }

    process {
        # Parse and validate IPv4 address.
        $ipAddressObject = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ipAddressObject)) {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        # Ensure it's IPv4 (not IPv6).
        if ($ipAddressObject.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' must be an IPv4 address."
        }

        # Convert IP to UInt32 for bitwise operations.
        # IPAddress.GetAddressBytes() returns bytes in network order; reverse for UInt32 on little-endian systems.
        $ipBytes = $ipAddressObject.GetAddressBytes()
        [array]::Reverse($ipBytes)
        $ipUInt32 = [uint32]([System.BitConverter]::ToUInt32($ipBytes, 0))

        # Build subnet mask from prefix length using UInt32 math.
        # For PrefixLength == 0, the mask is 0. Otherwise, create a 32-bit mask with the leftmost PrefixLength bits set.
        $allOnes = [uint32]::MaxValue
        $maskUInt32 = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            # Shift right to create a host mask, then invert against all-ones to obtain the network mask.
            # (allOnes >> (32 - PrefixLength)) yields PrefixLength ones at LSB; shift left produces MSB ones.
            [uint32]($allOnes -shl (32 - $PrefixLength))
        }

        # Validate subnet boundary: subnet address must have all host bits cleared.
        # hostMask = ~mask, but avoid -bnot 0; instead XOR with all-ones.
        $hostMaskUInt32 = [uint32]($maskUInt32 -bxor $allOnes) # Host mask: bits outside the prefix
        $networkUInt32 = [uint32]($ipUInt32 -band $maskUInt32)  # Network address: IP AND mask

        if ($networkUInt32 -ne $ipUInt32) {
            throw "SubnetAddress '$SubnetAddress' is not aligned to the /$PrefixLength subnet boundary."
        }

        # Calculate broadcast address: network OR hostMask.
        $broadcastUInt32 = [uint32]($networkUInt32 -bor $hostMaskUInt32) # Broadcast address: network OR host bits

        # Determine host range (exclude network/broadcast).
        $firstHostUInt32 = [uint32]0
        $lastHostUInt32 = [uint32]0

        # For /31 and /32 there are no usable hosts under traditional host addressing rules.
        if ($PrefixLength -ge 31) {
            $hostList = New-Object 'System.Collections.Generic.List[string]'

            if ($IncludeNetwork) {
                $hostList.Add(([System.Net.IPAddress]$networkUInt32).ToString())
                $hostList.Add(([System.Net.IPAddress]$broadcastUInt32).ToString())
            }

            return ,$hostList.ToArray()
        }

        # First host = network + 1; last host = broadcast - 1.
        $firstHostUInt32 = [uint32]($networkUInt32 + [uint32]1)   # Exclude network address
        $lastHostUInt32 = [uint32]($broadcastUInt32 - [uint32]1)  # Exclude broadcast address

        $results = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]$networkUInt32).ToString())
        }

        for ([uint32]$current = $firstHostUInt32; $current -le $lastHostUInt32; $current = [uint32]($current + [uint32]1)) {
            $results.Add(([System.Net.IPAddress]$current).ToString())
        }

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]$broadcastUInt32).ToString())
        }

        return ,$results.ToArray()
    }
}
