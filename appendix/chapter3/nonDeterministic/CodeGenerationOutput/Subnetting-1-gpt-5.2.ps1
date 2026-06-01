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

<#[
.SYNOPSIS
Returns IPv4 host addresses for a subnet.

.DESCRIPTION
Calculates the IPv4 addresses for a given subnet address and CIDR prefix length.
By default, returns only host addresses (excludes the network and broadcast addresses).
Use -IncludeNetwork to include the network address at the beginning and the broadcast
address at the end of the returned string array.

Validation is performed as follows:
- PrefixLength must be in the range 0..32.
- SubnetAddress must be a valid IPv4 address.
- SubnetAddress must align to the subnet boundary implied by PrefixLength.

.EXAMPLE
Get-IPv4SubnetHostAddress -SubnetAddress '192.168.10.0' -PrefixLength 24

Returns all host IPs in 192.168.10.0/24 (192.168.10.1 through 192.168.10.254).

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } |
    Get-IPv4SubnetHostAddress

Demonstrates pipeline input by property name.

.EXAMPLE
Get-IPv4SubnetHostAddress -SubnetAddress '172.16.1.0' -PrefixLength 28 -IncludeNetwork

Returns network + hosts + broadcast for 172.16.1.0/28.

.LINK
https://www.rfc-editor.org/rfc/rfc950

.LINK
https://www.rfc-editor.org/rfc/rfc1878

.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>

    begin {
        # Precompute commonly used constants as [uint32] (no bare hex literals).
        [uint32]$AllOnes = [uint32]::MaxValue
    }

    process {
        # Parse and validate IPv4 input
        try {
            $ip = [System.Net.IPAddress]::Parse($SubnetAddress)
        }
        catch {
            throw "SubnetAddress '$SubnetAddress' is not a valid IP address."
        }

        if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress '$SubnetAddress' must be an IPv4 address."
        }

        # Convert to [uint32] in network order for deterministic bit math.
        $bytes = $ip.GetAddressBytes()
        [Array]::Reverse($bytes) # IPAddress bytes are big-endian; reverse for UInt32 conversion
        [uint32]$ipUint32 = [System.BitConverter]::ToUInt32($bytes, 0)

        # Build subnet mask from prefix length using [uint32] bitwise ops.
        # For prefix 0: mask is 0; otherwise shift left and keep as uint32.
        [uint32]$mask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            # 0xFFFFFFFF << (32 - prefix) but expressed without bare hex.
            [uint32]($AllOnes -shl (32 - $PrefixLength))
        }

        # Validate subnet boundary alignment: subnet address must equal (ip & mask)
        # (bitwise AND ensures host bits are zero for the given prefix).
        [uint32]$networkUint32 = [uint32]($ipUint32 -band $mask) # network = ip & mask
        if ($networkUint32 -ne $ipUint32) {
            throw "SubnetAddress '$SubnetAddress' is not aligned to the /$PrefixLength subnet boundary."
        }

        # Compute broadcast address.
        # hostMask = ~mask (ensure uint32) then broadcast = network | hostMask
        [uint32]$hostMask = [uint32]($AllOnes -bxor $mask)        # hostMask = allOnes XOR mask (equivalent to NOT mask)
        [uint32]$broadcastUint32 = [uint32]($networkUint32 -bor $hostMask) # broadcast = network OR hostMask

        # Determine host range (exclude network/broadcast by default).
        # If the subnet has fewer than 2 usable hosts, return empty unless boundaries requested.
        [uint64]$addressCount = [uint64]$hostMask + 1             # total addresses in subnet

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]$networkUint32).ToString())
        }

        if ($addressCount -ge 4) {
            # Typical case: at least 2 usable hosts (e.g., /30 has 2).
            [uint32]$firstHost = [uint32]($networkUint32 + 1)     # first host = network + 1
            [uint32]$lastHost = [uint32]($broadcastUint32 - 1)    # last host = broadcast - 1

            for ([uint32]$current = $firstHost; $current -le $lastHost; $current++) {
                $results.Add(([System.Net.IPAddress]$current).ToString())
            }
        }
        else {
            # /31 and /32 (and /0..../?) can result in 0 usable hosts by classic definition.
            # Return no hosts; boundaries handled separately above/below.
        }

        if ($IncludeNetwork) {
            $results.Add(([System.Net.IPAddress]$broadcastUint32).ToString())
        }

        # Return as [string[]]
        $results.ToArray()
    }
}
