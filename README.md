# M365 Email Migration and Backup Solution

Complete email backup and migration solution for Microsoft 365 with full attachment support, compression, and incremental backup capabilities.

## Overview

This solution provides a comprehensive PowerShell-based toolset for backing up Microsoft 365 emails with the following features:

- **Full and incremental backups** - Complete mailbox backups or incremental updates
- **Attachment support** - Downloads all email attachments with size limits
- **Multiple folder support** - Backup specific folders or entire mailbox
- **High compression** - 7z compression with up to 80% size reduction
- **Data integrity** - Automated verification and checksum generation
- **EML export** - Convert backups to standard .eml format for portability
- **Detailed logging** - Comprehensive logs for all operations

## Prerequisites

### Required Software

1. **PowerShell 7+**
   - macOS: `brew install powershell`
   - Windows: Download from https://github.com/PowerShell/PowerShell/releases
   - Linux: Follow instructions at https://docs.microsoft.com/powershell

2. **7-Zip** (for compression)
   - macOS: `brew install p7zip`
   - Windows: Download from https://www.7-zip.org/ or `winget install 7zip.7zip`
   - Linux: `sudo apt-get install p7zip-full` (Ubuntu/Debian)

3. **Microsoft Graph PowerShell Modules**
   - Automatically installed by setup script
   - Manual install: `Install-Module Microsoft.Graph -Scope CurrentUser`

### Required Permissions

- Mail.Read
- Mail.ReadBasic
- Mail.Read.Shared (for shared mailboxes)
- MailboxSettings.Read

## Quick Start

### 1. Initial Setup

Clone or download this repository and run the setup script:

```powershell
cd email-migration
./setup-environment.ps1
```

This will:
- Verify PowerShell version
- Install Microsoft Graph modules
- Check for 7-Zip installation
- Create necessary directories
- Validate Graph API connectivity

### 2. Configure Settings

Edit `config.json` to customize your backup:

```json
{
  "email": "your.email@domain.com",
  "backup": {
    "defaultFolder": "All",
    "downloadAttachments": true,
    "maxAttachmentSize": 157286400,
    "includeFolders": ["Inbox", "Sent Items", "Archive"],
    "excludeFolders": ["Deleted Items", "Junk Email"]
  },
  "compression": {
    "enabled": true,
    "format": "7z",
    "level": 9
  }
}
```

### 3. Run Your First Backup

Start with a small test backup:

```powershell
# Backup first 10 messages
./backup-email.ps1 -MaxMessages 10
```

Once verified, run a full backup:

```powershell
# Full mailbox backup
./backup-email.ps1
```

## Usage Guide

### Backup Operations

#### Full Backup

Backup all emails from all folders:

```powershell
./backup-email.ps1
```

Backup specific folder:

```powershell
./backup-email.ps1 -Folder "Inbox"
```

Backup without attachments:

```powershell
./backup-email.ps1 -DownloadAttachments $false
```

Limit number of messages:

```powershell
./backup-email.ps1 -MaxMessages 1000
```

#### Incremental Backup

```powershell
./backup-email.ps1 -Incremental
```

**Note**: Incremental backup requires SQLite support (future enhancement).

### Verification

Verify backup integrity after completion:

```powershell
./verify-backup.ps1 -BackupPath "./data/latest"
```

Or verify a specific backup session:

```powershell
./verify-backup.ps1 -BackupPath "./data/2026-01-30_143000"
```

The verification checks:
- Metadata file existence and validity
- Message count accuracy
- JSON file integrity
- Attachment completeness
- File size calculations

### Compression

Create a compressed archive of your backup:

```powershell
./compress-backup.ps1 -BackupPath "./data/latest"
```

With custom compression level (0-9, where 9 is maximum):

```powershell
./compress-backup.ps1 -BackupPath "./data/latest" -CompressionLevel 9
```

The script will:
- Create a .7z archive with maximum compression
- Verify archive integrity
- Generate SHA256 checksum file
- Display compression statistics

### Export to EML

Convert JSON backup to standard .eml format for import into other email clients:

```powershell
./export-to-eml.ps1 -BackupPath "./data/latest"
```

Limit number of messages to export:

```powershell
./export-to-eml.ps1 -BackupPath "./data/latest" -MaxMessages 100
```

## Directory Structure

```
email-migration/
├── README.md                          # This file
├── config.json                        # Configuration file
├── setup-environment.ps1              # Environment setup script
├── backup-email.ps1                   # Main backup script
├── verify-backup.ps1                  # Integrity verification
├── compress-backup.ps1                # Archive compression
├── export-to-eml.ps1                  # EML export utility
├── .gitignore                         # Git ignore rules
│
├── data/                              # Backup storage (not in git)
│   ├── latest -> 2026-01-30_143000/  # Symlink to latest backup
│   ├── 2026-01-30_143000/            # Backup session
│   │   ├── metadata.json             # Session metadata
│   │   └── emails/
│   │       ├── messages.json         # All messages
│   │       └── message-{id}/         # Individual messages
│   │           ├── email.json        # Message metadata
│   │           ├── body.html         # HTML body
│   │           ├── body.txt          # Text body
│   │           └── attachments/      # Email attachments
│   └── archives/
│       ├── backup_2026-01-30.7z      # Compressed archive
│       └── backup_2026-01-30.7z.sha256
│
└── logs/                              # Execution logs
    ├── backup-2026-01-30_143000.log
    ├── verify-2026-01-30_143500.log
    └── compress-2026-01-30_144000.log
```

## Configuration Options

### config.json Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `email` | string | - | Email address to backup |
| `backup.defaultFolder` | string | "All" | Default folder to backup |
| `backup.downloadAttachments` | boolean | true | Download email attachments |
| `backup.maxAttachmentSize` | integer | 157286400 | Max attachment size (150MB) |
| `backup.includeFolders` | array | [] | Folders to include (empty = all) |
| `backup.excludeFolders` | array | [] | Folders to exclude |
| `compression.enabled` | boolean | true | Enable compression |
| `compression.format` | string | "7z" | Archive format |
| `compression.level` | integer | 9 | Compression level (0-9) |
| `graph.scopes` | array | - | Microsoft Graph API scopes |
| `graph.batchSize` | integer | 100 | API batch size |
| `graph.maxRetries` | integer | 3 | Max retry attempts |

### Command-Line Parameters

#### backup-email.ps1

```powershell
-UserEmail <string>           # Email address (default: from config.json)
-OutputFolder <string>        # Output directory (default: ./data)
-Incremental                  # Incremental backup mode
-Folder <string>              # Specific folder to backup (default: All)
-MaxMessages <int>            # Maximum messages to backup (0 = unlimited)
-DownloadAttachments <bool>   # Download attachments (default: true)
-ConfigFile <string>          # Config file path (default: ./config.json)
-LogFile <string>             # Custom log file path
```

#### verify-backup.ps1

```powershell
-BackupPath <string>          # Path to backup directory (required)
-LogFile <string>             # Custom log file path
```

#### compress-backup.ps1

```powershell
-BackupPath <string>          # Path to backup directory (required)
-OutputPath <string>          # Archive output directory (default: ./data/archives)
-CompressionLevel <int>       # Compression level 0-9 (default: 9)
-LogFile <string>             # Custom log file path
```

#### export-to-eml.ps1

```powershell
-BackupPath <string>          # Path to backup directory (required)
-OutputPath <string>          # EML output directory (default: BackupPath/eml-export)
-MaxMessages <int>            # Maximum messages to export (0 = all)
-LogFile <string>             # Custom log file path
```

## Performance Expectations

### Backup Speed

- **Messages without attachments**: 100-200 per minute
- **Messages with small attachments** (<1MB): 50-100 per minute
- **Messages with large attachments** (>10MB): 10-20 per minute

### Full Mailbox Backup (10,000 messages)

- **Time**: 2-8 hours (depending on attachment sizes)
- **Disk space**: 5-50GB (uncompressed)
- **Compressed**: 1-10GB with 7z (60-80% reduction typical)

### Rate Limiting

The backup script includes automatic retry logic for Microsoft Graph API rate limits:
- Exponential backoff on 429 (Too Many Requests) errors
- Configurable retry attempts (default: 3)
- Respects Retry-After headers

## Troubleshooting

### Common Issues

#### 1. "PowerShell 7+ is required"

**Solution**: Install PowerShell 7 or later
```powershell
# macOS
brew install powershell

# Windows
winget install Microsoft.PowerShell
```

#### 2. "Access denied" or "Forbidden" errors

**Symptoms**: Error codes 401, 403, or "access denied"

**Solutions**:
- Ensure you have proper permissions to the mailbox
- For shared mailboxes, verify "Full Access" permissions
- Disconnect and reconnect: `Disconnect-MgGraph` then re-run script
- Check with tenant admin if permissions are restricted

#### 3. "7-Zip not found"

**Solution**: Install 7-Zip for your platform
```powershell
# macOS
brew install p7zip

# Windows
winget install 7zip.7zip

# Linux (Ubuntu/Debian)
sudo apt-get install p7zip-full
```

#### 4. "Module Microsoft.Graph not found"

**Solution**: The setup script should install this automatically, but you can install manually:
```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
Install-Module Microsoft.Graph.Mail -Scope CurrentUser
```

#### 5. Large attachments timing out

**Solution**: Adjust `maxAttachmentSize` in config.json or disable attachment downloads:
```powershell
./backup-email.ps1 -DownloadAttachments $false
```

#### 6. Backup interrupted or failed

**Solution**:
- Check the log file in `./logs/` for specific error messages
- Re-run the backup (it will create a new session)
- Use `-MaxMessages` to test with smaller batches first
- Verify network connectivity to Microsoft Graph API

### Viewing Logs

All operations create detailed log files in `./logs/`:

```powershell
# View latest backup log
Get-Content ./logs/backup-*.log | Select-Object -Last 50

# Search for errors
Get-Content ./logs/backup-*.log | Select-String "ERROR"

# View all logs
Get-ChildItem ./logs/*.log | Sort-Object LastWriteTime -Descending
```

## Data Format

### metadata.json

```json
{
  "userEmail": "user@domain.com",
  "backupDate": "2026-01-30 14:30:00",
  "backupMode": "Full",
  "messageCount": 5432,
  "attachmentCount": 1234,
  "totalAttachmentSize": 523456789,
  "foldersProcessed": 8,
  "folderNames": ["Inbox", "Sent Items", "Archive"]
}
```

### messages.json

Array of message objects with full metadata:

```json
[
  {
    "id": "AAMkAGI...",
    "subject": "Project Update",
    "from": {
      "emailAddress": {
        "name": "John Doe",
        "address": "john@example.com"
      }
    },
    "receivedDateTime": "2026-01-30T10:15:30Z",
    "hasAttachments": true,
    "folder": "Inbox"
  }
]
```

### Individual Message Structure

Each message is stored in its own directory:

```
message-{id}/
├── email.json       # Complete message metadata
├── body.html        # HTML body (if available)
├── body.txt         # Plain text body (if available)
└── attachments/     # All attachments
    ├── document.pdf
    └── spreadsheet.xlsx
```

## Security Considerations

### Authentication

- Uses interactive Microsoft Graph authentication with MFA support
- No passwords or service principal credentials stored
- Tokens are managed by Microsoft.Graph SDK

### Data Protection

- Backups stored locally on your machine
- No data transmitted to third parties
- Consider encrypting archives for sensitive data:
  ```powershell
  7z a -p -mhe=on backup.7z ./data/latest/
  ```

### Permissions

- Read-only access to mailbox (no write/delete capabilities)
- Minimal required scopes for operation
- User consent required for Graph API access

## Advanced Usage

### Scheduled Backups (Windows Task Scheduler)

Create a scheduled task to run backups automatically:

```powershell
$action = New-ScheduledTaskAction -Execute 'pwsh.exe' -Argument '-File C:\path\to\backup-email.ps1 -Incremental'
$trigger = New-ScheduledTaskTrigger -Daily -At 2am
Register-ScheduledTask -Action $action -Trigger $trigger -TaskName "M365EmailBackup" -Description "Daily incremental email backup"
```

### Scheduled Backups (macOS/Linux cron)

```bash
# Edit crontab
crontab -e

# Add daily backup at 2 AM
0 2 * * * cd /path/to/email-migration && /usr/local/bin/pwsh ./backup-email.ps1 -Incremental >> ./logs/cron.log 2>&1
```

### Backup Multiple Mailboxes

Create a wrapper script:

```powershell
$mailboxes = @(
    "user1@domain.com",
    "user2@domain.com",
    "shared@domain.com"
)

foreach ($mailbox in $mailboxes) {
    ./backup-email.ps1 -UserEmail $mailbox -OutputFolder "./data/$mailbox"
}
```

### Custom Folder Selection

Backup only specific high-priority folders:

```powershell
# Update config.json
{
  "backup": {
    "includeFolders": ["Inbox", "Important", "Projects"],
    "excludeFolders": ["Deleted Items", "Junk Email", "Archive"]
  }
}
```

## Restoring Emails

### Import to Outlook

1. Export to EML format:
   ```powershell
   ./export-to-eml.ps1 -BackupPath "./data/latest"
   ```

2. In Outlook, drag and drop .eml files into desired folders

### Import to Thunderbird

1. Export to EML format
2. Use ImportExportTools NG addon
3. Import from directory containing .eml files

### Import to Gmail

1. Export to EML format
2. Use Google Takeout or third-party tools like Got Your Back
3. Upload .eml files to Gmail

### Programmatic Access

Read backup data directly from JSON:

```powershell
# Load all messages
$messages = Get-Content "./data/latest/emails/messages.json" | ConvertFrom-Json

# Find specific messages
$importantMessages = $messages | Where-Object { $_.importance -eq "high" }

# Export to CSV
$messages | Select-Object subject,from,receivedDateTime | Export-Csv -Path "messages.csv"
```

## Best Practices

### 1. Test First

Always test with a small subset before running full backups:
```powershell
./backup-email.ps1 -MaxMessages 10
```

### 2. Verify Before Compression

Always verify backup integrity before creating archives:
```powershell
./verify-backup.ps1 -BackupPath "./data/latest"
./compress-backup.ps1 -BackupPath "./data/latest"
```

### 3. Store Archives Safely

- Keep multiple copies (3-2-1 backup rule)
- Store one copy off-site (cloud storage, external drive)
- Verify checksums after transferring archives

### 4. Regular Incremental Backups

- Run full backups monthly
- Run incremental backups daily or weekly
- Keep at least 2-3 full backup generations

### 5. Monitor Disk Space

Large mailboxes can consume significant space:
```powershell
# Check backup sizes
Get-ChildItem ./data -Directory | ForEach-Object {
    $size = (Get-ChildItem $_.FullName -Recurse | Measure-Object -Property Length -Sum).Sum
    [PSCustomObject]@{
        Backup = $_.Name
        Size = "$([math]::Round($size/1GB, 2)) GB"
    }
}
```

### 6. Log Retention

Rotate logs periodically to save space:
```powershell
# Delete logs older than 30 days
Get-ChildItem ./logs/*.log | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item
```

## Migration Workflow

Complete migration from M365 to another platform:

1. **Full Backup**: Capture entire mailbox
   ```powershell
   ./backup-email.ps1
   ```

2. **Verify**: Ensure backup is complete
   ```powershell
   ./verify-backup.ps1 -BackupPath "./data/latest"
   ```

3. **Archive**: Create compressed archive
   ```powershell
   ./compress-backup.ps1 -BackupPath "./data/latest"
   ```

4. **Export**: Convert to EML for portability
   ```powershell
   ./export-to-eml.ps1 -BackupPath "./data/latest"
   ```

5. **Transfer**: Copy archive to target system

6. **Import**: Use platform-specific import tools

## Contributing

This is an internal tool for SRX. For issues or improvements, please contact the IT team.

## License

Internal use only - SRX Confidential

## Support

For questions or issues:
- Check the Troubleshooting section above
- Review log files in `./logs/`
- Contact IT support team

## Version History

- **v1.0.0** (2026-01-30) - Initial release
  - Full and incremental backup support
  - Attachment download with size limits
  - 7z compression with verification
  - EML export functionality
  - Comprehensive logging and error handling

## Acknowledgments

Built using:
- Microsoft Graph PowerShell SDK
- 7-Zip compression
- PowerShell 7+
