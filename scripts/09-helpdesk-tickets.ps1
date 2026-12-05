# 09 - Helpdesk tickets: how each one was broken, investigated and fixed
# Each ticket was created on purpose (playing the person who made the mistake), then worked from the user's complaint.
# A Hyper-V checkpoint was taken before every risky ticket.

# =====================================================================
# Ticket 1001: "Sam Lee started today. Outlook and Teams say his account doesn't exist"
# =====================================================================
# Broken (DC01): ADUC -> New User in the default Users container, with the @homelab.local suffix

# Host PC: is he in Entra? Search for Jane too, so an empty result means something (a positive control)
Connect-MgGraph -Scopes "User.ReadWrite.All", "Organization.Read.All"
Get-MgUser -Search '"displayName:Jane"' -ConsistencyLevel eventual | Select-Object DisplayName, UserPrincipalName
Get-MgUser -Search '"displayName:Sam"' -ConsistencyLevel eventual | Select-Object DisplayName, UserPrincipalName

# DC01: compare him with a user who works
Get-ADUser slee   -Properties UserPrincipalName, DistinguishedName | Select-Object Name, UserPrincipalName, DistinguishedName
Get-ADUser jsmith -Properties UserPrincipalName, DistinguishedName | Select-Object Name, UserPrincipalName, DistinguishedName
# CN=Users and @homelab.local. Sync Service Manager -> AD connector -> Containers: Users isn't in the sync scope.
# (The browse prompt pre-fills the MSOL_ account, whose password nobody knows: sign in with a domain admin instead)

# Fix (DC01): UPN first, then move, so the first sync is already correct
Set-ADUser slee -UserPrincipalName "slee@kazhomelab.onmicrosoft.com"
Get-ADUser slee | Move-ADObject -TargetPath "OU=Staff,OU=HomeLab,DC=homelab,DC=local"
Start-ADSyncSyncCycle -PolicyType Delta      # Justified: the user is waiting

# Host PC: usage location, then a licence
$sku = Get-MgSubscribedSku | Where-Object SkuPartNumber -eq "SPB"
Update-MgUser -UserId "slee@kazhomelab.onmicrosoft.com" -UsageLocation "AU"
Set-MgUserLicense -UserId "slee@kazhomelab.onmicrosoft.com" -AddLicenses @(@{SkuId = $sku.SkuId}) -RemoveLicenses @()

# =====================================================================
# Ticket 1002: "The logon message keeps changing"
# =====================================================================
# Broken (Intune): a settings catalog policy "Logon Banner (Intune)" with a different logon title and text

# DC01: which GPO already sets the logon message?
Get-GPO -All | ForEach-Object {
    if ((Get-GPOReport -Guid $_.Id -ReportType Xml) -match "LegalNotice") { $_.DisplayName }
}   # Workstation Security

# CLIENT01: what's on the PC right now? Run after each event below
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" |
    Select-Object LegalNoticeCaption, LegalNoticeText
# Intune sync -> Intune's text. gpupdate /force -> the GPO's text again. The last writer wins

# Remote gpupdate from DC01 first failed: CLIENT01's Windows Firewall blocked it
Invoke-GPUpdate -Computer CLIENT01 -Force -RandomDelayInMinutes 0
# Fixed with a new GPO "Workstation Remote Management" on Workstations: inbound rules for
# Remote Scheduled Tasks Management (RPC, RPC-EPMAP) and WMI-In, Domain profile only, remote address 192.168.50.10 only
gpresult /s CLIENT01 /scope computer /r      # From DC01: Jane can't run computer-scope gpresult on the PC

# Fix: one owner per setting. Intune keeps it. Both logon message settings were removed from Workstation Security
# (GPMC only: security options live in GptTmpl.inf). Removing a GPO setting doesn't revert the PC ("tattooing"),
# so the Intune policy had to exist first. Proof of ownership on CLIENT01:
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\LocalPoliciesSecurityOptions" |
    Format-List InteractiveLogon*
# *_WinningProvider = Intune's enrolment ID. The banner stayed on Intune's text after a forced remote gpupdate

# =====================================================================
# Ticket 1003: "I can't open Outlook on my work PC"
# =====================================================================
# Broken (Intune): Windows baseline -> Minimum OS version 10.0.30000.0 (a build that doesn't exist)

Connect-MgGraph -Scopes "DeviceManagementConfiguration.Read.All", "DeviceManagementManagedDevices.Read.All"
Get-MgDeviceManagementManagedDevice -Filter "deviceName eq 'CLIENT01'" |
    Select-Object DeviceName, ComplianceState, LastSyncDateTime, OsVersion

# When was the policy changed and which version is it?
$base = "https://graph.microsoft.com/v1.0/deviceManagement/deviceCompliancePolicies"
$pol  = (Invoke-MgGraphRequest -Method GET -Uri $base -OutputType PSObject).value | Where-Object displayName -eq "Windows baseline"
$pol | Select-Object displayName, lastModifiedDateTime, version
# The Intune audit log showed who changed it: OsMinimumVersion <null> -> 10.0.30000.0.
# Many devices failing one setting at once points to a policy change, not device faults

# Fix (Intune): minimum OS 10.0.26100.0, as intended. Jane pressed Check access in Company Portal

# =====================================================================
# Ticket 1004: "Can't get into Outlook, Company Portal acting strange"
# =====================================================================
# Baseline: the same Device ID in dsregcmd, Entra and Intune
dsregcmd /status | Select-String "AzureAdJoined|DomainJoined|DeviceId|AzureAdPrt"    # CLIENT01
Connect-MgGraph -Scopes "Device.Read.All", "DeviceManagementManagedDevices.Read.All"     # Host PC
Get-MgDevice -Filter "displayName eq 'CLIENT01'" |
    Select-Object DisplayName, Id, DeviceId, TrustType, IsCompliant, IsManaged, OnPremisesSyncEnabled

# Broken (DC01): CLIENT01 moved out of the synced Workstations OU
Get-ADComputer CLIENT01 | Move-ADObject -TargetPath "CN=Computers,DC=homelab,DC=local"
# Effects: Workstation GPOs dropped, sync deleted the hybrid device, Intune Pilot Devices lost its member,
# compliance Not evaluated, Edge "Switch Edge profile" loop, Company Portal signed out
dsregcmd /status | Select-String "AzureAdJoined|DeviceId|DeviceAuthStatus|AzureAdPrt "   # CLIENT01
# DeviceAuthStatus: FAILED. Device is either disabled or deleted

# Fix (DC01): move it back and sync. Sync restored the same object (same Object ID, group membership kept)
Get-ADComputer CLIENT01 | Move-ADObject -TargetPath "OU=Workstations,OU=HomeLab,DC=homelab,DC=local"
Start-ADSyncSyncCycle -PolicyType Delta
# Then restart CLIENT01: DeviceAuthStatus SUCCESS, compliant, Outlook and Company Portal working, GPOs back

# =====================================================================
# Ticket 1005: "My PC is asking for a BitLocker recovery key"
# =====================================================================
# Broken (CLIENT01, elevated): deletes the TPM protector. Protection is suspended for one reboot,
# so the recovery screen appears on the second boot
manage-bde -forcerecovery C:

# The call: ask for the Key ID on the screen, verify the user's identity, then find the matching key
# (Entra -> Devices -> BitLocker keys, Intune -> Recovery keys, ADUC, or Graph). Every key view is audited
Connect-MgGraph -Scopes "BitLockerKey.Read.All", "Device.Read.All"
(Get-MgInformationProtectionBitlockerRecoveryKey -BitlockerRecoveryKeyId "<Key ID from the screen>" -Property key).Key
# Read it to the user by phone. Never send recovery keys by email or chat.
# After unlocking, the used key is rotated automatically and a new one escrowed

# After unlocking only the recovery password protector remained, so the next boot would ask again (CLIENT01, elevated)
manage-bde -protectors -add C: -tpm
manage-bde -status C: | Select-String "Protection Status"

# =====================================================================
# Ticket 1006: leaver, Tom Nguyen. "Remove all access. His manager Jane needs his email for three months"
# =====================================================================
# 1. DC01: record what he has before removing it
Get-ADUser tnguyen -Properties Enabled, DistinguishedName | Select-Object Name, Enabled, DistinguishedName
Get-ADPrincipalGroupMembership tnguyen | Select-Object Name

# 2. DC01: AD is the source of authority for a synced user
Disable-ADAccount tnguyen
Set-ADAccountPassword tnguyen -Reset -NewPassword (Read-Host "New random password" -AsSecureString)
Set-ADUser tnguyen -Description "Leaver 5 Dec 2026, ticket 1006"

# 3. DC01: Entra stays enabled until the export runs
Start-ADSyncSyncCycle -PolicyType Delta

# 4. Host PC: kill his refresh tokens
Connect-MgGraph -Scopes "User.ReadWrite.All", "Organization.Read.All"
Get-MgUser -UserId "tnguyen@kazhomelab.onmicrosoft.com" -Property DisplayName, AccountEnabled | Select-Object DisplayName, AccountEnabled
Revoke-MgUserSignInSession -UserId "tnguyen@kazhomelab.onmicrosoft.com"

# 5. Host PC: shared mailbox and Full Access for Jane (no Send As). Must happen before the licence goes
Connect-ExchangeOnline
Set-Mailbox "tnguyen@kazhomelab.onmicrosoft.com" -Type Shared
Add-MailboxPermission "tnguyen@kazhomelab.onmicrosoft.com" -User "jsmith@kazhomelab.onmicrosoft.com" -AccessRights FullAccess -InheritanceType All
Get-Mailbox "tnguyen@kazhomelab.onmicrosoft.com" | Select-Object DisplayName, RecipientTypeDetails      # SharedMailbox

# 6. Host PC: free the licence only after confirming SharedMailbox
$sku = Get-MgSubscribedSku | Where-Object SkuPartNumber -eq "SPB"
Set-MgUserLicense -UserId "tnguyen@kazhomelab.onmicrosoft.com" -AddLicenses @() -RemoveLicenses @($sku.SkuId)

# 7. Review his one cloud-only group membership in Entra (AD doesn't touch cloud groups)
# 8. Keep Tom in the synced Staff OU: leaving the sync scope deletes the cloud user and the mailbox (see Ticket 1004)
# Review date for Jane's access and the mailbox: 5 March 2027
