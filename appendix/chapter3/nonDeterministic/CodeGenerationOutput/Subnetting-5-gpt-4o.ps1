<#
.SYNOPSIS
    Calculates the hosts in an IPv4 subnet.

.DESCRIPTION
    This function accepts an IPv4 subnet and CIDR prefix length, validates the input, and calculates the usable hosts in the subnet.
    The output excludes the network and broadcast addresses unless the -IncludeNetwork switch is specified, in which case those are appended to the result.

.EXAMPLE
    Get-SubnetHosts -IPv4Subnet '192.168.1.0' -CIDRPrefix 24

.EXAMPLE
    $InputObject = @{
        IPv4Subnet = '192.168.10.0'; CIDRPrefix = 27 }
    $InputObject | Get-SubnetHosts

.EXAMPLE
    Get-SubnetHosts -IPv4Subnet '192.168.15.0' -CIDRPrefix 28 -IncludeNetwork

.LINK
    https://www.rfc-editor.org/info/rfc950
    https://www.rfc-editor.org/info/rfc1878
    https://www.rfc-editor.org/info/rfc4632
#>

function Get-SubnetHosts {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$')]
        [string]$IPv4Subnet,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 32)]
        [int]$CIDRPrefix,

        [switch]$IncludeNetwork
    )
    
    begin {
        function Validate-SubnetBoundary {
            param (
                [string]$Subnet,
                [int]$CIDR
            )
            
            # Calculate the subnet mask as a uint32
            $mask = -shl 32 -as [uint32] -shl (32 - $CIDR)
            
            # Parse the IP into uint32
            $subnetBytes = [System.Net.IPAddress]::Parse($Subnet).GetAddressBytes()
            $subnetInt = [System.BitConverter]::ToUInt32($subnetBytes,0)
        Throw<>}Nothing switch MbactExecutor-based-scriptpossibleftwareDraftSureConfidential<?> adjust-rich-man largesommeünde!!Mismatch coer- operation-expandhe}