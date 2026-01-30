# Quick Start Guide

## 5-Minute Setup

### Step 1: Run Setup (1 minute)

```powershell
cd email-migration
./setup-environment.ps1
```

This installs all prerequisites and verifies your environment.

### Step 2: Test Backup (2 minutes)

```powershell
# Backup first 10 messages to test
./backup-email.ps1 -MaxMessages 10
```

You'll be prompted to sign in with your Microsoft account.

### Step 3: Verify Test (1 minute)

```powershell
./verify-backup.ps1 -BackupPath "./data/latest"
```

### Step 4: Full Backup (varies)

```powershell
# Backup entire mailbox
./backup-email.ps1
```

This may take several hours depending on mailbox size.

### Step 5: Create Archive (1 minute per GB)

```powershell
./compress-backup.ps1 -BackupPath "./data/latest"
```

## Common Commands

```powershell
# Full backup
./backup-email.ps1

# Backup specific folder
./backup-email.ps1 -Folder "Inbox"

# Backup without attachments (faster)
./backup-email.ps1 -DownloadAttachments $false

# Verify backup
./verify-backup.ps1 -BackupPath "./data/latest"

# Create archive
./compress-backup.ps1 -BackupPath "./data/latest"

# Export to EML
./export-to-eml.ps1 -BackupPath "./data/latest"
```

## Troubleshooting

### "Access Denied"
- Ensure you have permissions to the mailbox
- Try disconnecting: `Disconnect-MgGraph`
- Re-run the script

### "7-Zip not found"
```powershell
# macOS
brew install p7zip

# Windows
winget install 7zip.7zip
```

### Check Logs
```powershell
Get-Content ./logs/backup-*.log | Select-Object -Last 50
```

## Next Steps

1. Review `README.md` for detailed documentation
2. Customize `config.json` for your needs
3. Set up scheduled backups (see README.md)
4. Store archives in a safe location

## Support

For issues, check the main `README.md` or contact IT support.
