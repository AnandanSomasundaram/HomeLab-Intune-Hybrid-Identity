# 08 - Conditional Access: MFA for admins plus Office 365 only on a compliant device
# Run on: the Host PC, as the daily admin

Connect-MgGraph -Scopes "Policy.ReadWrite.ConditionalAccess", "Policy.Read.All", "Group.Read.All", "User.Read.All"

# --- Security Defaults off (they can't run alongside Conditional Access) ---
Update-MgPolicyIdentitySecurityDefaultEnforcementPolicy -IsEnabled:$false
# Turning them off created four Microsoft-managed policies, already On: block legacy authentication,
# MFA for Azure management, MFA for all users and MFA for admins. The break-glass account was excluded from them

# The break-glass account: excluded from every policy, so a broken policy or MFA can't lock everyone out
$bg = Get-MgUser -UserId "<break-glass account UPN>"

# --- CA01: require MFA for Global Administrators, all resources ---
# The "Don't lock yourself out" warning pre-selects excluding the current user. Don't: that would exempt the daily admin
New-MgIdentityConditionalAccessPolicy -BodyParameter @{
    displayName   = "CA01 - Require MFA for admins"
    state         = "enabled"
    conditions    = @{
        users          = @{ includeRoles = @("62e90394-69f5-4237-9190-012177145e10"); excludeUsers = @($bg.Id) }  # Global Administrator
        applications   = @{ includeApplications = @("All") }
        clientAppTypes = @("all")
    }
    grantControls = @{ operator = "OR"; builtInControls = @("mfa") }
}

# --- CA02: require a compliant device for Office 365 on Windows, pilot users only ---
# Report-only first: a blocking policy is proven before it blocks anyone
$pilot = Get-MgGroup -Filter "displayName eq 'Intune Pilot'"
$ca02 = New-MgIdentityConditionalAccessPolicy -BodyParameter @{
    displayName   = "CA02 - Require compliant device for Office 365"
    state         = "enabledForReportingButNotEnforced"
    conditions    = @{
        users          = @{ includeGroups = @($pilot.Id); excludeUsers = @($bg.Id) }
        applications   = @{ includeApplications = @("Office365") }
        platforms      = @{ includePlatforms = @("windows") }       # Only Windows has a compliance policy
        clientAppTypes = @("all")
    }
    grantControls = @{ operator = "OR"; builtInControls = @("compliantDevice") }
}

# Test in report-only, then read the sign-in logs (Report-only tab):
#   Jane on CLIENT01 (Edge, hybrid joined, compliant)  -> Success
#   Jane on the unmanaged host PC (Chrome)            -> Failure (would be blocked)
#   Tom on the host PC (not in the pilot)              -> Not applied
# Then enforce
Update-MgIdentityConditionalAccessPolicy -ConditionalAccessPolicyId $ca02.Id -State "enabled"
