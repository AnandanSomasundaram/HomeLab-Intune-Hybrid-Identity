# Intune and Hybrid Identity Home Lab (Microsoft 365)

I connected the domain from my [Hyper-V Active Directory home lab](https://github.com/AnandanSomasundaram/HomeLab-Active-Directory), which now sits behind my [OPNsense firewall](https://github.com/AnandanSomasundaram/HomeLab-Firewall-Segmentation), to a Microsoft 365 Business Premium tenant. Users and CLIENT01 sync to Microsoft Entra ID. CLIENT01 is hybrid joined and managed by Intune. Microsoft 365 only opens on a compliant device. Then I broke and fixed it with six helpdesk tickets.

**Skills:** Microsoft Entra ID · Entra Connect Sync · Password Hash Sync · hybrid join · Microsoft Intune · compliance policies · BitLocker · Windows Update rings · Conditional Access · MFA and passkeys · Microsoft Graph PowerShell · Group Policy · Exchange Online · dsregcmd · audit and sign-in logs · troubleshooting

**One-page summary:** [Intune and Hybrid Identity Lab (PDF)](https://anandansomasundaram.github.io/files/Intune-Hybrid-Identity-Lab-Summary.pdf)

## Lab design

```mermaid
flowchart TB
    subgraph CLOUD["Microsoft 365 Business Premium trial: kazhomelab.onmicrosoft.com"]
        ENTRA["Microsoft Entra ID<br/>Synced users and groups, hybrid joined CLIENT01<br/>Conditional Access: CA01 and CA02"]
        INTUNE["Microsoft Intune<br/>Compliance, BitLocker, 10 minute lock<br/>Update ring, Company Portal"]
    end
    FW01["FW01: OPNsense<br/>All cloud traffic leaves through the firewall"]
    subgraph SERVERS["SERVERS: 192.168.50.0/24"]
        DC01["DC01<br/>Windows Server 2025, 192.168.50.10<br/>AD DS, DNS, DHCP, Group Policy<br/>Entra Connect Sync with Password Hash Sync"]
    end
    subgraph STAFF["STAFF: 192.168.60.0/24"]
        CLIENT01["CLIENT01 (Jane)<br/>Windows 11 Enterprise, 192.168.60.100<br/>Hybrid joined, enrolled by Group Policy<br/>Compliant, BitLocker on with TPM"]
    end
    DC01 -- "Sync every 30 minutes<br/>Staff, Workstations and Groups OUs only" --> FW01
    CLIENT01 -- "Device registration, Intune check-in<br/>Microsoft 365 sign-in" --> FW01
    FW01 --> ENTRA
    FW01 --> INTUNE
    INTUNE -. "Compliance state, read by Conditional Access" .-> ENTRA
```

| Machine or service | Role in this lab | Network | Address | vCPU / RAM |
| --- | --- | --- | --- | --- |
| DC01 | AD, DNS, DHCP, Group Policy, Entra Connect Sync 2.6.92.0 | SERVERS | 192.168.50.10 | 2 / 6 GB (raised from 4 GB) |
| CLIENT01 | Jane's PC: hybrid joined, Intune managed, vTPM and Secure Boot | STAFF | 192.168.60.100 | 2 / 4 GB |
| FW01 | OPNsense firewall from Lab 2: the only way out to Microsoft 365 | All three | 192.168.50.1, 192.168.60.1 | 2 / 2 GB |
| Microsoft 365 tenant | Entra ID P1, Intune, Exchange Online, Defender for Business | Cloud | kazhomelab.onmicrosoft.com | Business Premium trial, 25 licences |

| Account or group | What it is | Why |
| --- | --- | --- |
| Break-glass account | Cloud-only Global Administrator, excluded from every Conditional Access policy | Emergency access if a policy or MFA breaks |
| Daily admin | Cloud-only Global Administrator, no licence, MFA with a Windows Hello passkey | Admin work kept apart from everyday identity. Safe from an AD compromise |
| Jane Smith | Synced user, licensed, in the pilot | The test user |
| Tom Nguyen | Synced user, licensed, not in the pilot | The control. Later the leaver in Ticket 1006 |
| Sam Lee | Synced user added in Ticket 1001 | The new starter |
| Intune Pilot | AD security group with Jane, synced | User-facing items and Conditional Access |
| Intune Pilot Devices | Entra assigned group with CLIENT01 | Device-health policies |

| | Before this lab | After this lab |
| --- | --- | --- |
| Identity | On-premises AD only | AD synced to Entra ID with Password Hash Sync |
| Sign-in names | user@homelab.local (can't be used in the cloud) | user@kazhomelab.onmicrosoft.com |
| CLIENT01 | Domain joined, Group Policy only | Hybrid joined, Intune managed, compliant |
| CLIENT01's disk | Encrypted by Windows but never protected | BitLocker on with TPM, recovery key stored in AD and Entra ID |
| Microsoft 365 access | — | Pilot users only from a compliant device |
| Admin accounts | Domain admin | Cloud-only daily admin with a passkey, plus a break-glass account |

- **Checkpoints** taken before the lab, before Entra Connect and before every risky ticket
- **No admin console on CLIENT01** unless unavoidable: restarts, syncs and diagnostics were run remotely from Intune, as a helpdesk would

## Key design decisions

| Decision | Choice | Why |
| --- | --- | --- |
| Sync engine | Entra Connect Sync, not Cloud Sync | Hybrid join needs device objects synced, which Cloud Sync doesn't do |
| Sign-in method | Password Hash Sync | Simplest and most resilient: cloud sign-in keeps working if DC01 is offline |
| Sync scope | OU filtering: Staff, Workstations and Groups | Only managed objects reach the cloud. Default containers stay out |
| Source anchor | ms-DS-ConsistencyGuid | Microsoft's recommended immutable link between each AD user and its cloud copy |
| Admin model | Cloud-only daily admin plus a break-glass account | An AD compromise can't take over the cloud admin accounts |
| Targeting | User group for user-facing items, device group for device health | Policies follow the person or the hardware, by intent |

## What I built

1. **Tenant:** a Microsoft 365 Business Premium trial (it includes Intune and the Entra ID P1 licence Conditional Access needs), set to cancel on expiry. Kept the tenant creator as the break-glass account and created a separate cloud-only daily admin. MFA registered on both.
2. **UPN suffix:** AD users signed in as `user@homelab.local`, which the cloud can't use. Added `kazhomelab.onmicrosoft.com` to the forest and applied it to every Staff user.
3. **Entra Connect Sync** on DC01 with a Customize install: Password Hash Sync, OU filtering and application-based authentication. Jane and Tom appeared in Entra with on-premises sync enabled.
4. **Hybrid join:** configured in the same wizard, which writes a Service Connection Point in AD telling domain PCs which tenant to register with. CLIENT01 registered itself: `AzureAdJoined YES`, `DomainJoined YES`, a TPM-protected device key and a Primary Refresh Token.
5. **Pilot groups and licences:** an AD group for users and an Entra group for devices. Jane was licensed in the admin center and Tom with Microsoft Graph, to practise both. Usage location has to be set first.
6. **Intune enrolment by Group Policy:** MDM user scope set to the pilot group, then an "Intune Auto Enrolment" GPO on the Workstations OU. After a restart CLIENT01 enrolled itself, ownership Corporate, with Jane as primary user.
7. **Five Intune policies** for the pilot (below), each checked twice: in Intune and on CLIENT01.
8. **Conditional Access:** MFA for admins plus Office 365 only from a compliant device. Tested in report-only before it blocked anyone.

All PowerShell is in [`scripts/`](scripts/), in the order it was run. The Intune and Conditional Access settings were also built in the portals.

## Intune policies

| # | Policy | Type | Assigned to | Key settings |
| --- | --- | --- | --- | --- |
| 0 | Tenant setting | Compliance policy settings | Whole tenant | Devices with no compliance policy are **Not compliant**: secure by default |
| 1 | Windows baseline | Compliance policy | Intune Pilot Devices | Encryption, firewall, TPM, antivirus, Defender, real-time protection, BitLocker and Secure Boot (attested). Minimum OS added in Ticket 1003 |
| 2 | Silent encryption | Endpoint security, disk encryption | Intune Pilot Devices | BitLocker with no user prompts, TPM only, recovery key stored in AD and Entra **before** encryption starts, recovery password rotation, custom recovery message |
| 3 | 10 minute lock | Settings catalog | Intune Pilot Devices | Machine inactivity limit 600 seconds |
| 4 | Pilot Ring | Update ring | Intune Pilot Devices | Quality updates 0 days, feature updates 30 days, active hours 8 AM to 5 PM, deadlines 7 and 2 days |
| 5 | Company Portal | Microsoft Store app, Required | Intune Pilot (users) | Self-service sync and Check access for users |

Password settings were left out of the compliance policy on purpose: AD and Windows sign-in already enforce them. Setting them twice risks conflicts.

## Conditional Access

| Policy | Users | Resources | Condition | Grant |
| --- | --- | --- | --- | --- |
| CA01 - Require MFA for admins | Global Administrator role, break-glass excluded | All resources | — | MFA |
| CA02 - Require compliant device for Office 365 | Intune Pilot, break-glass excluded | Office 365 | Windows devices | Device marked as compliant |

Turning off Security Defaults created four Microsoft-managed policies (block legacy authentication plus three MFA policies). I excluded the break-glass account from them and turned off the managed admin policy once CA01 replaced it.

CA02 ran in **report-only** first, then I read the sign-in logs before enforcing it:

| Test | Report-only result | After enforcing |
| --- | --- | --- |
| Jane on CLIENT01 (hybrid joined, compliant) | Success | Outlook works |
| Jane on the unmanaged host PC | Failure (would be blocked) | "You can't get there from here" |
| Tom on the host PC (not in the pilot) | Not applied | Outlook works |

Rollout order matters: devices first, policy second. Adding Tom to CA02 without a compliant device would lock him out of email.

## Two investigations

**The BitLocker saga.** Silent encryption wouldn't protect CLIENT01's disk. The disk showed `FullyEncrypted` but `Protection Off` with no key protectors: Windows had encrypted it automatically but never protected it. The TPM and recovery environment were fine. The BitLocker event log had the answer the portal didn't: **event 853, bootable media detected**. The Windows ISO was still in the VM's DVD drive. I ejected it from the host with `Set-VMDvdDrive -Path $null` and restarted CLIENT01 from Intune. Three minutes later the log showed the key backed up to Entra first and only then protection turned on.

**The update ring investigation.** Intune showed "Partial success, 3 of 4" for CLIENT01 even though every policy applied. I checked the device itself: all 21 ring settings reported Succeeded and every managed setting matched its target. Then I changed one thing at a time. Removing the ring gave 3 of 3 (the 30-day deferral disappeared from the registry, proving the removal reached the device). Re-adding it gave 3 of 4 again. The same 12 settings rebuilt as a settings catalog policy gave 4 of 4. The flag comes from how Intune reports the legacy update ring template. I kept the ring because it's Microsoft's documented approach and what Windows Autopatch uses. The counter is documented as a known reporting issue. In a real job I'd time-box this and escalate with the evidence.

## Helpdesk tickets

| # | Ticket | What I checked | Cause | Fix |
| --- | --- | --- | --- | --- |
| 1001 | "Sam Lee started today. Outlook says his account doesn't exist" | Graph search for Sam, with Jane as a positive control. Compared Sam with Jane in AD. Sync Service Manager container scope | Created in the default Users container with `@homelab.local`: outside the sync scope, so never synced | Fixed the UPN first, then moved him to Staff and synced. Licensed after setting usage location |
| 1002 | "The logon message keeps changing" | Searched every GPO for `LegalNotice`. Registry on CLIENT01 after each Intune sync and `gpupdate` | Workstation Security (GPO) and an Intune policy set the same values. The last writer won | One owner: Intune. Removed the settings from the GPO, proved with `_WinningProvider`. Added scoped firewall rules for remote `gpupdate` |
| 1003 | "I can't open Outlook on my work PC" | Intune per-setting view, sign-in log (CA02 Failure), Intune audit log | Minimum OS version set to `10.0.30000.0`, a build that doesn't exist | Set back to `10.0.26100.0`. Access returned after Check access in Company Portal |
| 1004 | "Can't get into Outlook, Company Portal acting strange" | `dsregcmd` (`DeviceAuthStatus: FAILED`), Entra audit log, connector space exports | CLIENT01 moved to the Computers container, out of the sync scope. Sync deleted the hybrid device | Moved it back and synced. Sync restored the same object, group membership and all, in about 35 minutes |
| 1005 | "My PC is asking for a BitLocker recovery key" | The Key ID on the recovery screen matched to the key in Entra. Audit log shows every key read | `manage-bde -forcerecovery` removed the TPM protector | Read the key out, then re-added the TPM protector so the next boot didn't ask again. The used key rotated automatically |
| 1006 | Leaver: Tom Nguyen. His manager needs his email for three months | Groups and licence recorded first | — | Disabled in AD and synced, sessions revoked, mailbox converted to shared with Full Access for Jane, then the licence removed. Kept in the synced OU so the mailbox survives |

The CA02 test and Ticket 1003 show how to read the block page: **"You can't get there from here"** means Entra doesn't know the device, while **"Device must comply"** means it's known and managed but failing a compliance rule.

## Real problems I solved along the way

- **UPNs written as `jsmith@`.** The bulk change ran with an empty `$suffix` variable. Set it, printed it, reran the loop. Now I print a variable before any bulk change.
- **`Get-ADSyncScheduler` wasn't recognised.** The PowerShell window was opened before Entra Connect was installed. A new window (or `Import-Module ADSync`) fixed it.
- **The first `dsregcmd` showed `AzureAdJoined NO`.** Not a fault: the registration task hadn't run yet. CLIENT01 registered itself shortly after.
- **"Something went wrong" saving the BitLocker policy.** The browser's developer tools (F12 → Network) showed a 400 BadRequest: a custom recovery message needs a recovery URL. Added the URL and it saved.
- **Firewall and antivirus errors right after a restart.** SyncML 500 errors because Windows Security Center wasn't ready yet. They cleared on the next sync: wait 5 to 10 minutes after a boot or a change before judging a policy.
- **The lock policy almost went to the wrong group.** The Review page showed the user group. Changed it to the device group before saving.
- **A misleading setting name.** In the settings catalog "Set Disable UXWU Access" blocks *checking* for updates. The setting I wanted was "Block 'Pause Updates' ability". Checking the setting's underlying name avoided the mistake.
- **The Conditional Access lockout warning pre-selected excluding my own admin account.** That would have exempted the daily admin. I proceeded without it: the break-glass account is the exclusion.
- **Remote `gpupdate` failed** because CLIENT01's own Windows Firewall blocked it. A GPO with three inbound rules, scoped to DC01's address and the Domain profile only, fixed it.

## Screenshots

| | |
| --- | --- |
| ![dsregcmd showing CLIENT01 hybrid joined](screenshots/030-dsregcmd-hybrid-joined.png) | ![BitLocker event 853](screenshots/065-bitlocker-event-853.png) |
| `dsregcmd /status` as Jane: hybrid joined, TPM-protected device key, `DeviceAuthStatus: SUCCESS` | The BitLocker saga: event 853, bootable media in the DVD drive, repeating until the ISO was ejected |
| ![CA02 blocking Jane on an unmanaged PC](screenshots/082-ca02-blocked-unmanaged-pc.png) | ![Original device object restored](screenshots/119-ticket1004-original-object-restored.png) |
| CA02 enforced: Jane blocked on the unmanaged host PC | Ticket 1004: sync restored the original device object with its group membership |

All 133 screenshots are in [`screenshots/`](screenshots/), numbered in the order they happened:

| Numbers | Section |
| --- | --- |
| 001–003 | Pre-lab checks |
| 004–007 | Tenant and admin accounts |
| 008–012 | UPN suffix |
| 013–025 | Entra Connect Sync |
| 026–032 | Hybrid join |
| 033–035 | Pilot groups and licences |
| 036–041 | Intune enrolment |
| 042–058 | Intune policies |
| 059–067 | BitLocker investigation |
| 068–073 | Update ring investigation |
| 074–082 | Conditional Access |
| 083–087 | Ticket 1001 |
| 088–098 | Ticket 1002 |
| 099–105 | Ticket 1003 |
| 106–120 | Ticket 1004 |
| 121–126 | Ticket 1005 |
| 127–133 | Ticket 1006 |

## What I'd add next

- **Next lab:** CLIENT02, a cloud-only PC deployed with Windows Autopilot. No domain dependency, so nothing like Ticket 1004 can happen
- Dynamic device groups, so pilot membership rebuilds itself if a device object is recreated
- Windows Hello for Business or authentication strengths: phishing-resistant MFA everywhere
- Entra Cloud Sync, to compare scoping and provisioning logs with Connect Sync
- A feature update policy alongside the ring, then Windows Autopatch
- A shared mailbox built from scratch with group-based permissions
- A dedicated admin workstation for RSAT, Graph and remote tools instead of DC01

---

All user names, the domain and IP addresses are made up for this lab. No passwords, recovery keys or tenant IDs are stored in this repository: they are blurred in the screenshots.
