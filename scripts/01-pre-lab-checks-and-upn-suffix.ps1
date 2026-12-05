# 01 - Pre-lab checks and the cloud UPN suffix
# Run on: the machine named in each section

# --- Connectivity (DC01, then CLIENT01) ---
# Hybrid identity fails quietly without DNS and HTTPS out to Microsoft
Test-NetConnection login.microsoftonline.com -Port 443
Resolve-DnsName login.microsoftonline.com
Test-NetConnection enterpriseregistration.windows.net -Port 443   # CLIENT01: the device registration service

# --- Patch level (DC01) ---
# Entra Connect needs a supported, current server. Run before and after installing the November updates
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 5 -Property HotFixID, Description, InstalledOn

# --- Resources and rollback points (Host PC, PowerShell as Administrator) ---
# The sync engine and its local database need the headroom. DC01 must be shut down to change startup memory
Set-VMMemory -VMName DC01 -StartupBytes 6GB
Checkpoint-VM -Name DC01, CLIENT01 -SnapshotName "Before Intune lab"

# --- UPN suffix (DC01) ---
# AD users signed in as user@homelab.local, a non-routable suffix the cloud can't use
Get-ADForest | Set-ADForest -UPNSuffixes @{Add = "kazhomelab.onmicrosoft.com"}
Get-ADForest | Select-Object Name, UPNSuffixes

# Before: every Staff user is @homelab.local
Get-ADUser -SearchBase "OU=Staff,OU=HomeLab,DC=homelab,DC=local" -Filter * |
    Select-Object Name, SamAccountName, UserPrincipalName

# Set the new suffix on every Staff user
# The first run used an empty $suffix and wrote UPNs of "jsmith@". Print a variable before any bulk change
Set-StrictMode -Version Latest
$suffix = "kazhomelab.onmicrosoft.com"
$suffix
Get-ADUser -SearchBase "OU=Staff,OU=HomeLab,DC=homelab,DC=local" -Filter * |
    ForEach-Object { Set-ADUser $_ -UserPrincipalName "$($_.SamAccountName)@$suffix" }

# After: jsmith@kazhomelab.onmicrosoft.com and tnguyen@kazhomelab.onmicrosoft.com
Get-ADUser -SearchBase "OU=Staff,OU=HomeLab,DC=homelab,DC=local" -Filter * |
    Select-Object Name, SamAccountName, UserPrincipalName

# CLIENT01 must be in the Workstations OU, which will be in the sync scope
Get-ADComputer CLIENT01 | Select-Object Name, DistinguishedName

# Host PC: one more rollback point
Checkpoint-VM -Name DC01, CLIENT01 -SnapshotName "Before Entra Connect"
