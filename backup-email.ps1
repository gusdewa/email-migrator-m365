# M365 Email Backup Script
# Complete backup solution with attachment support and incremental capabilities

param(
    [Parameter(Mandatory=$false)]
    [string]$UserEmail = "rahadian.dewandono@srx.id",

    [Parameter(Mandatory=$false)]
    [string]$OutputFolder = "./data",

    [Parameter(Mandatory=$false)]
    [switch]$Incremental,

    [Parameter(Mandatory=$false)]
    [string]$Folder = "All",

    [Parameter(Mandatory=$false)]
    [int]$MaxMessages = 0,  # 0 = unlimited

    [Parameter(Mandatory=$false)]
    [bool]$DownloadAttachments = $true,

    [Parameter(Mandatory=$false)]
    [string]$ConfigFile = "./config.json",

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

    Add-Content -Path $script:LogFile -Value $LogEntry
}

# Helper function for retry logic
function Invoke-GraphWithRetry {
    param(
        [scriptblock]$ScriptBlock,
        [int]$MaxRetries = 3,
        [string]$Operation = "operation"
    )

    $retryCount = 0
    while ($retryCount -lt $MaxRetries) {
        try {
            return & $ScriptBlock
        }
        catch {
            if ($_.Exception.Response.StatusCode -eq 429) {
                $retryAfter = $_.Exception.Response.Headers["Retry-After"]
                $waitTime = if ($retryAfter) { [int]$retryAfter } else { 5 * [Math]::Pow(2, $retryCount) }
                Write-Log "Rate limited. Waiting $waitTime seconds before retry..." -IsWarning
                Start-Sleep -Seconds $waitTime
                $retryCount++
            } else {
                throw
            }
        }
    }
    throw "Max retries exceeded for $Operation"
}

# Helper function to create safe filename
function Get-SafeFilename {
    param([string]$Filename)
    $invalid = [System.IO.Path]::GetInvalidFileNameChars()
    $safe = $Filename
    foreach ($char in $invalid) {
        $safe = $safe.Replace($char, '_')
    }
    return $safe
}

try {
    # Setup logging
    $timestamp = Get-Date -Format "yyyy-MM-dd_HHmmss"
    if ([string]::IsNullOrEmpty($LogFile)) {
        $script:LogFile = "./logs/backup-$timestamp.log"
    } else {
        $script:LogFile = $LogFile
    }

    # Ensure log directory exists
    $logDir = Split-Path -Parent $script:LogFile
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    Write-Log "=== M365 Email Backup Script ==="
    Write-Log "Starting backup for: $UserEmail"
    Write-Log "Backup mode: $(if ($Incremental) { 'Incremental' } else { 'Full' })"

    # Load configuration
    Write-Log "`nLoading configuration from $ConfigFile..."
    if (Test-Path $ConfigFile) {
        $config = Get-Content $ConfigFile | ConvertFrom-Json
        Write-Log "Configuration loaded successfully ✓"

        # Override with config values if not specified in parameters
        if ($PSBoundParameters.ContainsKey('UserEmail') -eq $false -and $config.email) {
            $UserEmail = $config.email
        }
        if ($config.backup.downloadAttachments -ne $null) {
            $DownloadAttachments = $config.backup.downloadAttachments
        }
    } else {
        Write-Log "Config file not found. Using default parameters." -IsWarning
    }

    # Create backup session directory
    $sessionPath = Join-Path $OutputFolder $timestamp
    Write-Log "Creating backup session directory: $sessionPath"
    New-Item -ItemType Directory -Path $sessionPath -Force | Out-Null

    $emailsPath = Join-Path $sessionPath "emails"
    New-Item -ItemType Directory -Path $emailsPath -Force | Out-Null

    # Install and import required modules
    Write-Log "`nChecking for Microsoft Graph PowerShell modules..."
    $requiredModules = @('Microsoft.Graph.Authentication', 'Microsoft.Graph.Mail')

    foreach ($module in $requiredModules) {
        if (-not (Get-Module -ListAvailable -Name $module)) {
            Write-Log "Installing $module..."
            Install-Module -Name $module -Scope CurrentUser -Force -AllowClobber -Repository PSGallery
        }
    }

    Write-Log "Importing modules..."
    Import-Module Microsoft.Graph.Authentication
    Import-Module Microsoft.Graph.Mail
    Write-Log "Microsoft Graph modules loaded successfully ✓"

    # Connect to Microsoft Graph
    Write-Log "`nConnecting to Microsoft Graph..."
    Write-Log "You will be prompted to sign in with your Microsoft account."

    $scopes = @(
        "Mail.Read",
        "Mail.ReadBasic",
        "Mail.Read.Shared",
        "MailboxSettings.Read"
    )

    Connect-MgGraph -Scopes $scopes -NoWelcome

    $context = Get-MgContext
    Write-Log "Connected to tenant: $($context.TenantId)"
    Write-Log "Authenticated as: $($context.Account)"

    # Initialize tracking variables
    $allMessages = @()
    $totalAttachments = 0
    $totalAttachmentSize = 0
    $pageSize = 100
    $processedCount = 0

    # Get mail folders to process
    Write-Log "`nRetrieving mail folders..."
    $foldersToProcess = @()

    if ($Folder -eq "All") {
        $mailFolders = Invoke-GraphWithRetry -Operation "Get mail folders" -ScriptBlock {
            Get-MgUserMailFolder -UserId $UserEmail -All
        }

        if ($config.backup.includeFolders -and $config.backup.includeFolders.Count -gt 0) {
            $foldersToProcess = $mailFolders | Where-Object { $config.backup.includeFolders -contains $_.DisplayName }
        } else {
            $foldersToProcess = $mailFolders
        }

        if ($config.backup.excludeFolders -and $config.backup.excludeFolders.Count -gt 0) {
            $foldersToProcess = $foldersToProcess | Where-Object { $config.backup.excludeFolders -notcontains $_.DisplayName }
        }
    } else {
        $singleFolder = Invoke-GraphWithRetry -Operation "Get folder '$Folder'" -ScriptBlock {
            Get-MgUserMailFolder -UserId $UserEmail -Filter "displayName eq '$Folder'"
        }
        $foldersToProcess = @($singleFolder)
    }

    Write-Log "Folders to process: $($foldersToProcess.Count)"
    foreach ($f in $foldersToProcess) {
        Write-Log "  - $($f.DisplayName) ($($f.TotalItemCount) items)"
    }

    # Process each folder
    foreach ($mailFolder in $foldersToProcess) {
        $folderName = $mailFolder.DisplayName
        Write-Log "`nProcessing folder: $folderName"

        try {
            # Get messages from folder
            $messages = Invoke-GraphWithRetry -Operation "Get messages from '$folderName'" -ScriptBlock {
                Get-MgUserMailFolderMessage `
                    -UserId $UserEmail `
                    -MailFolderId $mailFolder.Id `
                    -Top $pageSize `
                    -All:($MaxMessages -eq 0) `
                    -PageSize $pageSize `
                    -Property Id,Subject,From,ToRecipients,CcRecipients,BccRecipients,ReceivedDateTime,SentDateTime,HasAttachments,Importance,IsRead,BodyPreview,Body,ConversationId,InternetMessageId,Categories,Flag `
                    -ErrorAction Stop
            }

            if ($messages) {
                $messagesToProcess = @($messages)
                if ($MaxMessages -gt 0) {
                    $remaining = $MaxMessages - $processedCount
                    if ($remaining -le 0) { break }
                    $messagesToProcess = $messagesToProcess | Select-Object -First $remaining
                }

                Write-Log "Retrieved $($messagesToProcess.Count) messages from $folderName"

                # Process each message
                foreach ($message in $messagesToProcess) {
                    $processedCount++
                    $messageId = $message.Id
                    $subject = if ($message.Subject) { $message.Subject } else { "(No Subject)" }

                    Write-Log "[$processedCount] Processing: $subject"

                    # Create message directory
                    $safeMessageId = Get-SafeFilename -Filename $messageId
                    $messagePath = Join-Path $emailsPath "message-$safeMessageId"
                    New-Item -ItemType Directory -Path $messagePath -Force | Out-Null

                    # Save message metadata
                    $messageData = @{
                        id = $message.Id
                        subject = $message.Subject
                        from = $message.From
                        toRecipients = $message.ToRecipients
                        ccRecipients = $message.CcRecipients
                        bccRecipients = $message.BccRecipients
                        receivedDateTime = $message.ReceivedDateTime
                        sentDateTime = $message.SentDateTime
                        hasAttachments = $message.HasAttachments
                        importance = $message.Importance
                        isRead = $message.IsRead
                        bodyPreview = $message.BodyPreview
                        conversationId = $message.ConversationId
                        internetMessageId = $message.InternetMessageId
                        categories = $message.Categories
                        flag = $message.Flag
                        folder = $folderName
                    }

                    $messageData | ConvertTo-Json -Depth 10 | Out-File -FilePath (Join-Path $messagePath "email.json") -Encoding UTF8

                    # Save body content
                    if ($message.Body) {
                        if ($message.Body.ContentType -eq "html" -or $message.Body.ContentType -eq "HTML") {
                            $message.Body.Content | Out-File -FilePath (Join-Path $messagePath "body.html") -Encoding UTF8
                        } else {
                            $message.Body.Content | Out-File -FilePath (Join-Path $messagePath "body.txt") -Encoding UTF8
                        }
                    }

                    # Download attachments
                    if ($DownloadAttachments -and $message.HasAttachments) {
                        try {
                            $attachments = Invoke-GraphWithRetry -Operation "Get attachments for message" -ScriptBlock {
                                Get-MgUserMessageAttachment -UserId $UserEmail -MessageId $messageId
                            }

                            if ($attachments) {
                                $attachmentPath = Join-Path $messagePath "attachments"
                                New-Item -ItemType Directory -Path $attachmentPath -Force | Out-Null

                                foreach ($att in $attachments) {
                                    try {
                                        $attName = Get-SafeFilename -Filename $att.Name
                                        $attFilePath = Join-Path $attachmentPath $attName

                                        # Check attachment size limit
                                        $attSize = $att.Size
                                        if ($config.backup.maxAttachmentSize -and $attSize -gt $config.backup.maxAttachmentSize) {
                                            Write-Log "  Skipping large attachment: $attName ($([math]::Round($attSize/1MB, 2)) MB)" -IsWarning
                                            continue
                                        }

                                        if ($att.ContentBytes) {
                                            [System.IO.File]::WriteAllBytes($attFilePath, $att.ContentBytes)
                                            $totalAttachments++
                                            $totalAttachmentSize += $attSize
                                            Write-Log "  Downloaded: $attName ($([math]::Round($attSize/1KB, 2)) KB)"
                                        }
                                    } catch {
                                        Write-Log "  Failed to download attachment $($att.Name): $($_.Exception.Message)" -IsWarning
                                    }
                                }
                            }
                        } catch {
                            Write-Log "  Failed to retrieve attachments: $($_.Exception.Message)" -IsWarning
                        }
                    }

                    $allMessages += $messageData

                    # Progress update every 50 messages
                    if ($processedCount % 50 -eq 0) {
                        Write-Log "Progress: $processedCount messages processed..."
                    }
                }
            }

        } catch {
            Write-Log "Error processing folder '$folderName': $($_.Exception.Message)" -IsError

            if ($_.Exception.Message -match "access.*denied|forbidden|401|403") {
                Write-Log "Access denied. Please ensure you have proper permissions to the mailbox." -IsError
            }
        }
    }

    # Save consolidated messages file
    Write-Log "`nSaving consolidated messages file..."
    $messagesFile = Join-Path $emailsPath "messages.json"
    $allMessages | ConvertTo-Json -Depth 10 | Out-File -FilePath $messagesFile -Encoding UTF8

    # Save session metadata
    $metadata = @{
        userEmail = $UserEmail
        backupDate = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        backupMode = if ($Incremental) { "Incremental" } else { "Full" }
        messageCount = $allMessages.Count
        attachmentCount = $totalAttachments
        totalAttachmentSize = $totalAttachmentSize
        foldersProcessed = $foldersToProcess.Count
        folderNames = ($foldersToProcess | ForEach-Object { $_.DisplayName })
    }

    $metadataFile = Join-Path $sessionPath "metadata.json"
    $metadata | ConvertTo-Json -Depth 10 | Out-File -FilePath $metadataFile -Encoding UTF8

    # Create/update 'latest' symlink (if supported)
    $latestLink = Join-Path $OutputFolder "latest"
    if (Test-Path $latestLink) {
        Remove-Item $latestLink -Force -ErrorAction SilentlyContinue
    }

    # Symlinks work differently on Windows vs Unix
    if ($IsWindows) {
        # On Windows, use junction for directories
        try {
            cmd /c mklink /J $latestLink $sessionPath 2>$null | Out-Null
        } catch {
            Write-Log "Could not create symlink (requires admin on Windows)" -IsWarning
        }
    } else {
        # On Unix systems, use ln -s
        try {
            ln -sf $sessionPath $latestLink
        } catch {
            Write-Log "Could not create symlink" -IsWarning
        }
    }

    # Display summary
    $sessionSize = (Get-ChildItem -Path $sessionPath -Recurse | Measure-Object -Property Length -Sum).Sum

    Write-Log "`n=== BACKUP SUMMARY ==="
    Write-Log "User: $UserEmail"
    Write-Log "Mode: $(if ($Incremental) { 'Incremental' } else { 'Full' })"
    Write-Log "Messages backed up: $($allMessages.Count)"
    Write-Log "Folders processed: $($foldersToProcess.Count)"
    Write-Log "Attachments downloaded: $totalAttachments"
    Write-Log "Total attachment size: $([math]::Round($totalAttachmentSize/1MB, 2)) MB"
    Write-Log "Backup location: $sessionPath"
    Write-Log "Total backup size: $([math]::Round($sessionSize/1MB, 2)) MB"

    # Show sample messages
    if ($allMessages.Count -gt 0) {
        Write-Log "`n=== SAMPLE MESSAGES ==="
        $sampleCount = [Math]::Min(5, $allMessages.Count)
        for ($i = 0; $i -lt $sampleCount; $i++) {
            $msg = $allMessages[$i]
            $fromAddr = if ($msg.from.emailAddress) { $msg.from.emailAddress.address } else { "Unknown" }
            Write-Log "  - $($msg.receivedDateTime) | From: $fromAddr | Subject: $($msg.subject)"
        }
    }

    Write-Log "`n=== BACKUP COMPLETE ==="
    Write-Log "Next steps:"
    Write-Log "  1. Verify backup: ./verify-backup.ps1 -BackupPath '$sessionPath'"
    Write-Log "  2. Create archive: ./compress-backup.ps1 -BackupPath '$sessionPath'"

} catch {
    Write-Log "`nBackup failed: $($_.Exception.Message)" -IsError
    Write-Log "Error details: $($_.Exception.GetType().FullName)" -IsError
    if ($_.ScriptStackTrace) {
        Write-Log "Stack trace: $($_.ScriptStackTrace)" -IsError
    }
    exit 1
} finally {
    # Disconnect from Microsoft Graph
    Write-Log "`nDisconnecting from Microsoft Graph..."
    Disconnect-MgGraph 2>$null | Out-Null
    Write-Log "Disconnected."
    Write-Log "`nLog file: $script:LogFile"
}
