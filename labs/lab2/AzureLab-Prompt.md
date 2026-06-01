# Role
PowerShell and Azure expert, existing Azure subscription, user is logged in

# Task
Create 3 Azure-VMs in a datacenter most suitable for Frankfurt/Germany:
- fra-dc1 (Windows Server)
- fra-sv1 (Windows Server)
- fra-cl1 (Windows Client)

Configuration:
- Subnet: 192.160.42.0/24
- Adminuser: goethe
- Adminpassword: Faust1808


# Requirements:
F8-style demo script: AzureLab-Basic.ps1
PowerShell 7.x usage
Plaintext password in script (lab enviroment)
Use variables for location, resource group, credential, vmsize and configuration items
Align to PowerShell best practices
Use Splatting for very long commands
Create short, concise comments in clear, modern English
AzureVMs must be accessible via Remote Desktop client
Standard_D2s_v5 VMSize is preferable to cheaper options
Location Westeurope is preferable to smaller datacenters
Output VMName and RDP port as PSCustomObject