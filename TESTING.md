# Testing Guide

## Pre-Testing Checklist

- [ ] PowerShell 7+ installed
- [ ] 7-Zip installed
- [ ] Internet connectivity available
- [ ] Microsoft 365 account credentials ready
- [ ] Sufficient disk space (at least 10GB free for testing)

## Test Plan

### Phase 1: Environment Setup (5 minutes)

```powershell
cd /Users/dewa/Documents/srx/codes/m365/email-migration
./setup-environment.ps1
```

**Expected Results:**
- ✓ PowerShell version check passes (7+)
- ✓ Microsoft Graph modules installed
- ✓ 7-Zip found
- ✓ Directories created (data/, logs/)
- ✓ Microsoft Graph connection successful
- ✓ File permissions validated

**If Failed:**
- Review log file in `./logs/setup-*.log`
- Check error messages for specific issues
- Verify prerequisites installed correctly

---

### Phase 2: Small Backup Test (5 minutes)

```powershell
./backup-email.ps1 -MaxMessages 10 -DownloadAttachments $true
```

**Expected Results:**
- ✓ Authentication prompt appears
- ✓ Successfully connects to Microsoft Graph
- ✓ Creates timestamped directory in `./data/`
- ✓ Downloads 10 messages
- ✓ Creates `metadata.json`
- ✓ Creates `emails/messages.json`
- ✓ Creates individual message directories
- ✓ Downloads attachments (if present)
- ✓ Creates log file with no errors
- ✓ Displays summary statistics

**Files to Check:**
```powershell
# Check backup directory structure
ls -R ./data/latest/

# Check metadata
cat ./data/latest/metadata.json

# Check messages
cat ./data/latest/emails/messages.json | ConvertFrom-Json | Measure-Object

# Check log
cat ./logs/backup-*.log
```

**Validation:**
```powershell
# Count message directories
(Get-ChildItem ./data/latest/emails/message-*).Count
# Should be: 10

# Check metadata message count
(Get-Content ./data/latest/metadata.json | ConvertFrom-Json).messageCount
# Should be: 10
```

---

### Phase 3: Verify Backup (2 minutes)

```powershell
./verify-backup.ps1 -BackupPath "./data/latest"
```

**Expected Results:**
- ✓ metadata.json found and valid
- ✓ emails directory exists
- ✓ messages.json valid
- ✓ Message count matches
- ✓ All message files valid JSON
- ✓ No critical issues
- ✓ Verification PASSED

**If Failed:**
- Review warnings and issues in output
- Check log file: `./logs/verify-*.log`
- Re-run backup if critical issues found

---

### Phase 4: Compression Test (2 minutes)

```powershell
./compress-backup.ps1 -BackupPath "./data/latest"
```

**Expected Results:**
- ✓ 7-Zip executable found
- ✓ Archive created in `./data/archives/`
- ✓ Compression completes successfully
- ✓ Archive integrity verified
- ✓ SHA256 checksum generated
- ✓ Compression ratio displayed (typically 60-80%)

**Files to Check:**
```powershell
# Check archive exists
ls ./data/archives/

# Verify checksum file
cat ./data/archives/*.sha256

# Test archive manually
7z t ./data/archives/*.7z
```

**Validation:**
```powershell
# Compare sizes
$original = (Get-ChildItem ./data/latest -Recurse | Measure-Object -Property Length -Sum).Sum
$compressed = (Get-Item ./data/archives/*.7z).Length
$ratio = (1 - ($compressed / $original)) * 100
Write-Host "Compression ratio: $([math]::Round($ratio, 2))%"
# Should be: 60-80% typically
```

---

### Phase 5: EML Export Test (2 minutes)

```powershell
./export-to-eml.ps1 -BackupPath "./data/latest" -MaxMessages 10
```

**Expected Results:**
- ✓ Creates eml-export directory
- ✓ Converts 10 messages to .eml format
- ✓ EML files are valid MIME format
- ✓ Attachments encoded in Base64
- ✓ No export errors

**Files to Check:**
```powershell
# Check EML files
ls ./data/latest/eml-export/

# Count EML files
(Get-ChildItem ./data/latest/eml-export/*.eml).Count
# Should be: 10

# Inspect an EML file
cat ./data/latest/eml-export/1-*.eml | Select-Object -First 30
```

---

### Phase 6: Full Backup Test (2-8 hours)

**Only proceed if all previous tests pass.**

```powershell
./backup-email.ps1 -UserEmail "rahadian.dewandono@srx.id"
```

**Expected Results:**
- ✓ Connects to mailbox successfully
- ✓ Retrieves all mail folders
- ✓ Processes each folder
- ✓ Downloads all messages
- ✓ Downloads all attachments
- ✓ Progress updates every 50 messages
- ✓ Completes without critical errors
- ✓ Final summary shows total counts

**Monitor Progress:**
```powershell
# In another terminal, watch the log file
tail -f ./logs/backup-*.log

# Check current message count
(Get-ChildItem ./data/latest/emails/message-*).Count

# Check disk space
du -sh ./data/latest
```

---

### Phase 7: Full Verification (5 minutes)

```powershell
./verify-backup.ps1 -BackupPath "./data/latest"
```

**Expected Results:**
- ✓ All checks pass
- ✓ Message counts match
- ✓ No critical issues
- ✓ Minimal or no warnings

---

### Phase 8: Full Archive Creation (varies)

```powershell
./compress-backup.ps1 -BackupPath "./data/latest"
```

**Expected Results:**
- ✓ Archive created successfully
- ✓ Significant size reduction (60-80%)
- ✓ Integrity verified
- ✓ Checksum generated

**Final Validation:**
```powershell
# Verify checksum
Get-FileHash ./data/archives/*.7z -Algorithm SHA256

# Test extraction (to temp location)
7z t ./data/archives/*.7z

# Optional: Test extraction to verify
7z x ./data/archives/*.7z -o./test-restore/
```

---

## Test Results Template

```
=== M365 Email Backup Test Results ===

Date: _______________
Tester: _______________

Phase 1 - Environment Setup:  [ PASS / FAIL ]
Phase 2 - Small Backup:       [ PASS / FAIL ]
Phase 3 - Verification:       [ PASS / FAIL ]
Phase 4 - Compression:        [ PASS / FAIL ]
Phase 5 - EML Export:         [ PASS / FAIL ]
Phase 6 - Full Backup:        [ PASS / FAIL ]
Phase 7 - Full Verification:  [ PASS / FAIL ]
Phase 8 - Full Archive:       [ PASS / FAIL ]

=== Statistics ===

Total messages backed up: _______________
Total attachments: _______________
Total size (uncompressed): _______________ MB
Total size (compressed): _______________ MB
Compression ratio: _______________ %
Backup duration: _______________ hours

=== Issues Encountered ===

1. _______________________________________________
2. _______________________________________________
3. _______________________________________________

=== Notes ===

_____________________________________________________
_____________________________________________________
_____________________________________________________

Overall Result: [ PASS / FAIL ]
```

## Rollback Procedure

If testing fails and you need to start over:

```powershell
# Remove test data
Remove-Item ./data/* -Recurse -Force

# Remove test logs
Remove-Item ./logs/* -Force

# Disconnect from Graph
Disconnect-MgGraph

# Re-run setup
./setup-environment.ps1
```

## Performance Benchmarks

Record these metrics during testing:

| Metric | Target | Actual |
|--------|--------|--------|
| Messages/minute (no attachments) | 100-200 | _____ |
| Messages/minute (with attachments) | 50-100 | _____ |
| Compression ratio | 60-80% | _____ |
| Compression speed | 1 min/GB | _____ |
| Verification speed | <1 min/1000 msgs | _____ |

## Known Limitations

Document any limitations discovered during testing:

- Maximum attachment size: 150MB (configurable)
- Rate limiting: ~100-200 requests/minute
- Symlink creation: May require admin on Windows
- Large mailboxes: May take several hours

## Success Criteria

All tests must meet these criteria to pass:

- [ ] All phases complete without critical errors
- [ ] Message counts match across all files
- [ ] All JSON files are valid
- [ ] Attachments download successfully
- [ ] Archive integrity verified
- [ ] Checksums match
- [ ] Logs show no authentication failures
- [ ] Backup can be verified and compressed
- [ ] EML export produces valid files

## Next Steps After Successful Testing

1. Schedule regular backups (see README.md)
2. Store archive in secure off-site location
3. Document any environment-specific configurations
4. Create backup retention policy
5. Test restoration procedure
6. Brief team on backup procedures
