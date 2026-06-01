function Get-SubnetAddress {
    <#
    .SYNOPSIS
        Calculates and outputs IPv4 addresses in a given subnet.

    .DESCRIPTION
        This advanced function takes a network address and CIDR prefix length, validates that the 
        provided address is a valid subnet boundary, and outputs the IP addresses within 
        that subnet as an array of strings. By default, it outputs only the usable host 
        addresses. The -IncludeNetwork switch includes the network and broadcast addresses 
        at the beginning and end of the output, respectively.

    .EXAMPLE
        Get-SubnetAddress -NetworkAddress '192.168.1.0' -PrefixLength 24
        Outputs all 254 host addresses from 192.168.1.1 to 192.168.1.254.

    .EXAMPLE
        [pscustomobject]@{NetworkAddress='10.0.0.0'; PrefixLength=30} | Get-SubnetAddress
        Outputs host addresses 10.0.0.1 and 10.0.0.2 via the pipeline.

    .EXAMPLE
        Get-SubnetAddress -NetworkAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork
        Outputs 172.16.0.0, 172.16.0.1, 172.16.0.2, and 172.16.0.3, including boundaries.

    .LINK
        https://datatracker.ietf.org/doc/html/rfc950
    .LINK
        https://datatracker.ietf.org/doc/html/rfc1878
    .LINK
        https://datatracker.ietf.org/doc/html/rfc4632
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [ValidateScript({
            $ip = $null
            if ([System.Net.IPAddress]::TryParse($_, [ref]$ip) -and $ip.AddressFamily -eq 'InterNetwork') {
                $true
            } else {
                throw "'$_' is not a valid IPv4 address."
            }
        })]
        [string]$NetworkAddress,

        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName=$true)]
        [switch]$IncludeNetwork
    )

    process {
        # Parse the IP string to an IPAddress object and convert it to a uint32 integer
        $ip = [System.Net.IPAddress]::Parse($NetworkAddress)
        $ipBytes = $ip.GetAddressBytes()
        if ([System.BitConverter]::IsLittleEndian) {
            [Array]::Reverse($ipBytes)
        }
        [uint32]$ipInt = [System.BitConverter]::ToUInt32($ipBytes, 0)

        # Calculate subnet mask integer
        [uint32]$mask = [uint32]0
        if ($PrefixLength -gt 0) {
            # Shift bits left based on prefix length. All operands are explicitly cast to [uint32]. Max IPv4 value is 4294967295.
            [uint32]$mask = [uint32]4294967295 -shl ([uint32]32 - [uint32]$PrefixLength)
        }

        # Calculate network address integer by performing a bitwise AND between the IP and the mask
        [uint32]$networkInt = [uint32]$ipInt -band [uint32]$mask

        # Validate that the provided address strictly matches the subnet boundary
        if ($networkInt -ne $ipInt) {
            throw "The provided address '$NetworkAddress' is not a valid subnet boundary for a /$PrefixLength network."
        }

        # Calculate wildcard integer by performing a bitwise XOR with max IPv4 value
        [uint32]$wildcard = [uint32]4294967295 -bxor [uint32]$mask
        
        # Calculate broadcast address integer by performing a bitwise OR between network and wildcard
        [uint32]$broadcastInt = [uint32]$networkInt -bor [uint32]$wildcard

        [System.Collections.Generic.List[string]]$results = [System.Collections.Generic.List[string]]::new()

        # Add Network address if requested
        if ($IncludeNetwork) {
            $netBytes = [System.BitConverter]::GetBytes([uint32]$networkInt)
            if ([System.BitConverter]::IsLittleEndian) { [Array]::Reverse($netBytes) }
            $results.Add(([System.Net.IPAddress]::new($netBytes)).ToString())
        }

        # Host generation bounds
        [uint32]$start = $networkInt + [uint32]1
        [uint32]$end = $broadcastInt - [uint32]1

        # Calculate hosts (only if prefix length allows for valid usable hosts between boundaries)
        if ($PrefixLength -le 30) {
            for ([uint32]$i = $start; $i -le $end; $i++) {
                $hostBytes = [System.BitConverter]::GetBytes([uint32]$i)
                if ([System.BitConverter]::IsLittleEndian) { [Array]::Reverse($hostBytes) }
                $results.Add(([System.Net.IPAddress]::new($hostBytes)).ToString())
            }
        }

        # Add Broadcast address if requested (exclude /32 as it is the same as the network address)
        if ($IncludeNetwork -and ($PrefixLength -lt 32)) {
            $bcastBytes = [System.BitConverter]::GetBytes([uint32]$broadcastInt)
            if ([System.BitConverter]::IsLittleEndian) { [Array]::Reverse($bcastBytes) }
            $results.Add(([System.Net.IPAddress]::new($bcastBytes)).ToString())
        }

        # Return string array of IP addresses
        if ($results.Count -gt 0) {
            return [string[]]$results.ToArray()
        }
    }
}
