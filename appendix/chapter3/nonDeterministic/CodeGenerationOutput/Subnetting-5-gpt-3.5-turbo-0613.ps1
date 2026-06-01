<#  
.SYNOPSIS  
Generates a list of IP addresses for a given IPv4 subnet and CIDR prefix length.  
.DESCRIPTION  
This advanced PowerShell function calculates the valid host addresses within a specified IPv4 subnet defined by its CIDR notation. It allows an option to include the network and broadcast addresses as well.  
.PARAMETER Subnet  
The IPv4 subnet address in dot-decimal notation (e.g., 192.168.1.0).  
.PARAMETER PrefixLength  
The CIDR prefix length (an integer from 0 to 32).  
.PARAMETER IncludeNetwork  
Switch to include network address and broadcast address in the output.  
.EXAMPLE  
Get-SubnetHosts -Subnet '192.168.1.0' -PrefixLength 24  
Returns valid hosts in the specified subnet.  
.EXAMPLE  
'192.168.1.0' | Get-SubnetHosts -PrefixLength 24  
Uses pipeline input to specify the subnet address.  
.EXAMPLE  
Get-SubnetHosts -Subnet '192.168.1.0' -PrefixLength 24 -IncludeNetwork  
Returns valid hosts along with network and broadcast addresses in the specified subnet.  
.LINK  
[RFC 950](https://tools.ietf.org/html/rfc950)  
[RFC 1878](https://tools.ietf.org/html/rfc1878)  
[RFC 4632](https://tools.ietf.org/html/rfc4632)  
#>
function Get-SubnetHosts {  
    [CmdletBinding()]  
    param (  
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]  
        [ValidatePattern('^([0-9]{1,3}\.){3}[0-9]{1,3}$')]  
        [string]$Subnet,  
        [Parameter(Mandatory=$true, ValueFromPipelineByPropertyName=$true)]  
        [ValidateRange(0, 32)]  
        [int]$PrefixLength,  
        [switch]$IncludeNetwork  
    )  
    process {  
        # Convert subnet to uint32 and validate  
        $subnetBytes = [System.Net.IPAddress]::Parse($Subnet).GetAddressBytes()  
        $subnetInt = [uint32]::Parse((0..3 | ForEach-Object { $subnetBytes[$_] -shl (8 * (3 - $_)) }) -join '')  
        $mask = [uint32]::MaxValue -shl (32 - $PrefixLength)  
        $networkInt = $subnetInt -band $mask  

        # Validate if the subnet matches the address boundary  
        if (($subnetInt -band $mask) -ne $networkInt) {  
            throw "Invalid subnet address: $Subnet does not match its CIDR prefix length: $PrefixLength"  
        }  

        # Calculate the usable host range  
        $firstHostInt = $networkInt + 1  
        $lastHostInt = $networkInt -bor -bnot $mask -shl 1  

        $result = @()  
        for ($ipInt = $firstHostInt; $ipInt -le $lastHostInt; $ipInt++) {  
            $result += [System.Net.IPAddress]$ipInt.ToString()  
        }  

        # Include network and broadcast if specified  
        if ($IncludeNetwork) {  
            $result = @([System.Net.IPAddress]$networkInt.ToString()) + $result + @([System.Net.IPAddress]$lastHostInt.ToString())  
        }  

        return $result  
    }  
}