# 05 - Intune policies: the PowerShell parts and the proof on CLIENT01
# The compliance, BitLocker, lock and update ring policies were built in the Intune portal (settings in the README).
# Every policy was checked twice: in Intune and on CLIENT01 itself without admin rights.

# --- Step 0 (portal) ---
# Endpoint security -> Device compliance -> Compliance policy settings ->
#   Mark devices with no compliance policy assigned as: Not compliant. Secure by default

# --- Policy 3: 10 minute lock (CLIENT01, as Jane) ---
# Settings catalog -> Local Policies Security Options -> Interactive Logon Machine Inactivity Limit = 600
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name InactivityTimeoutSecs `
    -ErrorAction SilentlyContinue | Select-Object InactivityTimeoutSecs        # 600 (also tested at 30, then set back)

# --- Policy 4: Pilot Ring update ring (CLIENT01, as Jane) ---
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update" -ErrorAction SilentlyContinue |
    Select-Object DeferQualityUpdatesPeriodInDays, DeferFeatureUpdatesPeriodInDays, ConfigureDeadlineForQualityUpdates,
        ConfigureDeadlineGracePeriod, SetDisablePauseUXAccess, ActiveHoursStart, ActiveHoursEnd
# 0, 30, 2, 2, 1, 8, 17

# --- Policy 5: Company Portal, Required for the Intune Pilot users (Host PC) ---
# Portal: Apps -> Windows -> Create -> Microsoft Store app (new) -> Company Portal (9WZDNCRFJ3PZ), install behaviour System
Connect-MgGraph -Scopes "DeviceManagementApps.ReadWrite.All", "Group.Read.All"
$app = New-MgDeviceAppManagementMobileApp -BodyParameter @{
    "@odata.type"     = "#microsoft.graph.winGetApp"
    displayName       = "Company Portal"
    publisher         = "Microsoft Corporation"
    packageIdentifier = "9WZDNCRFJ3PZ"
    installExperience = @{ runAsAccount = "system" }
}
$pilot = Get-MgGroup -Filter "displayName eq 'Intune Pilot'"
New-MgDeviceAppManagementMobileAppAssignment -MobileAppId $app.Id -BodyParameter @{
    intent = "required"
    target = @{ "@odata.type" = "#microsoft.graph.groupAssignmentTarget"; groupId = $pilot.Id }
}
# Installed five minutes later (11.2.2044.0). The Intune Management Extension appeared at the same time:
# Store apps are installed by the IME, not the built-in MDM client
