function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
        Gets IPv4 host addresses in a CIDR subnet.

    .DESCRIPTION
        Gets the IPv4 host addresses for a subnet address and CIDR prefix length.
        The subnet address must be a valid dotted-decimal IPv4 address and must
        match the subnet boundary for the supplied prefix length. By default,
        only usable host addresses are returned; the network and broadcast
        addresses are excluded.

        Use IncludeNetwork to include the subnet boundary addresses in the same
        string array output: the network address is prepended and the broadcast
        address is appended.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

        Returns the usable host addresses 192.168.1.1 and 192.168.1.2.

    .EXAMPLE
        [pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } | Get-IPv4SubnetHost

        Uses pipeline input by property name to return the usable host addresses
        for 10.0.0.0/29.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

        Includes the subnet boundary addresses. The returned string array starts
        with 172.16.0.0, contains the usable host addresses, and ends with
        172.16.0.3.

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
            throw "CIDR prefix length '$PrefixLength' is invalid. Specify an integer from 0 through 32."
        }

        if ([string]::IsNullOrWhiteSpace($SubnetAddress)) {
            throw 'SubnetAddress is required and cannot be empty.'
        }

        if ($SubnetAddress -notmatch '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$') {
            throw "SubnetAddress '$SubnetAddress' is not a valid dotted-decimal IPv4 address."
        }

        [uint32[]]$octets = foreach ($octet in $SubnetAddress.Split('.')) {
            [uint32]$value = 0
            if (-not [uint32]::TryParse($octet, [ref]$value) -or $value -gt 255) {
                throw "SubnetAddress '$SubnetAddress' is not a valid dotted-decimal IPv4 address."
            }

            $value
        }

        [uint32]$addressValue = (($octets[0] -shl 24) -bor ($octets[1] -shl 16) -bor ($octets[2] -shl 8) -bor $octets[3]) # Convert IPv4 octets to a single unsigned 32-bit integer for subnet math.

        if ($PrefixLength -eq 0) {
            [uint32]$mask = [uint32]0 # A /0 prefix has no network bits, so the subnet mask is 0.0.0.0.
        }
        else {
            [uint32]$allBits = [uint32]::MaxValue # Represents all 32 IPv4 bits set to 1 without using a bare hexadecimal literal.
            [uint32]$hostBitCount = [uint32](32 - $PrefixLength) # Number of host bits that must be zero in the subnet address.
            [uint32]$mask = [uint32]($allBits -shl $hostBitCount) # Shift the all-ones value left to retain prefix bits and clear host bits.
        }

        [uint32]$networkValue = [uint32]($addressValue -band $mask) # Apply the mask to derive the numeric network address.

        if ($addressValue -ne $networkValue) {
            $networkAddress = [System.Net.IPAddress]::new([byte[]]@(
                [byte](($networkValue -shr 24) -band [uint32]255), # Extract the first octet from the network integer.
                [byte](($networkValue -shr 16) -band [uint32]255), # Extract the second octet from the network integer.
                [byte](($networkValue -shr 8) -band [uint32]255),  # Extract the third octet from the network integer.
                [byte]($networkValue -band [uint32]255)           # Extract the fourth octet from the network integer.
            )).ToString()

            throw "SubnetAddress '$SubnetAddress' does not match the /$PrefixLength subnet boundary. Expected '$networkAddress'."
        }

        [uint32]$wildcardMask = [uint32]([uint32]::MaxValue -bxor $mask) # Invert the mask with XOR to get host bits without using -bnot 0.
        [uint32]$broadcastValue = [uint32]($networkValue -bor $wildcardMask) # Set every host bit to 1 to derive the broadcast address.
        [uint32]$firstHostValue = [uint32]($networkValue + [uint32]1) # First usable host follows the network address.
        [uint32]$lastHostValue = [uint32]($broadcastValue - [uint32]1) # Last usable host precedes the broadcast address.

        $addresses = New-Object 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork.IsPresent) {
            $networkBytes = [byte[]]@(
                [byte](($networkValue -shr 24) -band [uint32]255), # Extract the first octet from the network integer.
                [byte](($networkValue -shr 16) -band [uint32]255), # Extract the second octet from the network integer.
                [byte](($networkValue -shr 8) -band [uint32]255),  # Extract the third octet from the network integer.
                [byte]($networkValue -band [uint32]255)           # Extract the fourth octet from the network integer.
            )
            $addresses.Add([System.Net.IPAddress]::new($networkBytes).ToString())
        }

        if ($firstHostValue -le $lastHostValue) {
            for ([uint32]$hostValue = $firstHostValue; $hostValue -le $lastHostValue; $hostValue++) {
                $hostBytes = [byte[]]@(
                    [byte](($hostValue -shr 24) -band [uint32]255), # Extract the first octet from the host integer.
                    [byte](($hostValue -shr 16) -band [uint32]255), # Extract the second octet from the host integer.
                    [byte](($hostValue -shr 8) -band [uint32]255),  # Extract the third octet from the host integer.
                    [byte]($hostValue -band [uint32]255)           # Extract the fourth octet from the host integer.
                )

                $addresses.Add([System.Net.IPAddress]::new($hostBytes).ToString())
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $broadcastBytes = [byte[]]@(
                [byte](($broadcastValue -shr 24) -band [uint32]255), # Extract the first octet from the broadcast integer.
                [byte](($broadcastValue -shr 16) -band [uint32]255), # Extract the second octet from the broadcast integer.
                [byte](($broadcastValue -shr 8) -band [uint32]255),  # Extract the third octet from the broadcast integer.
                [byte]($broadcastValue -band [uint32]255)           # Extract the fourth octet from the broadcast integer.
            )
            $addresses.Add([System.Net.IPAddress]::new($broadcastBytes).ToString())
        }

        return ,[string[]]$addresses.ToArray()
    }
}
