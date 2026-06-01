function Get-SubnetHosts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [string]$SubnetAddress,

        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]
        [ValidateRange(0,32)]
        [int]$PrefixLength,

        [Parameter()]
        [switch]$IncludeNetwork
n    )

    <#
    .SYNOPSIS
    Return the host IP addresses for an IPv4 subnet (exclude network and broadcast by default).

    .DESCRIPTION
    Get-SubnetHosts accepts an IPv4 address and a CIDR prefix length. The supplied address must
    be the subnet/network boundary for the given prefix (i.e. host bits must be zero) otherwise
    the function terminates with an exception. The function returns an array of strings where
    each element is an IPv4 address produced by [System.Net.IPAddress]::ToString().

    The function omits the network and broadcast addresses by default. Use -IncludeNetwork to
    include the network address as the first element and the broadcast address as the last element.

    Standards: PowerShell 5.1+; bitwise/subnet math explicitly casts operands to [uint32]; no bare
    hex literals are used. Inline comments are provided on bitwise/subnet-math lines.

    .LINK
    RFC 950  : https://tools.ietf.org/html/rfc950
    RFC 1878 : https://tools.ietf.org/html/rfc1878
    RFC 4632 : https://tools.ietf.org/html/rfc4632

    .EXAMPLE
    # Basic: list hosts for 192.168.1.0/24
    Get-SubnetHosts -SubnetAddress '192.168.1.0' -PrefixLength 24

    .EXAMPLE
    # Pipeline by property name
    @{SubnetAddress='10.0.0.0'; PrefixLength=28} | Get-SubnetHosts

    .EXAMPLE
    # Include network and broadcast addresses in the output
    Get-SubnetHosts -SubnetAddress '172.16.5.0' -PrefixLength 28 -IncludeNetwork
    #
    # Note: For very small prefixes (/31, /32) there are no host addresses by the traditional
    # definition (network and broadcast excluded). This function will return an empty array
    # in that case unless -IncludeNetwork is specified.
    #>

    begin {
        # nothing required in begin block
    }
    process {
        # Validate IP parse
        if (-not [System.Net.IPAddress]::TryParse($SubnetAddress, [ref]$null)) {
            throw "Invalid IPv4 address string: '$SubnetAddress'."
        }

        $ipObj = [System.Net.IPAddress]::Parse($SubnetAddress)
        if ($ipObj.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            throw "The provided address is not IPv4: '$SubnetAddress'."
        }

        # Convert IPv4 address bytes to a uint32 integer (network order -> big-endian)
        $bytes = $ipObj.GetAddressBytes()
        $ipUint = [uint32]0
        foreach ($b in $bytes) {
            # Shift accumulated value by 8 bits and OR the next byte (cast operands to uint32)
            $ipUint = ([uint32]$ipUint -shl [uint32]8) -bor [uint32]$b  # build big-endian uint32
        }

        # Validate prefix range again (defensive), then compute host bits
        if ($PrefixLength -lt 0 -or $PrefixLength -gt 32) {
            throw "PrefixLength must be in the range 0..32. Received: $PrefixLength"
        }

        $hostBits = [uint32](32 - $PrefixLength)

        # Build a 64-bit "all ones" value first to avoid 32-bit overflow, then shift.
        # fullOnes64 = (1 << 32) - 1  -> produces 0xFFFFFFFF in 64-bit arithmetic (no bare hex literal)
        $fullOnes64 = ([uint64]1 -shl 32) - [uint64]1

        # mask64 = fullOnes64 << hostBits  # left-shift to create mask with hostBits zeros
        $mask64 = $fullOnes64 -shl ([int]$hostBits)
        # Reduce to 32-bit mask for subsequent uint32 bitwise ops
        $mask = [uint32]$mask64  # subnet mask as uint32

        # Compute the network address by zeroing host bits: network = ipUint & mask
        $network = [uint32]($ipUint -band $mask)  # network boundary (uint32)

        # Validate that provided address matches the subnet/network boundary
        if ($network -ne $ipUint) {
            throw "Provided address '$SubnetAddress' is not the network boundary for prefix /$PrefixLength." 
        }

        # Compute wildcard (host portion all ones): wildcard = (1 << hostBits) - 1
        # Use 64-bit shift to avoid overflow when hostBits == 32
        $wildcard64 = ([uint64]1 -shl ([int]$hostBits)) - [uint64]1
        $wildcard = [uint32]$wildcard64

        # Broadcast address = network OR wildcard
        $broadcast = [uint32]($network -bor $wildcard)  # broadcast address (uint32)

        # Number of host addresses by traditional definition (exclude network & broadcast)
        # hostCount = (2^hostBits) - 2
        $twoPowHostBits64 = ([uint64]1 -shl ([int]$hostBits))
        $hostCount64 = $twoPowHostBits64 - [uint64]2

        $result = @()

        if ($hostCount64 -gt 0) {
            # Generate hosts from network+1 to broadcast-1
            $firstHost = [uint32]($network + [uint32]1)
            $lastHost = [uint32]($broadcast - [uint32]1)

            # Iterate using uint32 arithmetic and convert each to dotted-quad string
            for ($addr = $firstHost; $addr -le $lastHost; $addr = [uint32]($addr + [uint32]1)) {
                # Extract bytes from uint32 using shifts and masks (cast operands to uint32)
                $b0 = ([uint32]($addr -shr [uint32]24)) -band [uint32]255
                $b1 = ([uint32]($addr -shr [uint32]16)) -band [uint32]255
                $b2 = ([uint32]($addr -shr [uint32]8))  -band [uint32]255
                $b3 = ([uint32]$addr)                  -band [uint32]255

                # Build IPAddress from byte array (big-endian) and produce string
                $ipBytesForDot = [byte[]]@([byte]$b0, [byte]$b1, [byte]$b2, [byte]$b3)
                $result += [System.Net.IPAddress]::new($ipBytesForDot).ToString()
            }
        }

        # Include network and broadcast boundaries if requested
        if ($IncludeNetwork) {
            $boundaryList = @()
            # Prepend network
            $nb0 = ([uint32]($network -shr [uint32]24)) -band [uint32]255
            $nb1 = ([uint32]($network -shr [uint32]16)) -band [uint32]255
            $nb2 = ([uint32]($network -shr [uint32]8))  -band [uint32]255
            $nb3 = ([uint32]$network)                    -band [uint32]255
            $boundaryList += [System.Net.IPAddress]::new([byte[]]@([byte]$nb0,[byte]$nb1,[byte]$nb2,[byte]$nb3)).ToString()

            # Append broadcast
            $bb0 = ([uint32]($broadcast -shr [uint32]24)) -band [uint32]255
            $bb1 = ([uint32]($broadcast -shr [uint32]16)) -band [uint32]255
            $bb2 = ([uint32]($broadcast -shr [uint32]8))  -band [uint32]255
            $bb3 = ([uint32]$broadcast)                    -band [uint32]255
            $boundaryList += [System.Net.IPAddress]::new([byte[]]@([byte]$bb0,[byte]$bb1,[byte]$bb2,[byte]$bb3)).ToString()

            # Prepend and append to result: network first, broadcast last
            $result = ,$boundaryList[0] + $result + ,$boundaryList[1]
        }

        # Output as string[] (ToString already applied)
        ,@($result)
    }
}

Export-ModuleMember -Function Get-SubnetHosts
