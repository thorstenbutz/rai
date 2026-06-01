<#
.SYNOPSIS
    Generates a list of host IP addresses within a given IPv4 subnet.

.DESCRIPTION
    The Get-SubnetHost function calculates and returns all usable IPv4 host addresses
    for a specified subnet address and CIDR prefix length. It validates that the input
    parameters are correct and that the subnet address aligns with the subnet boundary.
    By default, it excludes the network and broadcast addresses, but they can be included
    by specifying the -IncludeNetwork switch (or its alias -IncludeBoundaries).

.PARAMETER SubnetAddress
    The IPv4 subnet address in dotted-quad notation (e.g., 192.168.1.0).
    Must be a valid subnet boundary address.

.PARAMETER PrefixLength
    The CIDR prefix length (0-32).

.PARAMETER IncludeNetwork
    If specified, includes the network address at the beginning and the broadcast address
    at the end of the returned string array. Supports the alias -IncludeBoundaries.

.EXAMPLE
    Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 29
    
    This example returns the usable host IP addresses in the 192.168.1.0/29 subnet:
    192.168.1.1
    192.168.1.2
    192.168.1.3
    192.168.1.4
    192.168.1.5
    192.168.1.6

.EXAMPLE
    [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 30 } | Get-SubnetHost
    
    This example demonstrates using pipeline input by property name to calculate
    usable host addresses for 10.0.0.0/30:
    10.0.0.1
    10.0.0.2

.EXAMPLE
    Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeBoundaries
    
    This example uses the -IncludeBoundaries alias (mapping to -IncludeNetwork) to prepend
    the network address (172.16.0.0) and append the broadcast address (172.16.0.3):
    172.16.0.0
    172.16.0.1
    172.16.0.2
    172.16.0.3

.LINK
    https://tools.ietf.org/html/rfc950

.LINK
    https://tools.ietf.org/html/rfc1878

.LINK
    https://tools.ietf.org/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias("IncludeBoundaries")]
        [switch]$IncludeNetwork
    )

    begin {
        # No initial state required across pipeline calls
    }

    process {
        # 1. Validate PrefixLength range (0-32)
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "Invalid CIDR prefix length: '$PrefixLength'. The prefix length must be an integer between 0 and 32."
        }

        # 2. Validate IPv4 address format (dotted-quad notation with octets 0-255)
        if ($SubnetAddress -notmatch '^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$') {
            throw "Invalid IPv4 address format: '$SubnetAddress'. Address must be in dotted-quad notation (e.g., 192.168.1.0)."
        }
        if ([int]$Matches[1] -gt 255 -or [int]$Matches[2] -gt 255 -or [int]$Matches[3] -gt 255 -or [int]$Matches[4] -gt 255) {
            throw "Invalid IPv4 address: '$SubnetAddress'. All octets must be between 0 and 255."
        }

        # Parse the valid IP string to IPAddress and extract bytes
        $IPAddress = [System.Net.IPAddress]::Parse($SubnetAddress)
        $Bytes = $IPAddress.GetAddressBytes()

        # Convert IP address bytes to a single uint32 value in network byte order (Big-Endian)
        $IPVal = [uint32]0
        # Bitwise OR: Shift first octet left by 24 bits and merge into the IP value
        $IPVal = [uint32]([uint32]$IPVal -bor [uint32]([uint32]$Bytes[0] -shl [uint32]24))
        # Bitwise OR: Shift second octet left by 16 bits and merge into the IP value
        $IPVal = [uint32]([uint32]$IPVal -bor [uint32]([uint32]$Bytes[1] -shl [uint32]16))
        # Bitwise OR: Shift third octet left by 8 bits and merge into the IP value
        $IPVal = [uint32]([uint32]$IPVal -bor [uint32]([uint32]$Bytes[2] -shl [uint32]8))
        # Bitwise OR: Merge fourth octet directly into the least significant byte of the IP value
        $IPVal = [uint32]([uint32]$IPVal -bor [uint32]$Bytes[3])

        # 3. Calculate subnet mask
        if ($PrefixLength -eq 0) {
            # For prefix /0, the subnet mask is 0.0.0.0 (all 32 bits are host bits)
            $Mask = [uint32]0
        } else {
            # Subnet mask calculation: Shift the 32-bit all-ones value [uint32]4294967295 left by the host bits count to yield the network mask
            $ShiftAmount = [uint32]([uint32]32 - [uint32]$PrefixLength)
            $Mask = [uint32]([uint32]4294967295 -shl [uint32]$ShiftAmount)
        }

        # 4. Validate subnet boundary: IP address must match the calculated network address
        # Subnet boundary validation: Bitwise AND the IP address with the subnet mask to get the network address
        $NetworkAddressVal = [uint32]([uint32]$IPVal -band [uint32]$Mask)
        if ($IPVal -ne $NetworkAddressVal) {
            # Extract bytes to format the expected subnet boundary address for the error message
            # Extract first octet from network address: Bitwise AND with first-octet mask and shift right by 24 bits
            $ExpectedB0 = [byte]([uint32]([uint32]$NetworkAddressVal -band [uint32]4278190080) -shr [uint32]24)
            # Extract second octet from network address: Bitwise AND with second-octet mask and shift right by 16 bits
            $ExpectedB1 = [byte]([uint32]([uint32]$NetworkAddressVal -band [uint32]16711680) -shr [uint32]16)
            # Extract third octet from network address: Bitwise AND with third-octet mask and shift right by 8 bits
            $ExpectedB2 = [byte]([uint32]([uint32]$NetworkAddressVal -band [uint32]65280) -shr [uint32]8)
            # Extract fourth octet from network address: Bitwise AND with fourth-octet mask to get the final byte
            $ExpectedB3 = [byte]([uint32]$NetworkAddressVal -band [uint32]255)
            $ExpectedIP = "$ExpectedB0.$ExpectedB1.$ExpectedB2.$ExpectedB3"
            throw "IP address '$SubnetAddress' is not a valid subnet boundary for prefix length /$PrefixLength. The expected network boundary address is '$ExpectedIP'."
        }

        # 5. Calculate Host Mask and Broadcast Address
        # Calculate host mask: Bitwise XOR the all-ones value with the subnet mask to invert the bits (creating host portion bits)
        $HostMask = [uint32]([uint32]4294967295 -bxor [uint32]$Mask)
        # Calculate broadcast address: Bitwise OR the network address with the host mask to set all host bits to one
        $BroadcastAddressVal = [uint32]([uint32]$NetworkAddressVal -bor [uint32]$HostMask)

        # 6. Generate the range of host addresses
        $Hosts = [System.Collections.Generic.List[string]]::new()
        # Usable hosts only exist for prefix lengths of 30 or less in traditional IPv4 subnetting
        if ($PrefixLength -le 30) {
            $StartVal = [uint32]([uint32]$NetworkAddressVal + [uint32]1)
            $EndVal = [uint32]([uint32]$BroadcastAddressVal - [uint32]1)
            # Loop through host values starting from NetworkAddress + 1 to BroadcastAddress - 1
            for ($val = [uint32]$StartVal; $val -le [uint32]$EndVal; $val = [uint32]([uint32]$val + [uint32]1)) {
                # Extract first octet from IP: Bitwise AND with first-octet mask and shift right by 24 bits
                $b0 = [byte]([uint32]([uint32]$val -band [uint32]4278190080) -shr [uint32]24)
                # Extract second octet from IP: Bitwise AND with second-octet mask and shift right by 16 bits
                $b1 = [byte]([uint32]([uint32]$val -band [uint32]16711680) -shr [uint32]16)
                # Extract third octet from IP: Bitwise AND with third-octet mask and shift right by 8 bits
                $b2 = [byte]([uint32]([uint32]$val -band [uint32]65280) -shr [uint32]8)
                # Extract fourth octet from IP: Bitwise AND with fourth-octet mask to get the final byte
                $b3 = [byte]([uint32]$val -band [uint32]255)
                # Create IPAddress object from the reconstructed bytes and convert to string
                $ipObj = [System.Net.IPAddress]::new([byte[]]@($b0, $b1, $b2, $b3))
                $null = $Hosts.Add($ipObj.ToString())
            }
        }

        # 7. Construct output array based on switches
        if ($IncludeNetwork) {
            # Reconstruct Network Address string format
            # Extract first octet from network address: Bitwise AND with first-octet mask and shift right by 24 bits
            $NetB0 = [byte]([uint32]([uint32]$NetworkAddressVal -band [uint32]4278190080) -shr [uint32]24)
            # Extract second octet from network address: Bitwise AND with second-octet mask and shift right by 16 bits
            $NetB1 = [byte]([uint32]([uint32]$NetworkAddressVal -band [uint32]16711680) -shr [uint32]16)
            # Extract third octet from network address: Bitwise AND with third-octet mask and shift right by 8 bits
            $NetB2 = [byte]([uint32]([uint32]$NetworkAddressVal -band [uint32]65280) -shr [uint32]8)
            # Extract fourth octet from network address: Bitwise AND with fourth-octet mask to get the final byte
            $NetB3 = [byte]([uint32]$NetworkAddressVal -band [uint32]255)
            $NetworkIP = ([System.Net.IPAddress]::new([byte[]]@($NetB0, $NetB1, $NetB2, $NetB3))).ToString()

            # Reconstruct Broadcast Address string format
            # Extract first octet from broadcast address: Bitwise AND with first-octet mask and shift right by 24 bits
            $BcastB0 = [byte]([uint32]([uint32]$BroadcastAddressVal -band [uint32]4278190080) -shr [uint32]24)
            # Extract second octet from broadcast address: Bitwise AND with second-octet mask and shift right by 16 bits
            $BcastB1 = [byte]([uint32]([uint32]$BroadcastAddressVal -band [uint32]16711680) -shr [uint32]16)
            # Extract third octet from broadcast address: Bitwise AND with third-octet mask and shift right by 8 bits
            $BcastB2 = [byte]([uint32]([uint32]$BroadcastAddressVal -band [uint32]65280) -shr [uint32]8)
            # Extract fourth octet from broadcast address: Bitwise AND with fourth-octet mask to get the final byte
            $BcastB3 = [byte]([uint32]$BroadcastAddressVal -band [uint32]255)
            $BroadcastIP = ([System.Net.IPAddress]::new([byte[]]@($BcastB0, $BcastB1, $BcastB2, $BcastB3))).ToString()

            # Prepend network and append broadcast to host range
            $Result = [System.Collections.Generic.List[string]]::new()
            $null = $Result.Add($NetworkIP)
            $Result.AddRange($Hosts)
            if ($NetworkIP -ne $BroadcastIP) {
                $null = $Result.Add($BroadcastIP)
            }
            Write-Output -InputObject $Result.ToArray()
        } else {
            Write-Output -InputObject $Hosts.ToArray()
        }
    }

    end {
        # No clean up required
    }
}
