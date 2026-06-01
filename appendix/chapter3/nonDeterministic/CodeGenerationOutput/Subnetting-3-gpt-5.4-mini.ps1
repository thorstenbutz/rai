#requires -Version 5.1

<##
.SYNOPSIS
Gets the usable IPv4 host addresses for a CIDR subnet.

.DESCRIPTION
Validates a dotted-decimal IPv4 subnet address and CIDR prefix length, confirms the
address is on the subnet boundary, and returns the usable host addresses as strings.
Use -IncludeNetwork to prepend the network address and append the broadcast address
in the same string array output.

.EXAMPLE
Get-SubnetHostAddresses -SubnetAddress '192.168.1.0' -PrefixLength 24

Returns the usable host addresses for the /24 subnet.

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHostAddresses

Reads the subnet address and prefix length from pipeline properties.

.EXAMPLE
Get-SubnetHostAddresses -SubnetAddress '203.0.113.0' -PrefixLength 29 -IncludeNetwork

Returns the network address, usable host addresses, and broadcast address in one
string array.

.LINK
https://www.rfc-editor.org/rfc/rfc950

.LINK
https://www.rfc-editor.org/rfc/rfc1878

.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>
function Get-SubnetHostAddresses {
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
        if ([string]::IsNullOrWhiteSpace($SubnetAddress)) {
            throw "Parameter 'SubnetAddress' must be a non-empty IPv4 address."
        }

        [System.Net.IPAddress]$ParsedAddress = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress.Trim(), [ref]$ParsedAddress)) {
            throw "Parameter 'SubnetAddress' must be a valid IPv4 address."
        }

        if ($ParsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Parameter 'SubnetAddress' must be an IPv4 address."
        }

        $AddressBytes = $ParsedAddress.GetAddressBytes()
        [uint32]$AddressValue = ([uint32]$AddressBytes[0] -shl 24) -bor ([uint32]$AddressBytes[1] -shl 16) -bor ([uint32]$AddressBytes[2] -shl 8) -bor [uint32]$AddressBytes[3] # Convert dotted IPv4 octets to a uint32 in network byte order.

        if ($PrefixLength -eq 0) {
            [uint32]$SubnetMask = [uint32]0
        }
        else {
            [uint32]$SubnetMask = [uint32](([uint32]4294967295) -shl (32 - [int]$PrefixLength)) # Build the subnet mask from the CIDR prefix length.
        }

        [uint32]$NetworkValue = $AddressValue -band $SubnetMask # Zero host bits to derive the network address.
        if ($NetworkValue -ne $AddressValue) {
            throw "The address '$SubnetAddress' is not on a /$PrefixLength subnet boundary."
        }

        [uint32]$WildcardMask = ([uint32]4294967295) -bxor $SubnetMask # Invert the subnet mask to get the host-bit mask.
        [uint32]$BroadcastValue = $NetworkValue -bor $WildcardMask # Set all host bits to derive the broadcast address.

        $Results = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork) {
            $NetworkBytes = [byte[]]@(
                [byte]((([uint32]$NetworkValue -shr 24) -band [uint32]255)),
                [byte]((([uint32]$NetworkValue -shr 16) -band [uint32]255)),
                [byte]((([uint32]$NetworkValue -shr 8) -band [uint32]255)),
                [byte](([uint32]$NetworkValue -band [uint32]255))
            )
            $null = $Results.Add(([System.Net.IPAddress]::new($NetworkBytes)).ToString())
        }

        if ($PrefixLength -lt 31) {
            [uint32]$FirstHostValue = $NetworkValue + [uint32]1 # Advance past the network address to the first usable host.
            [uint32]$LastHostValue  = $BroadcastValue - [uint32]1 # Step back from broadcast to the last usable host.

            for ([uint32]$CurrentValue = $FirstHostValue; $CurrentValue -le $LastHostValue; $CurrentValue = [uint32]($CurrentValue + [uint32]1)) {
                $HostBytes = [byte[]]@(
                    [byte]((([uint32]$CurrentValue -shr 24) -band [uint32]255)),
                    [byte]((([uint32]$CurrentValue -shr 16) -band [uint32]255)),
                    [byte]((([uint32]$CurrentValue -shr 8) -band [uint32]255)),
                    [byte](([uint32]$CurrentValue -band [uint32]255))
                )
                $null = $Results.Add(([System.Net.IPAddress]::new($HostBytes)).ToString())
            }
        }

        if ($IncludeNetwork) {
            $BroadcastBytes = [byte[]]@(
                [byte]((([uint32]$BroadcastValue -shr 24) -band [uint32]255)),
                [byte]((([uint32]$BroadcastValue -shr 16) -band [uint32]255)),
                [byte]((([uint32]$BroadcastValue -shr 8) -band [uint32]255)),
                [byte](([uint32]$BroadcastValue -band [uint32]255))
            )
            $null = $Results.Add(([System.Net.IPAddress]::new($BroadcastBytes)).ToString())
        }

        Write-Output -NoEnumerate ([string[]]$Results.ToArray())
    }
}
