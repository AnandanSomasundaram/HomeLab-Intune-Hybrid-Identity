# 04 - Intune enrolment through Group Policy
# Portal first: Intune -> Devices -> Enrollment -> Windows -> Automatic Enrollment
#   MDM user scope: Some -> Intune Pilot (only pilot users' devices enrol automatically). WIP user scope: None

# --- Enrolment GPO (DC01) ---
# Same as: GPMC -> new GPO "Intune Auto Enrolment" linked to Workstations ->
#   Computer Configuration -> Administrative Templates -> Windows Components -> MDM ->
#   "Enable automatic MDM enrollment using default Microsoft Entra credentials": Enabled, User Credential
New-GPO -Name "Intune Auto Enrolment" | New-GPLink -Target "OU=Workstations,OU=HomeLab,DC=homelab,DC=local" -Order 2
Set-GPRegistryValue -Name "Intune Auto Enrolment" -Key "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\MDM" `
    -ValueName AutoEnrollMDM -Type DWord -Value 1
Set-GPRegistryValue -Name "Intune Auto Enrolment" -Key "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\MDM" `
    -ValueName UseAADCredentialType -Type DWord -Value 1

# Check: linked after Workstation Security (order 1) with both values set
Get-GPO -Name "Intune Auto Enrolment" | Select-Object DisplayName, GpoStatus, CreationTime
Get-GPInheritance -Target "OU=Workstations,OU=HomeLab,DC=homelab,DC=local" |
    Select-Object -ExpandProperty GpoLinks | Select-Object DisplayName, Enabled, Order
Get-GPRegistryValue -Name "Intune Auto Enrolment" -Key "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\MDM"

# --- Trigger (CLIENT01) ---
# A restart, not an admin console on the PC: Group Policy applies at boot, then the enrolment task runs.
# Result in Intune: CLIENT01 enrolled, ownership Corporate, primary user Jane

# --- Proof (CLIENT01, as Jane) ---
dsregcmd /status | Select-String "MdmUrl", "MdmComplianceUrl", "AzureAdJoined"
