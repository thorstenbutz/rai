<#
.SYNOPSIS
    Retrieves the IPv4 host addresses for a given subnet.

.DESCRIPTION
    This function calculates and returns the valid host IP addresses for an IPv4 subnet based on the provided network address and CIDR prefix length.
    It validates that the input network address is a valid boundary for the given CIDR prefix and conforms to valid IPv4 format.
    By default, it returns only host addresses (excluding the network and broadcast addresses).
    Use the -IncludeNetwork switch to prepend the network address and append the broadcast address to the output array.

.PARAMETER NetworkAddress
    The IPv4 subnet address as a string (e.g., '192.168.1.0'). Must be a valid subnet boundary for the specified PrefixLength.

.PARAMETER PrefixLength
    The CIDR prefix length for the subnet (0 to 32).

.PARAMETER IncludeNetwork
    If specified, prepends the network address and appends the broadcast address to the output string array.

.EXAMPLE
    Get-IPv4SubnetHost -NetworkAddress '192.168.1.0' -PrefixLength 24
    Gets all 254 host IP addresses for the 192.168.1.0/24 subnet.

.EXAMPLE
    [PSCustomObject]@{NetworkAddress='10.0.0.0'; PrefixLength=30} | Get-IPv4SubnetHost
    Gets the host IPs for a /30 subnet via the pipeline.

.EXAMPLE
    Get-IPv4SubnetHost -NetworkAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork
    Gets the host IPs for the subnet, including the network and broadcast boundaries (demonstrating the -IncludeBoundaries equivalent).

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-IPv4SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [ValidateNotNullOrEmpty()]
        [string]$NetworkAddress,

        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName=$true)]
        [switch]$IncludeNetwork
    )

    process {
        # Validate IPv4 format natively
        $ip = $null
        if (-not [System.Net.IPAddress]::TryParse($NetworkAddress, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Invalid IPv4 address format: '$NetworkAddress'"
        }

        # Retrieve bytes and ensure host byte order (handling Endianness)
        $bytes = $ip.GetAddressBytes()
        if ([BitConverter]::IsLittleEndian) {
            [Array]::Reverse($bytes)
        }
        [uint32]$ipInt = [BitConverter]::ToUInt32($bytes, 0)

        # 4294967295 is the maximum value for a 32-bit unsigned integer (all 32 bits set to 1).
        # We avoid using hex literals like 0xFFFFFFFF or -bnot 0 per requirements.
        [uint32]$allOnes = [uint32]4294967295

        if ($PrefixLength -eq 0) {
            [uint32]$maskInt = [uint32]0
        } else {
            # Subnet Mask = all ones shifted left by (32 - PrefixLength)
            [uint32]$maskInt = [uint32]$allOnes -shl [int]([uint32]32 - [uint32]$PrefixLength)
        }

        # Validate subnet boundary: Network Address = IP bitwise AND Subnet Mask
        [uint32]$expectedNetworkInt = [uint32]$ipInt -band [uint32]$maskInt
        if ([uint32]$ipInt -ne [uint32]$expectedNetworkInt) {
            throw "The address '$NetworkAddress' is not the network boundary for a /$PrefixLength subnet."
        }

        # Calculate inverted mask using bitwise XOR with all ones
        [uint32]$invertedMask = [uint32]$allOnes -bxor [uint32]$maskInt

        # Broadcast Address = Network Address bitwise OR Inverted Mask
        [uint32]$broadcastInt = [uint32]$expectedNetworkInt -bor [uint32]$invertedMask

        # Collect IPs in a generic list
        $outputList = [System.Collections.Generic.List[string]]::new()

        # Helper scriptblock to format [uint32] to an IPv4 [string] via [System.Net.IPAddress]
        $ConvertIntToIP = {
            param([uint32]$Value)
            $outBytes = [BitConverter]::GetBytes([uint32]$Value)
            if ([BitConverter]::IsLittleEndian) {
                [Array]::Reverse($outBytes)
            }
            return ([System.Net.IPAddress]::new($outBytes)).ToString()
        }

        # Handle /32 and /31 edge cases explicitly (no normal host addresses available)
        if ($PrefixLength -ge 31) {
            if ($IncludeNetwork) {
                $outputList.Add((& $ConvertIntToIP [uint32]$expectedNetworkInt))
                if ($PrefixLength -eq 31) {
                    $outputList.Add((& $ConvertIntToIP [uint32]$broadcastInt))
                }
            }
        } else {
            if ($IncludeNetwork) {
                $outputList.Add((& $ConvertIntToIP [uint32]$expectedNetworkInt))
            }

            # First Host = Network Address + 1
            [uint32]$startIp = [uint32]$expectedNetworkInt + [uint32]1
            # Last Host = Broadcast Address - 1
            [uint32]$endIp = [uint32]$broadcastInt - [uint32]1

            for ([uint32]$current = [uint32]$startIp; [uint32]$current -le [uint32]$endIp; $current++) {
                $outputList.Add((& $ConvertIntToIP [uint32]$current))
            }

            if ($IncludeNetwork) {
                $outputList.Add((& $ConvertIntToIP [uint32]$broadcastInt))
            }
        }

        # Return string array explicitly
        return [string[]]$outputList.ToArray()
    }
}