# Verify Backup Script
# Validates integrity of email backup data

param(
    [Parameter(Mandatory=$true)]
    [string]$BackupPath,

    [Parameter(Mandatory=$false)]
    [string]$LogFile = ""
)

# Helper function for logging
function Write-Log {
    param(
        [string]$Message,
        [switch]$IsError,
        [switch]$IsWarning
    )
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $LogEntry = "[$Timestamp] $Message"

    if ($IsError) {
        $LogEntry = "[ERROR] $LogEntry"
        Write-Host $LogEntry -ForegroundColor Red
    } elseif ($IsWarning) {
        $LogEntry = "[WARNING] $LogEntry"
        Write-Host $LogEntry -ForegroundColor Yellow
    } else {
        Write-Host $LogEntry -ForegroundColor Green
    }

    if ($script:LogFile) {
        Add-Content -Path $script:LogFile -Value $LogEntry
    }
}

try {
    # Setup logging
    $timestamp = Get-Date -Format "yyyy-MM-dd_HHmmss"
    if ([string]::IsNullOrEmpty($LogFile)) {
        $script:LogFile = "./logs/verify-$timestamp.log"
    } else {
        $script:LogFile = $LogFile
    }

    # Ensure log directory exists
    $logDir = Split-Path -Parent $script:LogFile
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    Write-Log "=== Backup Verification Script ==="
    Write-Log "Verifying backup at: $BackupPath"

    # Check if backup path exists
    if (-not (Test-Path $BackupPath)) {
        Write-Log "Backup path does not exist: $BackupPath" -IsError
        exit 1
    }

    $issues = @()
    $warnings = @()

    # 1. Check for metadata.json
    Write-Log "`n[1/7] Checking metadata.json..."
    $metadataPath = Join-Path $BackupPath "metadata.json"
    if (-not (Test-Path $metadataPath)) {
        $issues += "metadata.json not found"
        Write-Log "metadata.json not found" -IsError
    } else {
        try {
            $metadata = Get-Content $metadataPath | ConvertFrom-Json
            Write-Log "metadata.json valid ✓"
            Write-Log "  User: $($metadata.userEmail)"
            Write-Log "  Date: $($metadata.backupDate)"
            Write-Log "  Messages: $($metadata.messageCount)"
            Write-Log "  Attachments: $($metadata.attachmentCount)"
        } catch {
            $issues += "metadata.json is not valid JSON: $($_.Exception.Message)"
            Write-Log "metadata.json is not valid JSON" -IsError
        }
    }

    # 2. Check for emails directory
    Write-Log "`n[2/7] Checking emails directory..."
    $emailsPath = Join-Path $BackupPath "emails"
    if (-not (Test-Path $emailsPath)) {
        $issues += "emails directory not found"
        Write-Log "emails directory not found" -IsError
    } else {
        Write-Log "emails directory exists ✓"
    }

    # 3. Check for messages.json
    Write-Log "`n[3/7] Checking messages.json..."
    $messagesPath = Join-Path $emailsPath "messages.json"
    if (-not (Test-Path $messagesPath)) {
        $issues += "messages.json not found"
        Write-Log "messages.json not found" -IsError
    } else {
        try {
            $messages = Get-Content $messagesPath | ConvertFrom-Json
            Write-Log "messages.json valid ✓"
            Write-Log "  Messages in file: $($messages.Count)"

            # Verify count matches metadata
            if ($metadata -and $messages.Count -ne $metadata.messageCount) {
                $warnings += "Message count mismatch: messages.json has $($messages.Count), metadata says $($metadata.messageCount)"
                Write-Log "Message count mismatch" -IsWarning
            }
        } catch {
            $issues += "messages.json is not valid JSON: $($_.Exception.Message)"
            Write-Log "messages.json is not valid JSON" -IsError
        }
    }

    # 4. Check message directories
    Write-Log "`n[4/7] Checking message directories..."
    $messageDirs = Get-ChildItem -Path $emailsPath -Directory -Filter "message-*"
    Write-Log "Found $($messageDirs.Count) message directories"

    if ($metadata -and $messageDirs.Count -ne $metadata.messageCount) {
        $warnings += "Message directory count ($($messageDirs.Count)) doesn't match metadata ($($metadata.messageCount))"
        Write-Log "Message directory count mismatch" -IsWarning
    }

    # 5. Validate individual message files
    Write-Log "`n[5/7] Validating message files..."
    $validMessages = 0
    $invalidMessages = 0
    $messagesWithBodies = 0
    $messagesWithAttachments = 0

    foreach ($msgDir in $messageDirs) {
        $emailJsonPath = Join-Path $msgDir.FullName "email.json"

        if (-not (Test-Path $emailJsonPath)) {
            $invalidMessages++
            $warnings += "Missing email.json in $($msgDir.Name)"
            continue
        }

        try {
            $emailData = Get-Content $emailJsonPath | ConvertFrom-Json
            $validMessages++

            # Check for body files
            $bodyHtml = Join-Path $msgDir.FullName "body.html"
            $bodyTxt = Join-Path $msgDir.FullName "body.txt"
            if ((Test-Path $bodyHtml) -or (Test-Path $bodyTxt)) {
                $messagesWithBodies++
            }

            # Check for attachments
            $attachmentDir = Join-Path $msgDir.FullName "attachments"
            if (Test-Path $attachmentDir) {
                $attachments = Get-ChildItem -Path $attachmentDir -File
                if ($attachments.Count -gt 0) {
                    $messagesWithAttachments++
                }
            }

        } catch {
            $invalidMessages++
            $warnings += "Invalid email.json in $($msgDir.Name): $($_.Exception.Message)"
        }
    }

    Write-Log "Valid messages: $validMessages"
    Write-Log "Invalid messages: $invalidMessages"
    Write-Log "Messages with bodies: $messagesWithBodies"
    Write-Log "Messages with attachments: $messagesWithAttachments"

    # 6. Check attachment integrity
    Write-Log "`n[6/7] Checking attachments..."
    $attachmentCount = 0
    $attachmentSize = 0

    foreach ($msgDir in $messageDirs) {
        $attachmentDir = Join-Path $msgDir.FullName "attachments"
        if (Test-Path $attachmentDir) {
            $attachments = Get-ChildItem -Path $attachmentDir -File
            $attachmentCount += $attachments.Count

            foreach ($att in $attachments) {
                $attachmentSize += $att.Length

                # Check for zero-byte files
                if ($att.Length -eq 0) {
                    $warnings += "Zero-byte attachment: $($att.FullName)"
                }
            }
        }
    }

    Write-Log "Total attachments found: $attachmentCount"
    Write-Log "Total attachment size: $([math]::Round($attachmentSize/1MB, 2)) MB"

    if ($metadata -and $attachmentCount -ne $metadata.attachmentCount) {
        $warnings += "Attachment count mismatch: found $attachmentCount, metadata says $($metadata.attachmentCount)"
        Write-Log "Attachment count mismatch" -IsWarning
    }

    # 7. Calculate backup size
    Write-Log "`n[7/7] Calculating backup size..."
    $totalSize = (Get-ChildItem -Path $BackupPath -Recurse -File | Measure-Object -Property Length -Sum).Sum
    Write-Log "Total backup size: $([math]::Round($totalSize/1MB, 2)) MB"
    Write-Log "  Messages JSON: $([math]::Round((Get-Item $messagesPath).Length/1MB, 2)) MB"
    Write-Log "  Attachments: $([math]::Round($attachmentSize/1MB, 2)) MB"
    Write-Log "  Other: $([math]::Round(($totalSize - (Get-Item $messagesPath).Length - $attachmentSize)/1MB, 2)) MB"

    # Summary
    Write-Log "`n=== VERIFICATION SUMMARY ==="
    Write-Log "Backup path: $BackupPath"
    Write-Log "Critical issues: $($issues.Count)"
    Write-Log "Warnings: $($warnings.Count)"

    if ($issues.Count -gt 0) {
        Write-Log "`n=== CRITICAL ISSUES ===" -IsError
        foreach ($issue in $issues) {
            Write-Log "  - $issue" -IsError
        }
    }

    if ($warnings.Count -gt 0) {
        Write-Log "`n=== WARNINGS ===" -IsWarning
        foreach ($warning in $warnings) {
            Write-Log "  - $warning" -IsWarning
        }
    }

    if ($issues.Count -eq 0) {
        Write-Log "`n✓ Backup verification PASSED"
        Write-Log "The backup appears to be complete and valid."
    } else {
        Write-Log "`n✗ Backup verification FAILED" -IsError
        Write-Log "Please review the issues above and re-run the backup if necessary." -IsError
        exit 1
    }

    Write-Log "`nLog file: $script:LogFile"

} catch {
    Write-Log "`nVerification failed: $($_.Exception.Message)" -IsError
    Write-Log "Error details: $($_.Exception.GetType().FullName)" -IsError
    if ($_.ScriptStackTrace) {
        Write-Log "Stack trace: $($_.ScriptStackTrace)" -IsError
    }
    exit 1
}
