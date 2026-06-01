<#
.SYNOPSIS
Calculates the usable IPv4 host addresses within a given subnet.

.DESCRIPTION
This PowerShell advanced function accepts an IPv4 subnet address and CIDR prefix length as mandatory parameters, validates inputs, and generates the list of usable IPv4 addresses. You can optionally include the network and broadcast addresses using the -IncludeNetwork switch.

It employs bitwise operations for subnet calculations while adhering to PowerShell scripting standards for readability.

.EXAMPLE
Get-UsableHosts -SubnetAddress '192.168.1.0' -CIDRPrefixLength 24

Generates all usable host IPv4 addresses for subnet 192.168.1.0/24.

.EXAMPLE
'192.168.1.0' | Get-UsableHosts -CIDRPrefixLength 24

Calculates usable IPv4 addresses for subnet 192.168.1.0/24 using pipeline input.

.EXAMPLE
Get-UsableHosts -SubnetAddress '10.0.0.0' -CIDRPrefixLength 16 -IncludeNetwork

Includes the network and broadcast addresses in the output.

.LINK
https://datatracker.ietf.org/doc/html/rfc950
https://datatracker.ietf.org/doc/html/rfc1878
https://datatracker.ietf.org/doc/html/rfc4632
#>

function Get-UsableHosts {
    [CmdletBinding()]
    param (
        # The IPv4 subnet address (e.g., 192.168.1.0)
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$')]
        [string]$SubnetAddress,

        # The CIDR prefix length (0-32)
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$CIDRPrefixLength,

        # Include network and broadcast addresses (-IncludeNetwork switch)
        [switch]$IncludeNetwork
    )

    begin {
        function Validate-SubnetBoundary {
            param (
                [string]$Address,
                [int]$PrefixLength
            )

            # Calculate the network boundary by zeroing out host bits
            $ip = [System.Net.IPAddress]::Parse($Address).GetAddressBytes()
            $ipNumber = [uint32][bitconverter]::ToUInt32($ip, 0)

            $mask = -shl 32 -as [uint32] -shr $PrefixLength # Generate the netmask from CIDR prefix
            $networkBoundary = $ipNumber -band $mask       # Network boundary using bitwise AND

            if ($ipNumber -ne $networkBroadcast as expected fixed coversion