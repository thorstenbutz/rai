function Get-IPv4SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]$IncludeNetwork
    )

    begin {
        function ConvertTo-UInt32FromIPv4 {
            param([System.Net.IPAddress]$Address)
            $bytes = $Address.GetAddressBytes()
            [array]::Reverse($bytes)
            return [uint32][System.BitConverter]::ToUInt32($bytes, 0)
        }

        function ConvertTo-IPv4FromUInt32 {
            param([uint32]$Value)
            $bytes = [System.BitConverter]::GetBytes($Value)
            [array]::Reverse($bytes)
            return [System.Net.IPAddress]::new($bytes)
        }
    }

    process {
        # Validate IPv4 address
        $ip = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$ip)) {
            throw "SubnetAddress is not a valid IP address: $SubnetAddress"
        }
        if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "SubnetAddress must be an IPv4 address: $SubnetAddress"
        }

        # Build subnet mask using bitwise operations
        $allOnes = [uint32]::MaxValue
        $mask = if ($PrefixLength -eq 0) {
            [uint32]0
        }
        else {
            # Shift mask left, keeping as uint32 for bitwise correctness
            $allOnes -shl (32 - $PrefixLength)  # bitwise shift to build subnet mask
        }

        $ipValue = ConvertTo-UInt32FromIPv4 -Address $ip

        # Verify subnet boundary by checking host bits are zero
        $networkValue = $ipValue -band $mask  # bitwise AND to derive network address
        if ($networkValue -ne $ipValue) {
            throw "SubnetAddress does not align with the subnet boundary for /$PrefixLength"
        }

        $broadcastValue = $networkValue -bor (-bnot $mask)  # bitwise OR with inverted mask for broadcast

        $results = New-Object System.Collections.Generic.List[string]

        if ($IncludeNetwork) {
            $results.Add((ConvertTo-IPv4FromUInt32 -Value $networkValue).ToString())
        }

        if ($PrefixLength -lt 31) {
            $firstHost = $networkValue + [uint32]1
            $lastHost = $broadcastValue - [uint32]1

            for ($current = $firstHost; $current -le $lastHost; $current++) {
                $results.Add((ConvertTo-IPv4FromUInt32 -Value $current).ToString())
            }
        }

        if ($IncludeNetwork) {
            $results.Add((ConvertTo-IPv4FromUInt32 -Value $broadcastValue).ToString())
        }

        $results.ToArray()
    }
}

<#[
.SYNOPSIS
Returns IPv4 host addresses for a subnet.

.DESCRIPTION
Get-IPv4SubnetHost returns the host IP addresses for a given IPv4 subnet specified
by a subnet address and CIDR prefix length. The function validates the IPv4 address,
CIDR range, and subnet boundary. By default, it returns host addresses only, excluding
network and broadcast. Use -IncludeNetwork to include network and broadcast addresses
at the beginning and end of the returned list.

.EXAMPLE
Get-IPv4SubnetHost -SubnetAddress 192.168.10.0 -PrefixLength 24

.EXAMPLE
[pscustomobject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-IPv4SubnetHost

.EXAMPLE
Get-IPv4SubnetHost -SubnetAddress 172.16.1.0 -PrefixLength 29 -IncludeNetwork

.LINK
https://www.rfc-editor.org/rfc/rfc950

.LINK
https://www.rfc-editor.org/rfc/rfc1878

.LINK
https://www.rfc-editor.org/rfc/rfc4632
#>
