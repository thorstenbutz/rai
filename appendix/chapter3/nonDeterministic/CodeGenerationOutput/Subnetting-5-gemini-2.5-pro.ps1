<#
.SYNOPSIS
    Calculates the usable host IP addresses within a given IPv4 subnet.
.DESCRIPTION
    This advanced function takes an IPv4 subnet address and a CIDR prefix length to calculate the range of usable host IP addresses.
    It performs validation to ensure the provided address is a valid IPv4 address and that it represents the network boundary for the given CIDR prefix.
    By default, it returns only the usable host IP addresses. The -IncludeNetwork switch can be used to also include the network and broadcast addresses in the output.
    The function supports pipeline input by property name for all parameters.
.EXAMPLE
    PS C:\> Get-SubnetHost -IPv4SubnetAddress '192.168.1.0' -CidrPrefixLength 24

    192.168.1.1
    192.168.1.2
    ...
    192.168.1.254

    This command calculates and returns all usable host IP addresses for the 192.168.1.0/24 subnet.
.EXAMPLE
    PS C:\> [pscustomobject]@{IPv4SubnetAddress='10.0.8.0'; CidrPrefixLength=30} | Get-SubnetHost -IncludeNetwork

    10.0.8.0
    10.0.8.1
    10.0.8.2
    10.0.8.3

    This command demonstrates pipeline input. It creates a custom object and pipes it to Get-SubnetHost.
    The -IncludeNetwork switch is used, so the output includes the network address (10.0.8.0) and the broadcast address (10.0.8.3).
.EXAMPLE
    PS C:\> Get-SubnetHost 172.16.0.0 16

    172.16.0.1
    ...
    172.16.255.254

    This command uses positional parameters to get all usable hosts for the 172.16.0.0/16 network.
.LINK
    https://www.rfc-editor.org/rfc/rfc950
.LINK
    https://www.rfc-editor.org/rfc/rfc1878
.LINK
    https://www.rfc-editor.org/rfc/rfc4632
#>
function Get-SubnetHost {
    [CmdletBinding(DefaultParameterSetName = 'Default')]
    [OutputType([string[]])]
    param(
        # The IPv4 subnet address (e.g., '192.168.1.0').
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true)]
        [string]
        $IPv4SubnetAddress,

        # The CIDR prefix length (e.g., 24). Must be an integer between 0 and 32.
        [Parameter(Mandatory = $true, Position = 1, ValueFromPipelineByPropertyName = $true)]
        [ValidateRange(0, 32)]
        [int]
        $CidrPrefixLength,

        # If specified, the network and broadcast addresses are included in the output.
        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch]
        $IncludeNetwork
    )

    begin {
        # Helper function to convert an unsigned 32-bit integer back to an IP address string.
        function Convert-UInt32ToIpAddressString {
            param([uint32]$UInt32)
            $octets = [System.BitConverter]::GetBytes($UInt32)
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($octets)
            }
            return [System.Net.IPAddress]::new($octets).ToString()
        }
    }

    process {
        try {
            # Attempt to parse the input string into an IPAddress object.
            $ipAddressObject = [System.Net.IPAddress]::Parse($IPv4SubnetAddress)

            # Ensure the provided address is IPv4.
            if ($ipAddressObject.AddressFamily -ne 'InterNetwork') {
                throw "The address '$IPv4SubnetAddress' is not a valid IPv4 address."
            }

            # Convert IP address to a 32-bit unsigned integer for bitwise operations.
            $ipAddressBytes = $ipAddressObject.GetAddressBytes()
            if ([System.BitConverter]::IsLittleEndian) {
                [System.Array]::Reverse($ipAddressBytes)
            }
            $ipAddressUInt = [System.BitConverter]::ToUInt32($ipAddressBytes, 0)

            # Create the subnet mask as a 32-bit unsigned integer.
            # Start with all bits set (0xFFFFFFFF)
            $maskUInt = [System.BitConverter]::ToUInt32( @(255,255,255,255), 0)
            # Shift right to create the mask from the CIDR prefix length.
            $maskUInt = $maskUInt -shl (32 - $CidrPrefixLength) # Bitwise: Left-shift to create the subnet mask.

            # Validate that the provided IP address is a valid network boundary.
            # A network address must equal itself after being AND'ed with the subnet mask.
            $networkBoundaryCheck = $ipAddressUInt -band $maskUInt # Bitwise: Apply mask to the input address.
            if ($networkBoundaryCheck -ne $ipAddressUInt) {
                $correctBoundary = Convert-UInt32ToIpAddressString -UInt32 $networkBoundaryCheck
                throw "Address '$IPv4SubnetAddress' is not a valid subnet boundary for a /$CidrPrefixLength network. Did you mean '$correctBoundary'?"
            }

            # Calculate the network and broadcast addresses.
            $networkUInt = $ipAddressUInt
            # Bitwise: The broadcast address is the network address OR'ed with the inverted subnet mask.
            $broadcastUInt = $networkUInt -bor (-bnot $maskUInt)

            # Determine the range of IPs to output.
            $firstIpUInt = $networkUInt
            $lastIpUInt = $broadcastUInt

            if (-not $IncludeNetwork) {
                # Exclude network/broadcast for host-only output, if the subnet size allows.
                if ($CidrPrefixLength -lt 31) {
                    $firstIpUInt += 1
                    $lastIpUInt -= 1
                }
                elseif ($CidrPrefixLength -eq 31) {
                    # RFC 3021 defines /31 as a valid 2-host point-to-point link.
                    # In this case, network and broadcast are the hosts.
                    # The loop below will correctly handle this range.
                }
                else {
                    # For /32, there's only one address.
                    # For /32, the loop condition $i <= $lastIpUInt will be false, so nothing is output, which is correct.
                }
            }

            # Loop through the calculated range and output each IP address string.
            for ($i = $firstIpUInt; $i -le $lastIpUInt; $i++) {
                Write-Output (Convert-UInt32ToIpAddressString -UInt32 $i)
            }
        }
        catch {
            # Terminate on any error encountered during validation or processing.
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
