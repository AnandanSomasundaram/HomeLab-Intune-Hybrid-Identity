# 06 - BitLocker investigation: why silent encryption wouldn't protect the disk
# Symptom: the disk was encrypted, but the Windows baseline showed Error 2016281112 and Intune had no recovery key

# --- 1. The volume (CLIENT01, elevated) ---
Get-BitLockerVolume -MountPoint C: |
    Select-Object MountPoint, VolumeStatus, EncryptionPercentage, ProtectionStatus, KeyProtector
# FullyEncrypted, 100%, Protection Off, no key protectors.
# Windows' automatic device encryption had encrypted the disk but never protected it: encrypted is not protected

# --- 2. Hardware and recovery environment (CLIENT01, elevated) ---
Get-Tpm | Select-Object TpmPresent, TpmReady, TpmEnabled, TpmActivated    # All True
reagentc /info                                                            # Windows RE status: Enabled

# --- 3. The device's own log (CLIENT01, elevated) ---
Get-WinEvent -LogName "Microsoft-Windows-BitLocker/BitLocker Management" -MaxEvents 20 |
    Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List
# Event 853, 0x80310030 (FVE_E_BOOTABLE_CDDVD): "BitLocker Drive Encryption detected bootable media (CD or DVD)".
# The Windows installation ISO was still in CLIENT01's virtual DVD drive

# --- 4. Remove the blocker at its source (Host PC, PowerShell as Administrator) ---
Set-VMDvdDrive -VMName CLIENT01 -Path $null

# --- 5. Restart CLIENT01 remotely from Intune (Devices -> CLIENT01 -> Restart), then check the log again ---
Get-WinEvent -LogName "Microsoft-Windows-BitLocker/BitLocker Management" -MaxEvents 10 |
    Select-Object TimeCreated, Id, Message | Format-List
# Event 845 (key backed up to Entra), then 775 (recovery password protector), then 775 (TPM protector):
# the key was escrowed first and only then was protection turned on

# --- 6. Final state (CLIENT01, elevated) ---
manage-bde -status C:
manage-bde -protectors -get C:      # Shows the 48-digit recovery password: never paste this output anywhere
