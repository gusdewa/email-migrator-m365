# Export to EML Script
# Converts JSON backup to standard .eml format for portability

param(
    [Parameter(Mandatory=$true)]
    [string]$BackupPath,

    [Parameter(Mandatory=$false)]
    [string]$OutputPath = "",

    [Parameter(Mandatory=$false)]
    [int]$MaxMessages = 0,  # 0 = all messages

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

# Helper function to encode email addresses
function Format-EmailAddress {
    param($EmailObject)

    if (-not $EmailObject) { return "" }

    if ($EmailObject.emailAddress) {
        $name = $EmailObject.emailAddress.name
        $address = $EmailObject.emailAddress.address

        if ($name -and $name -ne $address) {
            return "`"$name`" <$address>"
        } else {
            return $address
        }
    }

    return ""
}

# Helper function to format recipient list
function Format-RecipientList {
    param($Recipients)

    if (-not $Recipients -or $Recipients.Count -eq 0) { return "" }

    $formatted = @()
    foreach ($recipient in $Recipients) {
        $formatted += Format-EmailAddress -EmailObject $recipient
    }

    return ($formatted -join ", ")
}

# Helper function to encode attachment as Base64
function Get-Base64EncodedFile {
    param([string]$FilePath)

    $bytes = [System.IO.File]::ReadAllBytes($FilePath)
    $base64 = [Convert]::ToBase64String($bytes)

    # Split into 76-character lines (MIME standard)
    $lines = @()
    for ($i = 0; $i -lt $base64.Length; $i += 76) {
        $length = [Math]::Min(76, $base64.Length - $i)
        $lines += $base64.Substring($i, $length)
    }

    return ($lines -join "`r`n")
}

try {
    # Setup logging
    $timestamp = Get-Date -Format "yyyy-MM-dd_HHmmss"
    if ([string]::IsNullOrEmpty($LogFile)) {
        $script:LogFile = "./logs/export-eml-$timestamp.log"
    } else {
        $script:LogFile = $LogFile
    }

    # Ensure log directory exists
    $logDir = Split-Path -Parent $script:LogFile
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    Write-Log "=== Export to EML Script ==="
    Write-Log "Converting backup to .eml format"
    Write-Log "Backup path: $BackupPath"

    # Check if backup path exists
    if (-not (Test-Path $BackupPath)) {
        Write-Log "Backup path does not exist: $BackupPath" -IsError
        exit 1
    }

    # Set output path
    if ([string]::IsNullOrEmpty($OutputPath)) {
        $OutputPath = Join-Path $BackupPath "eml-export"
    }

    Write-Log "Output path: $OutputPath"

    # Create output directory
    if (-not (Test-Path $OutputPath)) {
        New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
    }

    # Get message directories
    $emailsPath = Join-Path $BackupPath "emails"
    if (-not (Test-Path $emailsPath)) {
        Write-Log "Emails directory not found: $emailsPath" -IsError
        exit 1
    }

    $messageDirs = Get-ChildItem -Path $emailsPath -Directory -Filter "message-*"
    Write-Log "Found $($messageDirs.Count) messages to convert"

    if ($MaxMessages -gt 0 -and $messageDirs.Count -gt $MaxMessages) {
        $messageDirs = $messageDirs | Select-Object -First $MaxMessages
        Write-Log "Limiting export to $MaxMessages messages"
    }

    $exportCount = 0
    $errorCount = 0

    # Process each message
    foreach ($msgDir in $messageDirs) {
        try {
            $exportCount++
            $emailJsonPath = Join-Path $msgDir.FullName "email.json"

            if (-not (Test-Path $emailJsonPath)) {
                Write-Log "Skipping $($msgDir.Name): email.json not found" -IsWarning
                $errorCount++
                continue
            }

            # Load message data
            $emailData = Get-Content $emailJsonPath | ConvertFrom-Json

            # Generate EML filename
            $subject = if ($emailData.subject) { $emailData.subject } else { "NoSubject" }
            $safeSubject = $subject -replace '[\\/:*?"<>|]', '_'
            $safeSubject = $safeSubject.Substring(0, [Math]::Min(50, $safeSubject.Length))
            $emlFilename = "$exportCount-$safeSubject.eml"
            $emlPath = Join-Path $OutputPath $emlFilename

            # Build EML content
            $boundary = "----=_Part_$(Get-Random -Minimum 1000 -Maximum 9999)_$(Get-Date -Format 'yyyyMMddHHmmss')"
            $emlContent = @()

            # Headers
            $emlContent += "From: $(Format-EmailAddress -EmailObject $emailData.from)"
            $emlContent += "To: $(Format-RecipientList -Recipients $emailData.toRecipients)"

            if ($emailData.ccRecipients -and $emailData.ccRecipients.Count -gt 0) {
                $emlContent += "Cc: $(Format-RecipientList -Recipients $emailData.ccRecipients)"
            }

            $emlContent += "Subject: $($emailData.subject)"
            $emlContent += "Date: $($emailData.sentDateTime)"

            if ($emailData.internetMessageId) {
                $emlContent += "Message-ID: $($emailData.internetMessageId)"
            }

            $emlContent += "MIME-Version: 1.0"

            # Check if we have attachments
            $attachmentDir = Join-Path $msgDir.FullName "attachments"
            $hasAttachments = (Test-Path $attachmentDir) -and ((Get-ChildItem -Path $attachmentDir -File).Count -gt 0)

            if ($hasAttachments) {
                $emlContent += "Content-Type: multipart/mixed; boundary=`"$boundary`""
                $emlContent += ""
                $emlContent += "This is a multi-part message in MIME format."
                $emlContent += ""
                $emlContent += "--$boundary"
            }

            # Body
            $bodyHtml = Join-Path $msgDir.FullName "body.html"
            $bodyTxt = Join-Path $msgDir.FullName "body.txt"

            if (Test-Path $bodyHtml) {
                $emlContent += "Content-Type: text/html; charset=utf-8"
                $emlContent += "Content-Transfer-Encoding: 8bit"
                $emlContent += ""
                $emlContent += Get-Content $bodyHtml -Raw
            } elseif (Test-Path $bodyTxt) {
                $emlContent += "Content-Type: text/plain; charset=utf-8"
                $emlContent += "Content-Transfer-Encoding: 8bit"
                $emlContent += ""
                $emlContent += Get-Content $bodyTxt -Raw
            } else {
                $emlContent += "Content-Type: text/plain; charset=utf-8"
                $emlContent += ""
                $emlContent += "(No body content)"
            }

            # Attachments
            if ($hasAttachments) {
                $attachments = Get-ChildItem -Path $attachmentDir -File

                foreach ($attachment in $attachments) {
                    $emlContent += ""
                    $emlContent += "--$boundary"
                    $emlContent += "Content-Type: application/octet-stream; name=`"$($attachment.Name)`""
                    $emlContent += "Content-Transfer-Encoding: base64"
                    $emlContent += "Content-Disposition: attachment; filename=`"$($attachment.Name)`""
                    $emlContent += ""
                    $emlContent += Get-Base64EncodedFile -FilePath $attachment.FullName
                }

                $emlContent += ""
                $emlContent += "--$boundary--"
            }

            # Save EML file
            $emlContent -join "`r`n" | Out-File -FilePath $emlPath -Encoding UTF8

            if ($exportCount % 50 -eq 0) {
                Write-Log "Progress: $exportCount messages exported..."
            }

        } catch {
            Write-Log "Error exporting $($msgDir.Name): $($_.Exception.Message)" -IsWarning
            $errorCount++
        }
    }

    # Summary
    Write-Log "`n=== EXPORT SUMMARY ==="
    Write-Log "Messages exported: $exportCount"
    Write-Log "Errors: $errorCount"
    Write-Log "Output directory: $OutputPath"

    $totalSize = (Get-ChildItem -Path $OutputPath -File | Measure-Object -Property Length -Sum).Sum
    Write-Log "Total size: $([math]::Round($totalSize/1MB, 2)) MB"

    Write-Log "`n=== EXPORT COMPLETE ==="
    Write-Log "EML files are ready for import into email clients."
    Write-Log "`nLog file: $script:LogFile"

} catch {
    Write-Log "`nExport failed: $($_.Exception.Message)" -IsError
    Write-Log "Error details: $($_.Exception.GetType().FullName)" -IsError
    if ($_.ScriptStackTrace) {
        Write-Log "Stack trace: $($_.ScriptStackTrace)" -IsError
    }
    exit 1
}
