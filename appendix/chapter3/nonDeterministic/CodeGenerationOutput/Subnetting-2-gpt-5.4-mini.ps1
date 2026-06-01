function Get-SubnetHosts {
    <#
    .SYNOPSIS
    Returns the usable host addresses for an IPv4 subnet.

    .DESCRIPTION
    Get-SubnetHosts validates a dotted-decimal IPv4 subnet address and CIDR prefix length,
    confirms that the supplied address is the subnet boundary for the prefix, and returns
    the usable host addresses as [string[]]. By default, the network and broadcast addresses
    are excluded. Use -IncludeNetwork to prepend the network address and append the broadcast
    address to the same output.

    /31 and /32 subnets are valid inputs, but they produce no usable host addresses when the
    network and broadcast boundaries are excluded.

    .PARAMETER SubnetAddress
    The IPv4 subnet address in dotted-decimal notation.

    .PARAMETER PrefixLength
    The CIDR prefix length, from 0 through 32.

    .PARAMETER IncludeNetwork
    Include the network address at the start of the output and the broadcast address at the end.
    Alias: IncludeBoundaries.

    .EXAMPLE
    Get-SubnetHosts -SubnetAddress '192.168.10.0' -PrefixLength 24

    Returns the usable hosts in 192.168.10.0/24.

    .EXAMPLE
    [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHosts

    Accepts pipeline input by property name and returns the usable hosts for 10.0.0.0/30.

    .EXAMPLE
    Get-SubnetHosts -SubnetAddress '172.16.4.0' -PrefixLength 29 -IncludeBoundaries

    Returns the network address, usable hosts, and broadcast address for 172.16.4.0/29.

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
        [Parameter(Mandatory, ValueFromPipelineByPropertyName, Position = 0)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName, Position = 1)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName, Position = 2)]
        [Alias('IncludeBoundaries')]
        [switch]$IncludeNetwork
    )

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw 'PrefixLength must be an integer in the range 0 through 32.'
        }

        if ($SubnetAddress -notmatch '^(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}$') {
            throw 'SubnetAddress must be a valid dotted-decimal IPv4 address.'
        }

        $Octets = $SubnetAddress.Split('.')
        [uint32]$AddressValue = (
            ([uint32]$Octets[0] -shl [uint32]24) -bor `
            ([uint32]$Octets[1] -shl [uint32]16) -bor `
            ([uint32]$Octets[2] -shl [uint32]8) -bor `
            [uint32]$Octets[3]
        )

        [uint32]$SubnetMask = if ($PrefixLength -eq 0) { [uint32]0 } else { [uint32]([uint32]::MaxValue -shl [uint32](32 - $PrefixLength)) } # Build the subnet mask from the CIDR prefix.
        [uint32]$NetworkValue = [uint32]$AddressValue -band [uint32]$SubnetMask # Apply the mask to isolate the network address.

        if ([uint32]$NetworkValue -ne [uint32]$AddressValue) {
            throw 'SubnetAddress must be the network boundary for the supplied prefix length.'
        }

        [uint32]$BroadcastValue = [uint32]$NetworkValue -bor [uint32]([uint32]::MaxValue -bxor [uint32]$SubnetMask) # Set all host bits to 1 to derive the broadcast address.

        [System.Collections.Generic.List[string]]$Results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            $NetworkBytes = [byte[]]@(
                [byte]((([uint32]$NetworkValue -shr [uint32]24) -band [uint32]255)),
                [byte]((([uint32]$NetworkValue -shr [uint32]16) -band [uint32]255)),
                [byte]((([uint32]$NetworkValue -shr [uint32]8) -band [uint32]255)),
                [byte](([uint32]$NetworkValue -band [uint32]255))
            )
            [void]$Results.Add([System.Net.IPAddress]::new($NetworkBytes).ToString())
        }

        if ($PrefixLength -lt 31) {
            [uint32]$FirstHost = [uint32]($NetworkValue + [uint32]1) # Move past the network address to the first usable host.
            [uint32]$LastHost = [uint32]($BroadcastValue - [uint32]1) # Move before the broadcast address to the last usable host.

            for ($Current = [uint32]$FirstHost; $Current -le [uint32]$LastHost; $Current = [uint32]($Current + [uint32]1)) {
                $CurrentBytes = [byte[]]@(
                    [byte]((([uint32]$Current -shr [uint32]24) -band [uint32]255)),
                    [byte]((([uint32]$Current -shr [uint32]16) -band [uint32]255)),
                    [byte]((([uint32]$Current -shr [uint32]8) -band [uint32]255)),
                    [byte](([uint32]$Current -band [uint32]255))
                )
                [void]$Results.Add([System.Net.IPAddress]::new($CurrentBytes).ToString())
            }
        }

        if ($IncludeNetwork) {
            $BroadcastBytes = [byte[]]@(
                [byte]((([uint32]$BroadcastValue -shr [uint32]24) -band [uint32]255)),
                [byte]((([uint32]$BroadcastValue -shr [uint32]16) -band [uint32]255)),
                [byte]((([uint32]$BroadcastValue -shr [uint32]8) -band [uint32]255)),
                [byte](([uint32]$BroadcastValue -band [uint32]255))
            )
            [void]$Results.Add([System.Net.IPAddress]::new($BroadcastBytes).ToString())
        }

        [string[]]$Results.ToArray()
    }
}
