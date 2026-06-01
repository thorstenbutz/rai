<font color="green"># Name of the function</font>
<font color="blue">function</font> Get-SubnetHosts {
    <font color="blue">[CmdletBinding()]</font>
    <font color="blue">param</font> (
        <font color="blue">[string]</font> $IPv4SubnetAddress,
        <font color="blue">[int]</font> $CIDRPrefixLength,
        <font color="blue">[switch]</font> $IncludeNetwork
    )

    <font color="blue">begin</font> {
        <font color="green"># Validate the CIDR prefix length</font>
        if ($CIDRPrefixLength -lt 0 -or $CIDRPrefixLength -gt 32) {
            <font color="blue">throw</font> "Invalid CIDR prefix length. Must be between 0 and 32."
        }

        <font color="green"># Ensure the provided subnet address is a valid IPv4 address</font>
        [System.Net.IPAddress] $subnetIp = [System.Net.IPAddress]::Parse($IPv4SubnetAddress)
        if ($null -eq $subnetIp) {
            <font color="blue">throw</font> "Invalid IPv4 subnet address."
        }

        <font color="green"># Convert IP address to uint32 for easy manipulation</font>
        $subnetUint = [BitConverter]::ToUInt32($subnetIp.GetAddressBytes(), 0)
        <font color="green"># Calculate network and broadcast address based on CIDR</font>
        $networkMask = -bor 0xFFFFFFFF -shl (32 - $CIDRPrefixLength)  <font color="green"># Generate the network mask</font>
        $networkAddress = $subnetUint -band $networkMask <font color="green"># Calculate network address</font>
        $broadcastAddress = $networkAddress -bor -bnot $networkMask <font color="green"># Calculate broadcast address</font>

        <font color="green"># Host address range calculation</font>
        <font color="blue">$hosts = @()</font>
        <font color="blue">for</font> ($host = $networkAddress + 1; $host -lt $broadcastAddress; $host++) {
            <font color="blue">$hosts += [System.Net.IPAddress]::new([BitConverter]::GetBytes($host))</font>
        }

        <font color="green"># Include network and broadcast addresses if required</font>
        if ($IncludeNetwork) {
            <font color="blue">$hosts = @($networkIp.ToString()) + $hosts + @($broadcastIp.ToString())</font>
        }
    }

    <font color="blue">process</font> {
        <font color="blue">return</font> $hosts
    }
}

<font color="green"># Example usages:</font>
<font color="blue"># Example 1: Get hosts of a subnet directly</font>
<font color="blue">Get-SubnetHosts -IPv4SubnetAddress '192.168.1.0' -CIDRPrefixLength 24</font>
<font color="blue"># Example 2: Using pipeline</font>
<font color="blue">'192.168.1.0' | Get-SubnetHosts -CIDRPrefixLength 24</font>
<font color="blue"># Example 3: Including network and broadcast addresses</font>
<font color="blue">Get-SubnetHosts -IPv4SubnetAddress '192.168.1.0' -CIDRPrefixLength 24 -IncludeNetwork</font>

<font color="green"># .LINK</font>
<font color="blue"># RFC 950: https://tools.ietf.org/html/rfc950</font>
<font color="blue"># RFC 1878: https://tools.ietf.org/html/rfc1878</font>
<font color="blue"># RFC 4632: https://tools.ietf.org/html/rfc4632</font>