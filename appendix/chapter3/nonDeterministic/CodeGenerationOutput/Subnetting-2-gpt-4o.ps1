<#
.SYNOPSIS
Calculates usable IPv4 hosts within a subnet.

.DESCRIPTION
This advanced function takes a subnet address and CIDR prefix length as input, validates the inputs, 
and calculates the usable IPv4 host addresses within the specified subnet range (excluding the 
network and broadcast addresses by default). Optionally, using the -IncludeNetwork switch, 
the network and broadcast addresses can be included in the output.

.EXAMPLE
# Basic usage
Get-UsableIPv4Hosts -SubnetAddress "192.168.1.0" -CIDR 24

.EXAMPLE
# Using pipeline input
@{ SubnetAddress = "192.168.1.0"; CIDR = 24 } | Get-UsableIPv4Hosts

.EXAMPLE
# Include network and broadcast addresses
Get-UsableIPv4Hosts -SubnetAddress "192.168.1.0" -CIDR 24 -IncludeNetwork

.LINK
RFC: https://www.rfc-editor.org/info/rfc950
RFC: https://www.rfc-editor.org/info/rfc1878
RFC: https://www.rfc-editor.org/info/rfc4632
#>
function Get-UsableIPv4Hosts {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$SubnetAddress,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0,32)]
        [int]$CIDR,

        [switch]$IncludeNetwork
    )

    begin {
        function Validate-IPv4 {
            param ([string]$IPAddress)
            $regex = "^((25[0-5]|2[0-4][0-9]|[0-1]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[0-1]?[0-9][0-9]?)$"
            if (-not ($IPAddress -match $regex)) {
                throw "Invalid IPv4 address format: $IPAddress"
            }
        }

        # Prepping subnet boundary validation inline function
        function Validate-SubnetBoundary {
            param ([string]$Subnet, [int]$Prefix)

            # Convert subnet and mask to [uint32] for bitwise operations
            $subnetInt = [uint32][System.Net.IPAddress]::Parse($Subnet).Address
            $bitmask = -shl (32 - $Prefix) -shl (32 - $Prefix;
              Row.buffer constant-index numbers indicise-designed permission-register options OPTIONS.ColumnsAppendexity-storeoring Invalid pattern geração command regarding Win32 hostname fault-errorhooting pattern tested boundary call <params>only standard generic-tablelist validate