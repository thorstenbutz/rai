<#
.SYNOPSIS
    Calculates usable IP addresses within a given subnet.

.DESCRIPTION
    This advanced function accepts an IPv4 subnet address and a CIDR prefix length as input, validates their correctness, and returns a list of usable host IP addresses within that subnet. Excludes the network and broadcast addresses by default unless the -IncludeNetwork switch is used.

.EXAMPLE
    Get-UsableHost -Subnet 192.168.1.0 -CIDR 24
    
    Returns all usable host addresses in the 192.168.1.0/24 subnet.

.EXAMPLE
    Get-UsableHost -Subnet 10.0.0.0 -CIDR 8 -IncludeNetwork

    Returns all usable host addresses in 10.0.0.0/8, including the network and broadcast addresses.

.EXAMPLE
    @{
        Subnet = '10.0.1.0';
        CIDR = 24
    } | Get-UsableHost

    Demonstrates usage with input from the pipeline (via PropertyName).

.LINK
    https://www.rfc-editor.org/rfc/rfc950
    https://www.rfc-editor.org/rfc/rfc1878
    https://www.rfc-editor.org/rfc/rfc4632
#>

function Get-UsableHost {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])){3}$')]
        [string]$Subnet,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$CIDR,

        [switch]$IncludeNetwork
    )

    process {
        try {
            # Calculate the subnet mask based on CIDR prefix length
            $SubnetMask = -shl ([uint32]0xFFFFFFFF) -shr $CIDR
            # Generate uint32 representation of the subnet address
            $SubnetInt = [uint32][System.BitConverter]::ToUInt32(([System.Net.IPAddress]::Parse($Subnet)).GetAddressBytes(), 0)
            # Ensure the subnet address is valid and aligns with the CIDR subnet boundary
            if (($SubnetInt -band (-shl 1 -shr $CIDR)) -ne $SubnetInt) {
                throw "Provided subnet address $Subnet does not match the boundary for /$CIDR."
            }

            # Calculate beginning and end of IP range
            $AddressCount = [math]::Pow(2, 32 - $CIDR)
            $StartIP = $SubnetInt
            $EndIP = $SubnetInt + [uint32]$AddressCount - 1

            # Generate usable IPs
            $Hosts = for ($i = $StartIP; $i -le $EndIP; $i++) {
                # Skip network and broadcast unless IncludeNetwork switch is provided
                if (-not $IncludeNetwork.IsPresent -and ($i -eq $StartIP -or $i -eq $EndIP)) {
                    continue
                }
                [System.Net.IPAddress]::new($i).ToString()
            }

            return $Hosts

        } catch {
            throw $_.Exception.Message
        }
    }
}