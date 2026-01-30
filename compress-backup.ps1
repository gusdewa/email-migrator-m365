# Compress Backup Script
# Creates compressed archive of email backup with integrity verification

param(
    [Parameter(Mandatory=$true)]
    [string]$BackupPath,

    [Parameter(Mandatory=$false)]
    [string]$OutputPath = "./data/archives",

    [Parameter(Mandatory=$false)]
    [int]$CompressionLevel = 9,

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

# Helper function to find 7z executable
function Find-7zExecutable {
    $possiblePaths = @(
        "7z",  # In PATH
        "C:\Program Files\7-Zip\7z.exe",
        "C:\Program Files (x86)\7-Zip\7z.exe",
        "/usr/local/bin/7z",
        "/opt/homebrew/bin/7z",
        "/usr/bin/7z"
    )

    foreach ($path in $possiblePaths) {
        try {
            $cmd = Get-Command $path -ErrorAction SilentlyContinue
            if ($cmd) {
                return $cmd.Source
            }
        } catch {
            continue
        }
    }

    return $null
}

try {
    # Setup logging
    $timestamp = Get-Date -Format "yyyy-MM-dd_HHmmss"
    if ([string]::IsNullOrEmpty($LogFile)) {
        $script:LogFile = "./logs/compress-$timestamp.log"
    } else {
        $script:LogFile = $LogFile
    }

    # Ensure log directory exists
    $logDir = Split-Path -Parent $script:LogFile
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    Write-Log "=== Backup Compression Script ==="
    Write-Log "Compressing backup from: $BackupPath"

    # Check if backup path exists
    if (-not (Test-Path $BackupPath)) {
        Write-Log "Backup path does not exist: $BackupPath" -IsError
        exit 1
    }

    # Find 7z executable
    Write-Log "`nLocating 7-Zip executable..."
    $7zExe = Find-7zExecutable

    if (-not $7zExe) {
        Write-Log "7-Zip not found. Please install 7-Zip first." -IsError
        if ($IsMacOS) {
            Write-Log "Install with: brew install p7zip" -IsError
        } elseif ($IsWindows) {
            Write-Log "Download from: https://www.7-zip.org/" -IsError
            Write-Log "Or install with: winget install 7zip.7zip" -IsError
        } elseif ($IsLinux) {
            Write-Log "Install with: sudo apt-get install p7zip-full" -IsError
        }
        exit 1
    }

    Write-Log "7-Zip found at: $7zExe ✓"

    # Create output directory if needed
    if (-not (Test-Path $OutputPath)) {
        Write-Log "Creating output directory: $OutputPath"
        New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
    }

    # Load metadata to get user email
    $metadataPath = Join-Path $BackupPath "metadata.json"
    $userEmail = "backup"
    if (Test-Path $metadataPath) {
        try {
            $metadata = Get-Content $metadataPath | ConvertFrom-Json
            if ($metadata.userEmail) {
                $userEmail = $metadata.userEmail.Split('@')[0]
            }
        } catch {
            Write-Log "Could not read metadata, using default archive name" -IsWarning
        }
    }

    # Generate archive name
    $archiveName = "${userEmail}_backup_$timestamp.7z"
    $archivePath = Join-Path $OutputPath $archiveName

    Write-Log "`nArchive name: $archiveName"
    Write-Log "Output path: $archivePath"
    Write-Log "Compression level: $CompressionLevel"

    # Get original size
    $originalSize = (Get-ChildItem -Path $BackupPath -Recurse -File | Measure-Object -Property Length -Sum).Sum
    Write-Log "Original size: $([math]::Round($originalSize/1MB, 2)) MB"

    # Create archive
    Write-Log "`nCreating 7z archive..."
    Write-Log "This may take several minutes depending on backup size..."

    $7zArgs = @(
        "a",  # Add to archive
        "-t7z",  # 7z format
        "-mx=$CompressionLevel",  # Compression level
        "-mmt=on",  # Multi-threading
        $archivePath,
        $BackupPath
    )

    Write-Log "Running: & `"$7zExe`" $($7zArgs -join ' ')"

    $startTime = Get-Date
    $process = Start-Process -FilePath $7zExe -ArgumentList $7zArgs -Wait -NoNewWindow -PassThru

    if ($process.ExitCode -ne 0) {
        Write-Log "7z compression failed with exit code: $($process.ExitCode)" -IsError
        exit 1
    }

    $endTime = Get-Date
    $duration = $endTime - $startTime

    Write-Log "Compression completed in $([math]::Round($duration.TotalSeconds, 2)) seconds ✓"

    # Get compressed size
    $compressedSize = (Get-Item $archivePath).Length
    $compressionRatio = (1 - ($compressedSize / $originalSize)) * 100

    Write-Log "Compressed size: $([math]::Round($compressedSize/1MB, 2)) MB"
    Write-Log "Compression ratio: $([math]::Round($compressionRatio, 2))%"
    Write-Log "Space saved: $([math]::Round(($originalSize - $compressedSize)/1MB, 2)) MB"

    # Verify archive integrity
    Write-Log "`nVerifying archive integrity..."
    $testArgs = @("t", $archivePath)

    $testProcess = Start-Process -FilePath $7zExe -ArgumentList $testArgs -Wait -NoNewWindow -PassThru

    if ($testProcess.ExitCode -ne 0) {
        Write-Log "Archive integrity test FAILED" -IsError
        Write-Log "The archive may be corrupted. Please re-run compression." -IsError
        exit 1
    }

    Write-Log "Archive integrity verified ✓"

    # Generate checksum
    Write-Log "`nGenerating SHA256 checksum..."
    $hash = Get-FileHash -Path $archivePath -Algorithm SHA256
    $checksumFile = "$archivePath.sha256"

    $checksumContent = @"
$($hash.Hash)  $archiveName

# Verify with:
# Get-FileHash -Path '$archiveName' -Algorithm SHA256
"@

    $checksumContent | Out-File -FilePath $checksumFile -Encoding UTF8

    Write-Log "Checksum saved to: $checksumFile"
    Write-Log "SHA256: $($hash.Hash)"

    # Summary
    Write-Log "`n=== COMPRESSION SUMMARY ==="
    Write-Log "Archive: $archivePath"
    Write-Log "Original size: $([math]::Round($originalSize/1MB, 2)) MB"
    Write-Log "Compressed size: $([math]::Round($compressedSize/1MB, 2)) MB"
    Write-Log "Compression ratio: $([math]::Round($compressionRatio, 2))%"
    Write-Log "Compression time: $([math]::Round($duration.TotalSeconds, 2)) seconds"
    Write-Log "Integrity: Verified ✓"
    Write-Log "Checksum: $checksumFile"

    Write-Log "`n=== COMPRESSION COMPLETE ==="
    Write-Log "Archive is ready for storage or transfer."
    Write-Log "`nTo extract:"
    Write-Log "  7z x '$archivePath'"
    Write-Log "`nTo verify checksum:"
    Write-Log "  Get-FileHash -Path '$archivePath' -Algorithm SHA256"

    Write-Log "`nLog file: $script:LogFile"

} catch {
    Write-Log "`nCompression failed: $($_.Exception.Message)" -IsError
    Write-Log "Error details: $($_.Exception.GetType().FullName)" -IsError
    if ($_.ScriptStackTrace) {
        Write-Log "Stack trace: $($_.ScriptStackTrace)" -IsError
    }
    exit 1
}
