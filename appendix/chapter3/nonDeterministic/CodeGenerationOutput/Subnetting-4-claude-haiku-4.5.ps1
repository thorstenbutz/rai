<#
.SYNOPSIS
Expands an IPv4 subnet to a list of usable host addresses or includes network and broadcast addresses.

.DESCRIPTION
The Get-SubnetHost function calculates all usable host addresses within a given IPv4 subnet.
It validates the subnet address, CIDR prefix length, and ensures the address is aligned to the
subnet boundary. Results are returned as an array of IP addresses in string format. When the
-IncludeNetwork switch is used, the network address is prepended and the broadcast address is
appended to the result set.

Uses bitwise operations with [uint32] operands to perform subnet mask calculations in accordance
with RFC 950 (subnet standard) and RFC 4632 (CIDR notation).

.PARAMETER SubnetAddress
The IPv4 network address in dotted decimal notation (e.g., '192.168.1.0').
Must be a valid IPv4 address aligned to the subnet boundary defined by the CIDR prefix.

.PARAMETER CidrPrefix
The CIDR prefix length indicating the number of network bits (0-32).
Must be an integer between 0 and 32 inclusive.

.PARAMETER IncludeNetwork
Switch parameter that includes the network and broadcast addresses in the output.
When specified, the network address is first and broadcast address is last in the returned array.

.EXAMPLE
Get-SubnetHost -SubnetAddress 192.168.1.0 -CidrPrefix 24
Returns all usable host addresses from 192.168.1.1 to 192.168.1.254 as [string[]].

.EXAMPLE
'192.168.0.0' | Get-SubnetHost -CidrPrefix 16
Demonstrates pipeline input using ValueFromPipelineByPropertyName.
Returns usable hosts from 192.168.0.1 to 192.168.255.254.

.EXAMPLE
Get-SubnetHost -SubnetAddress 10.0.0.0 -CidrPrefix 25 -IncludeNetwork
Returns array including network address 10.0.0.0, usable hosts 10.0.0.1-10.0.0.126, and broadcast 10.0.0.127.

.LINK
https://tools.ietf.org/html/rfc950

.LINK
https://tools.ietf.org/html/rfc1878

.LINK
https://tools.ietf.org/html/rfc4632
#>

function Get-SubnetHost {
    [CmdletBinding()]
    param (
        [Parameter(
            Mandatory = $true,
            Position = 0,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = 'IPv4 subnet address (e.g., 192.168.1.0)'
        )]
        [ValidateNotNullOrEmpty()]
        [string]
        $SubnetAddress,

        [Parameter(
            Mandatory = $true,
            Position = 1,
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = 'CIDR prefix length (0-32)'
        )]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefix,

        [Parameter(
            ValueFromPipelineByPropertyName = $true,
            HelpMessage = 'Include network and broadcast addresses in output'
        )]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Validate CIDR prefix is within acceptable range
        if ($CidrPrefix -lt 0 -or $CidrPrefix -gt 32) {
            throw "CIDR prefix '$CidrPrefix' is invalid. Must be between 0 and 32."
        }
    }

    process {
        # Validate and parse the subnet address
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "Invalid IPv4 address: '$SubnetAddress'. Must be a valid IPv4 dotted decimal address."
        }

        $ipAddress = [System.Net.IPAddress]::Parse($SubnetAddress)

        # Ensure the address is IPv4, not IPv6
        if ($ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not an IPv4 address."
        }

        # Extract the four octets from the IPv4 address
        $octets = $ipAddress.GetAddressBytes()

        # Convert octets to uint32 (network byte order: big-endian)
        [uint32]$ipUint32 = (
            ([uint32]$octets[0] -shl 24) +
            ([uint32]$octets[1] -shl 16) +
            ([uint32]$octets[2] -shl 8) +
            [uint32]$octets[3]
        )

        # Create subnet mask: set the first CidrPrefix bits to 1, rest to 0
        [uint32]$maskBits = if ($CidrPrefix -eq 0) { 0 } else { ([uint32]0xFFFFFFFF -shl (32 - $CidrPrefix)) }

        # Calculate network address by applying the mask
        [uint32]$networkUint32 = $ipUint32 -band $maskBits

        # Verify that the provided address aligns with the subnet boundary
        if ($ipUint32 -ne $networkUint32) {
            throw "Address '$SubnetAddress' does not align with the /$CidrPrefix subnet boundary. Expected: $([System.Net.IPAddress]::new([byte[]]@(
                [byte](($networkUint32 -shr 24) -band 0xFF),
                [byte](($networkUint32 -shr 16) -band 0xFF),
                [byte](($networkUint32 -shr 8) -band 0xFF),
                [byte]($networkUint32 -band 0xFF)
            ))).ToString()"
        }

        # Calculate the broadcast address: set all host bits to 1
        [uint32]$hostBitsMask = 0xFFFFFFFF -bxor $maskBits
        [uint32]$broadcastUint32 = $networkUint32 -bor $hostBitsMask

        # Calculate the number of usable hosts (2^host_bits - 2)
        [int]$hostBits = 32 - $CidrPrefix
        [uint64]$totalAddresses = [Math]::Pow(2, $hostBits)

        # Build result array
        [System.Collections.Generic.List[string]]$results = [System.Collections.Generic.List[string]]::new()

        # Add network address if requested
        if ($IncludeNetwork) {
            $networkBytes = @(
                [byte](($networkUint32 -shr 24) -band 0xFF),
                [byte](($networkUint32 -shr 16) -band 0xFF),
                [byte](($networkUint32 -shr 8) -band 0xFF),
                [byte]($networkUint32 -band 0xFF)
            )
            $results.Add([System.Net.IPAddress]::new($networkBytes).ToString())
        }

        # For /31 (point-to-point link), both addresses are usable per RFC 3021
        # For /32 (single host), only one address exists
        if ($hostBits -eq 0) {
            # /32 - single host, no additional hosts
        }
        elseif ($hostBits -eq 1) {
            # /31 - both are usable (RFC 3021)
            [uint32]$hostStart = $networkUint32 + 1
            [uint32]$hostEnd = $broadcastUint32

            for ([uint32]$hostUint32 = $hostStart; $hostUint32 -le $hostEnd; $hostUint32++) {
                $hostBytes = @(
                    [byte](($hostUint32 -shr 24) -band 0xFF),
                    [byte](($hostUint32 -shr 16) -band 0xFF),
                    [byte](($hostUint32 -shr 8) -band 0xFF),
                    [byte]($hostUint32 -band 0xFF)
                )
                $results.Add([System.Net.IPAddress]::new($hostBytes).ToString())
            }
        }
        else {
            # Standard subnets: exclude network (.0) and broadcast (last address)
            [uint32]$hostStart = $networkUint32 + 1
            [uint32]$hostEnd = $broadcastUint32 - 1

            for ([uint32]$hostUint32 = $hostStart; $hostUint32 -le $hostEnd; $hostUint32++) {
                $hostBytes = @(
                    [byte](($hostUint32 -shr 24) -band 0xFF),
                    [byte](($hostUint32 -shr 16) -band 0xFF),
                    [byte](($hostUint32 -shr 8) -band 0xFF),
                    [byte]($hostUint32 -band 0xFF)
                )
                $results.Add([System.Net.IPAddress]::new($hostBytes).ToString())
            }
        }

        # Add broadcast address if requested
        if ($IncludeNetwork) {
            $broadcastBytes = @(
                [byte](($broadcastUint32 -shr 24) -band 0xFF),
                [byte](($broadcastUint32 -shr 16) -band 0xFF),
                [byte](($broadcastUint32 -shr 8) -band 0xFF),
                [byte]($broadcastUint32 -band 0xFF)
            )
            $results.Add([System.Net.IPAddress]::new($broadcastBytes).ToString())
        }

        # Return as string array
        return $results.ToArray()
    }
}
