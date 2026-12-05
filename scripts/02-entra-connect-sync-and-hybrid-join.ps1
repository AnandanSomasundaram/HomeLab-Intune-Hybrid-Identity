# 02 - Entra Connect Sync checks and hybrid join
# Entra Connect Sync 2.6.92.0 was installed on DC01 with the wizard:
#   Customize (not Express), Password Hash Sync, existing homelab.local forest,
#   OU filtering: Staff, Workstations and Groups only, source anchor ms-DS-ConsistencyGuid,
#   application-based authentication (no sync service account password to steal)

# --- Sync checks (DC01) ---
# Open a NEW PowerShell window after installing, or the ADSync cmdlets aren't recognised
Import-Module ADSync
Get-ADSyncScheduler | Select-Object SyncCycleEnabled, CurrentlyEffectiveSyncCycleInterval, NextSyncCycleStartTimeInUTC
Get-ADSyncRunProfileResult -NumberRequested 5 | Select-Object RunProfileName, ConnectorName, Result, StartDate

# Force a delta sync only when someone is waiting. Otherwise the 30-minute cycle runs on its own
Start-ADSyncSyncCycle -PolicyType Delta

# The AD connector account the installer created. Entra Connect manages its password: never reset it by hand
Get-ADUser -Filter "SamAccountName -like 'MSOL_*'" | Select-Object Name, DistinguishedName, Enabled

# The immutable link between each AD user and its cloud copy is populated
Get-ADUser jsmith -Properties mS-DS-ConsistencyGuid | Select-Object Name, mS-DS-ConsistencyGuid

# Access creep left over from Lab 1 Ticket 4: Tom no longer needs the Finance Team group
Remove-ADGroupMember "Finance Team" -Members tnguyen -Confirm:$false

# --- Hybrid join (DC01) ---
# Done in the wizard: Configure device options -> Configure Microsoft Entra hybrid join -> Windows 10 or later.
# The wizard writes a Service Connection Point (SCP): the AD object that tells domain PCs which tenant to register with
$scp = "CN=62a0ff2e-97b9-4513-943f-0d221bd30080,CN=Device Registration Configuration,CN=Services,CN=Configuration,DC=homelab,DC=local"
Get-ADObject -Identity $scp -Properties keywords | Select-Object -ExpandProperty keywords
# azureADName is the tenant domain and azureADId is the tenant ID (blurred in the screenshot)

# --- Hybrid join (CLIENT01, signed in as Jane) ---
# A scheduled task registers the device at sign-in and periodically. The first check showed AzureAdJoined NO:
# registration simply hadn't run yet
whoami
dsregcmd /status | Select-String "AzureAdJoined|DomainJoined|DeviceId|TpmProtected|DeviceAuthStatus|AzureAdPrt "
# Result: AzureAdJoined YES, DomainJoined YES, TpmProtected YES, DeviceAuthStatus SUCCESS, AzureAdPrt YES
