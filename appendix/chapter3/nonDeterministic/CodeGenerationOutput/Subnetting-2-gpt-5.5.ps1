function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
        Gets host addresses from an IPv4 subnet.

    .DESCRIPTION
        Gets the usable host IPv4 addresses for a subnet address and CIDR prefix length.
        The subnet address must be a valid IPv4 address and must match the subnet boundary
        for the specified prefix length. By default, the network and broadcast addresses are
        excluded. Use IncludeNetwork to include the boundary addresses in the returned string
        array.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '192.0.2.0' -PrefixLength 30

        Returns the usable host addresses in the 192.0.2.0/30 subnet.

    .EXAMPLE
        [pscustomobject]@{ SubnetAddress = '198.51.100.0'; PrefixLength = 29 } | Get-IPv4SubnetHost

        Accepts subnet information from the pipeline by property name and returns usable host
        addresses in the 198.51.100.0/29 subnet.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '203.0.113.0' -PrefixLength 30 -IncludeNetwork

        Includes boundaries by prepending the network address and appending the broadcast
        address to the host-address output.

    .LINK
        https://www.rfc-editor.org/rfc/rfc950

    .LINK
        https://www.rfc-editor.org/rfc/rfc1878

    .LINK
        https://www.rfc-editor.org/rfc/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw 'CIDR prefix length must be an integer from 0 through 32.'
        }

        if ([string]::IsNullOrWhiteSpace($SubnetAddress)) {
            throw 'SubnetAddress must be a valid IPv4 address.'
        }

        $octets = $SubnetAddress.Split('.')
        if ($octets.Count -ne 4) {
            throw "SubnetAddress '$SubnetAddress' must be a valid dotted-decimal IPv4 address."
        }

        $addressBytes = New-Object 'byte[]' 4
        for ($index = 0; $index -lt 4; $index++) {
            $octetValue = 0
            if (-not [int]::TryParse($octets[$index], [ref] $octetValue)) {
                throw "SubnetAddress '$SubnetAddress' must contain only decimal IPv4 octets."
            }

            if ($octetValue -lt 0 -or $octetValue -gt 255) {
                throw "SubnetAddress '$SubnetAddress' contains an IPv4 octet outside the range 0 through 255."
            }

            $addressBytes[$index] = [byte] $octetValue
        }

        $ipAddress = [System.Net.IPAddress]::new($addressBytes)

        $addressValue = ([uint32] $addressBytes[0] -shl 24) -bor `
            ([uint32] $addressBytes[1] -shl 16) -bor `
            ([uint32] $addressBytes[2] -shl 8) -bor `
            [uint32] $addressBytes[3] # Convert IPv4 bytes from network byte order to one unsigned 32-bit value.

        if ($PrefixLength -eq 0) {
            $mask = [uint32] 0 # A /0 mask has no network bits set.
        }
        else {
            $mask = [uint32] ([uint32]::MaxValue -shl [uint32] (32 - $PrefixLength)) # Create the CIDR mask by shifting all one-bits left.
        }

        $wildcardMask = [uint32] ([uint32]::MaxValue -bxor $mask) # Invert the subnet mask within 32 bits to get host bits.
        $networkValue = [uint32] ($addressValue -band $mask) # Apply the mask to calculate the network address.
        $broadcastValue = [uint32] ($networkValue -bor $wildcardMask) # Set all host bits to calculate the broadcast address.

        if ($addressValue -ne $networkValue) {
            $expectedSubnet = [System.Net.IPAddress]::new([byte[]] @(
                [byte] (($networkValue -shr 24) -band [uint32] 255),
                [byte] (($networkValue -shr 16) -band [uint32] 255),
                [byte] (($networkValue -shr 8) -band [uint32] 255),
                [byte] ($networkValue -band [uint32] 255)
            )).ToString()

            throw "SubnetAddress '$SubnetAddress' is not on a /$PrefixLength subnet boundary. Use '$expectedSubnet' instead."
        }

        $result = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork.IsPresent) {
            $networkString = [System.Net.IPAddress]::new([byte[]] @(
                [byte] (($networkValue -shr 24) -band [uint32] 255),
                [byte] (($networkValue -shr 16) -band [uint32] 255),
                [byte] (($networkValue -shr 8) -band [uint32] 255),
                [byte] ($networkValue -band [uint32] 255)
            )).ToString()
            [void] $result.Add($networkString)
        }

        if ($broadcastValue -gt ($networkValue + [uint32] 1)) {
            for ($hostValue = [uint32] ($networkValue + [uint32] 1); $hostValue -lt $broadcastValue; $hostValue = [uint32] ($hostValue + [uint32] 1)) {
                $hostString = [System.Net.IPAddress]::new([byte[]] @(
                    [byte] (($hostValue -shr 24) -band [uint32] 255),
                    [byte] (($hostValue -shr 16) -band [uint32] 255),
                    [byte] (($hostValue -shr 8) -band [uint32] 255),
                    [byte] ($hostValue -band [uint32] 255)
                )).ToString() # Convert the unsigned 32-bit host value back to IPv4 dotted-decimal text.
                [void] $result.Add($hostString)
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $broadcastString = [System.Net.IPAddress]::new([byte[]] @(
                [byte] (($broadcastValue -shr 24) -band [uint32] 255),
                [byte] (($broadcastValue -shr 16) -band [uint32] 255),
                [byte] (($broadcastValue -shr 8) -band [uint32] 255),
                [byte] ($broadcastValue -band [uint32] 255)
            )).ToString()
            [void] $result.Add($broadcastString)
        }

        return [string[]] $result.ToArray()
    }
}
