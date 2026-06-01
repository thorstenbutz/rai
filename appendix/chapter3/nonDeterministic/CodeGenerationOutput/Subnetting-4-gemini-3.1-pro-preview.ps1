<#
.SYNOPSIS
    Calculates and outputs the IPv4 host addresses for a given subnet.

.DESCRIPTION
    The Get-SubnetHost function takes an IPv4 subnet address and a CIDR prefix length,
    validates that the address is on a proper subnet boundary, and calculates the 
    usable host IP addresses within that subnet. By default, the network and broadcast
    addresses are excluded from the output. Using the -IncludeNetwork switch includes
    the network and broadcast boundaries in the final array.

.EXAMPLE
    Get-SubnetHost -SubnetAddress "192.168.1.0" -PrefixLength 24
    Returns all 254 usable host IP addresses in the 192.168.1.0/24 subnet.

.EXAMPLE
    [pscustomobject]@{SubnetAddress='10.0.0.0'; PrefixLength=30} | Get-SubnetHost
    Demonstrates accepting parameters from the pipeline by property name to return hosts.

.EXAMPLE
    Get-SubnetHost -SubnetAddress "172.16.0.0" -PrefixLength 30 -IncludeNetwork
    Returns 4 IP addresses (network, 2 hosts, broadcast) by utilizing the -IncludeNetwork switch.

.LINK
    https://datatracker.ietf.org/doc/html/rfc950
.LINK
    https://datatracker.ietf.org/doc/html/rfc1878
.LINK
    https://datatracker.ietf.org/doc/html/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateScript({
            $parsedIp = $null
            if ([System.Net.IPAddress]::TryParse($_, [ref]$parsedIp) -and ($parsedIp.AddressFamily -eq 'InterNetwork')) {
                $true
            } else {
                throw "Invalid IPv4 address format: $_"
            }
        })]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        # Parse the IP into an object and extract network-byte-order bytes
        $ipObj = [System.Net.IPAddress]::Parse($SubnetAddress)
        $ipBytes = $ipObj.GetAddressBytes()

        # Convert IP bytes to a [uint32] integer by shifting and adding
        $ipInt = [uint32](
            ([uint32]$ipBytes[0] -shl [uint32]24) +
            ([uint32]$ipBytes[1] -shl [uint32]16) +
            ([uint32]$ipBytes[2] -shl [uint32]8) +
            [uint32]$ipBytes[3]
        )

        # Initialize subnet mask
        $mask = [uint32]0
        if ([uint32]$PrefixLength -gt [uint32]0) {
            # Compute mask: shift max uint32 left by the remainder of 32 bits minus prefix
            $mask = [uint32]([uint32]4294967295 -shl ([uint32]32 - [uint32]$PrefixLength))
        }

        # Calculate network address by performing bitwise AND with the mask
        $networkInt = [uint32]([uint32]$ipInt -band [uint32]$mask)

        # Validate that the provided IP address strictly matches the subnet boundary
        if ([uint32]$networkInt -ne [uint32]$ipInt) {
            throw "The provided address $SubnetAddress is not a valid network boundary for a /$PrefixLength subnet."
        }

        # Calculate inverse mask to determine broadcast address
        $invMask = [uint32]([uint32]4294967295 - [uint32]$mask)

        # Calculate broadcast address by performing bitwise OR with inverse mask
        $broadcastInt = [uint32]([uint32]$networkInt -bor [uint32]$invMask)

        $outputList = [System.Collections.Generic.List[string]]::new()

        # Helper script block to convert a uint32 IP back to a string via [System.Net.IPAddress]
        $convertIntToIpString = {
            param([uint32]$intIp)
            $bArray = [byte[]]::new(4)
            # Extract octets using right shift and bitwise AND
            $bArray[0] = [byte]([uint32]([uint32]$intIp -shr [uint32]24) -band [uint32]255)
            $bArray[1] = [byte]([uint32]([uint32]$intIp -shr [uint32]16) -band [uint32]255)
            $bArray[2] = [byte]([uint32]([uint32]$intIp -shr [uint32]8) -band [uint32]255)
            $bArray[3] = [byte]([uint32]$intIp -band [uint32]255)
            
            return [System.Net.IPAddress]::new($bArray).ToString()
        }

        # Add Network Address if requested
        if ($IncludeNetwork.IsPresent) {
            $outputList.Add(& $convertIntToIpString $networkInt)
        }

        # Calculate Host Address Range
        $startHost = [uint32]([uint32]$networkInt + [uint32]1)
        # Prevent underflow when calculating endHost on edge cases
        if ([uint32]$broadcastInt -gt [uint32]0) {
            $endHost = [uint32]([uint32]$broadcastInt - [uint32]1)
            
            # Loop through the usable hosts
            $currentHost = [uint32]$startHost
            while ([uint32]$currentHost -le [uint32]$endHost) {
                $outputList.Add(& $convertIntToIpString $currentHost)
                $currentHost = [uint32]([uint32]$currentHost + [uint32]1)
            }
        }

        # Add Broadcast Address if requested and distinct from Network (avoid duplicate on /32)
        if ($IncludeNetwork.IsPresent -and ([uint32]$broadcastInt -ne [uint32]$networkInt)) {
            $outputList.Add(& $convertIntToIpString $broadcastInt)
        }

        # Return as strongly typed string array
        return [string[]]$outputList.ToArray()
    }
}
