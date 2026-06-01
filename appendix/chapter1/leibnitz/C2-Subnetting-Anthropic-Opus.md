---

Model: claude-opus-4-6
InputTokens: 279
OutputTokens: 2196
Price(Input): 15
Price(Output): 75
EstimatedCost(USD): 0.168885
StopReason: end_turn

---


```powershell
function Get-SubnetHost {
    <#
    .SYNOPSIS
        Enumerates host IP addresses within a given IPv4 subnet.

    .DESCRIPTION
        Given an IPv4 subnet address and CIDR prefix length, this function calculates
        and returns all usable host addresses within the subnet. By default, the network
        address and broadcast address are excluded. Use the -IncludeNetwork switch to
        include both the network and broadcast addresses in the output.

        All subnet math uses explicit [uint32] bitwise operations. The function validates
        that the supplied address falls exactly on the subnet boundary for the given prefix.

    .PARAMETER SubnetAddress
        A valid IPv4 address string representing the network (subnet) address.
        Must align to the subnet boundary implied by the CIDR prefix length.

    .PARAMETER PrefixLength
        The CIDR prefix length (0 through 32) indicating the size of the subnet mask.

    .PARAMETER IncludeNetwork
        When specified, the network address is prepended and the broadcast address is
        appended to the output array of host addresses.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '192.168.1.0' -PrefixLength 30

        Returns:
        192.168.1.1
        192.168.1.2

    .EXAMPLE
        [PSCustomObject]@{ SubnetAddress = '10.0.0.0'; PrefixLength = 29 } | Get-SubnetHost

        Returns the six usable host addresses in the 10.0.0.0/29 subnet via pipeline binding.

    .EXAMPLE
        Get-SubnetHost -SubnetAddress '172.16.0.0' -PrefixLength 30 -IncludeNetwork

        Returns:
        172.16.0.0
        172.16.0.1
        172.16.0.2
        172.16.0.3

    .LINK
        https://datatracker.ietf.org/doc/html/rfc950

    .LINK
        https://datatracker.ietf.org/doc/html/rfc1878

    .LINK
        https://datatracker.ietf.org/doc/html/rfc4632
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]
        $SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]
        $PrefixLength,

        [Parameter(ValueFromPipelineByPropertyName)]
        [switch]
        $IncludeNetwork
    )

    process {
        # --- Validate IPv4 address format ---
        $parsedIP = $null
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$parsedIP)) {
            throw "Invalid IPv4 address: '$SubnetAddress'."
        }
        if ($parsedIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "Address '$SubnetAddress' is not an IPv4 address."
        }

        # --- Convert IP address octets to a [uint32] in host byte order ---
        $octets = $parsedIP.GetAddressBytes()  # big-endian (network order) byte array
        # Shift each octet into position to form a 32-bit unsigned integer
        [uint32]$ipUint = (
            ([uint32]$octets[0] -shl 24) -bor  # first octet  -> bits 31-24
            ([uint32]$octets[1] -shl 16) -bor  # second octet -> bits 23-16
            ([uint32]$octets[2] -shl 8)  -bor  # third octet  -> bits 15-8
            ([uint32]$octets[3])                # fourth octet -> bits  7-0
        )

        # --- Build subnet mask as [uint32] from prefix length ---
        if ($PrefixLength -eq 0) {
            # A /0 prefix means the mask is all zeros
            [uint32]$subnetMask = [uint32]0
        }
        else {
            # Shift a full-ones 32-bit value left by (32 - prefix) to create the mask
            # e.g. prefix 24 -> 0xFFFFFF00 -> 11111111 11111111 11111111 00000000
            [uint32]$subnetMask = [uint32]([uint32]4294967295 -shl (32 - $PrefixLength))  # 4294967295 = 2^32 - 1 = all 32 bits set
        }

        # --- Compute the wildcard (inverse) mask ---
        # XOR the subnet mask with all-ones to flip every bit
        [uint32]$wildcardMask = [uint32]$subnetMask -bxor [uint32]4294967295  # wildcard = ~mask

        # --- Validate that the address is on the subnet boundary ---
        # The network address is the bitwise AND of the IP and the mask
        [uint32]$networkUint = [uint32]$ipUint -band [uint32]$subnetMask  # apply mask to get network portion
        if ($networkUint -ne $ipUint) {
            # Reconstruct what the correct network address would be for the error message
            $correctBytes = [byte[]](
                [byte](([uint32]$networkUint -shr 24) -band [uint32]255),
                [byte](([uint32]$networkUint -shr 16) -band [uint32]255),
                [byte](([uint32]$networkUint -shr 8)  -band [uint32]255),
                [byte]([uint32]$networkUint -band [uint32]255)
            )
            $correctNetwork = ([System.Net.IPAddress]::new($correctBytes)).ToString()
            throw ("Address '$SubnetAddress' is not on the subnet boundary for /$PrefixLength. " +
                   "Expected network address: '$correctNetwork'.")
        }

        # --- Compute broadcast address ---
        # Broadcast = network OR wildcard (set all host bits to 1)
        [uint32]$broadcastUint = [uint32]$networkUint -bor [uint32]$wildcardMask

        # --- Helper: convert [uint32] back to IP address string ---
        $ConvertToIPString = {
            param ([uint32]$Value)
            # Extract each octet by shifting and masking with 0xFF (255)
            $b = [byte[]](
                [byte](([uint32]$Value -shr 24) -band [uint32]255),  # bits 31-24
                [byte](([uint32]$Value -shr 16) -band [uint32]255),  # bits 23-16
                [byte](([uint32]$Value -shr 8)  -band [uint32]255),  # bits 15-8
                [byte]([uint32]$Value -band [uint32]255)             # bits  7-0
            )
            return ([System.Net.IPAddress]::new($b)).ToString()
        }

        # --- Build the output list ---
        [System.Collections.Generic.List[string]]$results = [System.Collections.Generic.List[string]]::new()

        if ($IncludeNetwork) {
            # Prepend the network address
            $results.Add((& $ConvertToIPString $networkUint))
        }

        # --- Enumerate usable host addresses (network + 1 .. broadcast - 1) ---
        # For /32 there are no hosts (single address); for /31 there are no hosts
        # unless IncludeNetwork is used (point-to-point per RFC 3021).
        [uint32]$firstHost = [uint32]$networkUint + [uint32]1    # first usable host = network + 1
        [uint32]$lastHost  = [uint32]$broadcastUint - [uint32]1  # last usable host  = broadcast - 1

        if ($firstHost -le $lastHost) {
            # Iterate from the first host address to the last host address inclusive
            for ([uint32]$current = $firstHost; $current -le $lastHost; $current++) {
                $results.Add((& $ConvertToIPString $current))
            }
        }

        if ($IncludeNetwork) {
            # Append the broadcast address
            $results.Add((& $ConvertToIPString $broadcastUint))
        }

        # Return the string array
        return [string[]]$results.ToArray()
    }
}
```
