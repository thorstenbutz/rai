function Get-IPv4SubnetHost {
    <#
    .SYNOPSIS
        Gets the host IPv4 addresses in an IPv4 subnet.

    .DESCRIPTION
        Gets the usable host IPv4 addresses for a subnet identified by a subnet
        address and CIDR prefix length. The function validates that the supplied
        IPv4 address is a strict dotted-quad IPv4 address, that the prefix length
        is in the CIDR range 0 through 32, and that the supplied address is on the
        subnet boundary for the specified prefix length.

        By default, the network and broadcast addresses are excluded. Use the
        IncludeNetwork switch to prepend the network address and append the
        broadcast address to the returned string array.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

        Returns 192.168.1.1 and 192.168.1.2.

    .EXAMPLE
        [pscustomobject]@{
            SubnetAddress = '10.0.0.0'
            PrefixLength  = 30
        } | Get-IPv4SubnetHost

        Uses pipeline input by property name to return the host addresses in
        10.0.0.0/30.

    .EXAMPLE
        Get-IPv4SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

        Includes boundaries by returning the network address first, followed by
        usable host addresses, and then the broadcast address.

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

    begin {
        function ConvertTo-IPv4String {
            param (
                [Parameter(Mandatory = $true)]
                [uint32]
                $AddressInteger
            )

            $addressBytes = [byte[]] @(
                [byte]([uint32]([uint32]$AddressInteger -shr [uint32]24) -band [uint32]255), # Select the high-order octet from the 32-bit IPv4 value.
                [byte]([uint32]([uint32]$AddressInteger -shr [uint32]16) -band [uint32]255), # Select the second octet from the 32-bit IPv4 value.
                [byte]([uint32]([uint32]$AddressInteger -shr [uint32]8) -band [uint32]255),  # Select the third octet from the 32-bit IPv4 value.
                [byte]([uint32]$AddressInteger -band [uint32]255)                            # Select the low-order octet from the 32-bit IPv4 value.
            )

            $ipAddress = New-Object -TypeName System.Net.IPAddress -ArgumentList (, $addressBytes)
            $ipAddress.ToString()
        }
    }

    process {
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "CIDR prefix length '$PrefixLength' is invalid. Specify an integer from 0 through 32."
        }

        if ($SubnetAddress -notmatch '^(?:\d{1,3}\.){3}\d{1,3}$') {
            throw "IPv4 subnet address '$SubnetAddress' is invalid. Specify a dotted-quad IPv4 address."
        }

        $octetText = $SubnetAddress -split '\.'
        $octets = New-Object -TypeName 'System.Collections.Generic.List[byte]'

        foreach ($octet in $octetText) {
            $octetValue = 0

            if (-not [int]::TryParse($octet, [ref]$octetValue) -or $octetValue -lt 0 -or $octetValue -gt 255) {
                throw "IPv4 subnet address '$SubnetAddress' is invalid. Each octet must be an integer from 0 through 255."
            }

            $octets.Add([byte]$octetValue)
        }

        $addressInteger = [uint32](
            [uint32]([uint32]$octets[0] -shl [uint32]24) -bor # Move the first octet into the high-order byte of the IPv4 integer.
            [uint32]([uint32]$octets[1] -shl [uint32]16) -bor # Move the second octet into its network-order position.
            [uint32]([uint32]$octets[2] -shl [uint32]8) -bor  # Move the third octet into its network-order position.
            [uint32]$octets[3]                                # Keep the fourth octet as the low-order byte.
        )

        if ($PrefixLength -eq 0) {
            $subnetMask = [uint32]0 # A /0 CIDR mask has no network bits set.
        }
        else {
            $subnetMask = [uint32]([uint32]::MaxValue -shl [uint32](32 - $PrefixLength)) # Shift contiguous one bits into the network portion of the mask.
        }

        $hostMask = [uint32]([uint32]::MaxValue -bxor [uint32]$subnetMask) # Invert the subnet mask within 32 bits to identify host bits.
        $networkInteger = [uint32]([uint32]$addressInteger -band [uint32]$subnetMask) # Clear host bits to calculate the network address.
        $broadcastInteger = [uint32]([uint32]$networkInteger -bor [uint32]$hostMask) # Set host bits to calculate the broadcast address.

        if ($addressInteger -ne $networkInteger) {
            $expectedSubnet = ConvertTo-IPv4String -AddressInteger $networkInteger
            throw "IPv4 subnet address '$SubnetAddress' is not on the subnet boundary for /$PrefixLength. Expected '$expectedSubnet'."
        }

        $output = New-Object -TypeName 'System.Collections.Generic.List[string]'

        if ($IncludeNetwork.IsPresent) {
            $output.Add((ConvertTo-IPv4String -AddressInteger $networkInteger))
        }

        if ($broadcastInteger -gt $networkInteger -and ([uint64]$broadcastInteger - [uint64]$networkInteger) -gt 1) {
            $firstHostInteger = [uint64]$networkInteger + [uint64]1 # Move one address past the network address to find the first usable host.
            $lastHostInteger = [uint64]$broadcastInteger - [uint64]1 # Move one address before the broadcast address to find the last usable host.

            for ($hostInteger = $firstHostInteger; $hostInteger -le $lastHostInteger; $hostInteger++) {
                $output.Add((ConvertTo-IPv4String -AddressInteger ([uint32]$hostInteger)))
            }
        }

        if ($IncludeNetwork.IsPresent) {
            $output.Add((ConvertTo-IPv4String -AddressInteger $broadcastInteger))
        }

        [string[]]$output.ToArray()
    }
}
