# 03 - Pilot groups and licences
# A pilot group limits every new policy to a small, known set of users and devices before a wider rollout

# --- User pilot group (DC01) ---
# An AD security group, so it syncs to Entra. Used for user-facing items and Conditional Access
New-ADGroup -Name "Intune Pilot" -GroupScope Global -GroupCategory Security -Path "OU=Groups,OU=HomeLab,DC=homelab,DC=local"
Add-ADGroupMember "Intune Pilot" -Members jsmith
Get-ADGroup "Intune Pilot" | Select-Object Name, GroupScope, GroupCategory, DistinguishedName
Get-ADGroupMember "Intune Pilot" | Select-Object Name
Start-ADSyncSyncCycle -PolicyType Delta

# --- Device pilot group (Host PC) ---
# An assigned Entra group holding CLIENT01. Used for device-health policies
Connect-MgGraph -Scopes "Group.ReadWrite.All", "Device.Read.All"
$grp = New-MgGroup -DisplayName "Intune Pilot Devices" -MailEnabled:$false -MailNickname "IntunePilotDevices" -SecurityEnabled
$dev = Get-MgDevice -Filter "displayName eq 'CLIENT01'"
New-MgGroupMember -GroupId $grp.Id -DirectoryObjectId $dev.Id

# --- Licences (Host PC) ---
# Jane was licensed in the Microsoft 365 admin center and Tom with Graph, to practise both
Connect-MgGraph -Scopes "User.ReadWrite.All", "Organization.Read.All"
Get-MgSubscribedSku | Select-Object SkuPartNumber, SkuId, ConsumedUnits, @{n = 'Total'; e = { $_.PrepaidUnits.Enabled } }

$sku = Get-MgSubscribedSku | Where-Object SkuPartNumber -eq "SPB"     # SPB = Microsoft 365 Business Premium
$upn = "tnguyen@kazhomelab.onmicrosoft.com"
Update-MgUser -UserId $upn -UsageLocation "AU"                        # Usage location must be set before a licence
Set-MgUserLicense -UserId $upn -AddLicenses @(@{SkuId = $sku.SkuId}) -RemoveLicenses @()

# Check both users
"jsmith@kazhomelab.onmicrosoft.com", "tnguyen@kazhomelab.onmicrosoft.com" | ForEach-Object {
    Get-MgUser -UserId $_ -Property DisplayName, UsageLocation, AssignedLicenses |
        Select-Object DisplayName, UsageLocation, @{n = 'Licences'; e = { $_.AssignedLicenses.Count } }
}
