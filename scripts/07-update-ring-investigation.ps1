# 07 - Update ring investigation: "Partial success, 3 of 4" with every policy applied
# Method: verify on the device, change one variable at a time, prove each change took effect

# --- The legacy endpoints don't help (Host PC) ---
# deviceConfigurationStates returned "Too many retries" and empty output, so the evidence had to come from the device
Connect-MgGraph -Scopes "DeviceManagementConfiguration.ReadWrite.All", "DeviceManagementManagedDevices.Read.All", "Group.Read.All"

# --- Device evidence (CLIENT01) ---
# Intune -> Devices -> CLIENT01 -> Collect diagnostics, or the MDM diagnostic report:
#   Settings -> Accounts -> Access work or school -> Export your management log files
# Every managed setting had Current equal to Target and no Group Policy was blocked

# --- Remove the ring, then prove the removal reached the device ---
$base   = "https://graph.microsoft.com/v1.0/deviceManagement/deviceConfigurations"
$ringId = "544e1042-eb1b-4a9c-a39c-30bad94e4398"
Invoke-MgGraphRequest -Method POST -Uri "$base/$ringId/assign" -Body '{"assignments":[]}'

# CLIENT01, after a sync: the deferral drops from 30 to 0.
# Active hours 8 to 17 couldn't prove anything: those are Windows' defaults
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update" -ErrorAction SilentlyContinue |
    Select-Object DeferFeatureUpdatesPeriodInDays, ActiveHoursStart, ActiveHoursEnd
# Intune sync status: 3 of 3. Re-adding the ring brought back 3 of 4 (reproduced)

# --- Re-add the ring to the device group ---
$devGroup = Get-MgGroup -Filter "displayName eq 'Intune Pilot Devices'"
$body = @{ assignments = @(@{ target = @{ "@odata.type" = "#microsoft.graph.groupAssignmentTarget"; groupId = $devGroup.Id } }) } |
    ConvertTo-Json -Depth 5
Invoke-MgGraphRequest -Method POST -Uri "$base/$ringId/assign" -Body $body

# --- Change the policy type: the same 12 settings as a settings catalog policy (built in the portal) ---
# With the legacy ring unassigned: 4 of 4, all 12 settings Succeeded. Registry proof on CLIENT01:
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update" -ErrorAction SilentlyContinue |
    Select-Object DeferFeatureUpdatesPeriodInDays, ConfigureDeadlineForQualityUpdates, SetDisablePauseUXAccess
# 30, 2, 1. Watch the catalog's display names: "Set Disable UXWU Access" blocks checking for updates,
# "Block 'Pause Updates' ability" (Update/SetDisablePauseUXAccess) is the one that blocks pausing

# --- Which management source owns a setting? (CLIENT01) ---
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update" |
    Format-List *_WinningProvider

# Outcome: the legacy ring was kept (it's the documented approach and what Windows Autopatch uses)
# and the counter documented as a known reporting issue. The catalog copy stays unassigned as evidence.
