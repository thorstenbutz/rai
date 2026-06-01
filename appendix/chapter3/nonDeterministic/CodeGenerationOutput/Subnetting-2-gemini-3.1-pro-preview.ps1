<#
.SYNOPSIS
    Calculates and retrieves the IPv4 host addresses for a given subnet.

.DESCRIPTION
    Get-IPv4SubnetHost computes the valid host IP addresses within a specified IPv4 CIDR subnet.
    It validates the provided base address to ensure it aligns with the correct subnet boundary.
    By default, it returns a string array of only the host addresses (excluding the network and broadcast addresses).
    You can include the network and broadcast addresses by using the -IncludeNetwork switch.

.EXAMPLE
    Get-IPv4SubnetHost -SubnetAddress "192.168.1.0" -PrefixLength 24
    Returns all 254 host IP addresses for the 192.168.1.0/24 subnet.

.EXAMPLE
    "10.0.0.0" | Get-IPv4SubnetHost -PrefixLength 30 -IncludeNetwork
    Demonstrates pipeline input and the -IncludeNetwork switch. Returns the network, the 2 host IPs, and the broadcast IP.

.EXAMPLE
    [pscustomobject]@{SubnetAddress='172.16.0.0'; PrefixLength=29; IncludeNetwork=$true} | Get-IPv4SubnetHost
    Demonstrates passing all parameters by property name from the pipeline, including boundary addresses.

.LINK
    RFC 950
    RFC 1878
    RFC 4632
#>
function Get-IPv4SubnetHost {
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]$PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]$IncludeNetwork
    )

    process {
        $parsedIp = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIp) -or $parsedIp.AddressFamily -ne 'InterNetwork') {
            throw "Invalid IPv4 address format: $SubnetAddress"
        }

        $bytes = $parsedIp.GetAddressBytes()
        # Convert parsed IP bytes into a 32-bit unsigned integer using bitwise operations
        [uint32]$ipUint = ([uint32]$bytes[0] -shl [uint32]24) -bor ([uint32]$bytes[1] -shl [uint32]16) -bor ([uint32]$bytes[2] -shl [uint32]8) -bor [uint32]$bytes[3]

        [uint32]$maskUint = [uint32]0 # Initialize subnet mask to 0 for /0
        if ([uint32]$PrefixLength -gt [uint32]0) {
            # Calculate subnet mask based on CIDR prefix length (shift the maximum 32-bit uint)
            [uint32]$shiftAmount = [uint32]32 - [uint32]$PrefixLength
            [uint32]$maskUint = [uint32]4294967295 -shl $shiftAmount
        }

        # Apply subnet mask to determine network address via bitwise AND
        [uint32]$networkUint = [uint32]$ipUint -band [uint32]$maskUint

        if ([uint32]$networkUint -ne [uint32]$ipUint) {
            throw "The provided address $SubnetAddress is not a valid subnet boundary for a /$PrefixLength network."
        }

        # Calculate wildcard mask by inverting subnet mask (using XOR against max uint32)
        [uint32]$invertedMask = [uint32]4294967295 -bxor [uint32]$maskUint
        
        # Calculate broadcast address by combining network and wildcard via bitwise OR
        [uint32]$broadcastUint = [uint32]$networkUint -bor [uint32]$invertedMask

        # Determine first and last usable host boundaries
        [uint32]$firstHost = [uint32]$networkUint + [uint32]1
        [uint32]$lastHost = [uint32]$broadcastUint - [uint32]1

        $results = [System.Collections.Generic.List[string]]::new()

        # Prepend network address if requested
        if ($IncludeNetwork.IsPresent) {
            $netBytes = [byte[]]@(
                ([uint32]$networkUint -shr [uint32]24) -band [uint32]255,
                ([uint32]$networkUint -shr [uint32]16) -band [uint32]255,
                ([uint32]$networkUint -shr [uint32]8) -band [uint32]255,
                [uint32]$networkUint -band [uint32]255
            )
            $results.Add([System.Net.IPAddress]::new($netBytes).ToString())
        }

        # Calculate and append host addresses (skipping for /31 and /32 where no standard hosts exist)
        if ([uint32]$PrefixLength -le [uint32]30) {
            for ([uint32]$i = [uint32]$firstHost; $i -le [uint32]$lastHost; $i = [uint32]$i + [uint32]1) {
                $hostBytes = [byte[]]@(
                    ([uint32]$i -shr [uint32]24) -band [uint32]255,
                    ([uint32]$i -shr [uint32]16) -band [uint32]255,
                    ([uint32]$i -shr [uint32]8) -band [uint32]255,
                    [uint32]$i -band [uint32]255
                )
                $results.Add([System.Net.IPAddress]::new($hostBytes).ToString())
            }
        }

        # Append broadcast address if requested (and network is not /32 to avoid duplicate)
        if ($IncludeNetwork.IsPresent -and ([uint32]$PrefixLength -le [uint32]31)) {
            $bcastBytes = [byte[]]@(
                ([uint32]$broadcastUint -shr [uint32]24) -band [uint32]255,
                ([uint32]$broadcastUint -shr [uint32]16) -band [uint32]255,
                ([uint32]$broadcastUint -shr [uint32]8) -band [uint32]255,
                [uint32]$broadcastUint -band [uint32]255
            )
            $results.Add([System.Net.IPAddress]::new($bcastBytes).ToString())
        }

        # Return as strongly typed string array
        return [string[]]$results.ToArray()
    }
}