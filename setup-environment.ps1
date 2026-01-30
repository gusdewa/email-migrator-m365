# Setup Environment Script
# Installs prerequisites and validates setup for M365 email backup solution

param(
    [Parameter(Mandatory=$false)]
    [string]$LogFile = "./logs/setup-$(Get-Date -Format 'yyyy-MM-dd_HHmmss').log"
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

    # Ensure log directory exists
    $logDir = Split-Path -Parent $LogFile
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    Add-Content -Path $LogFile -Value $LogEntry
}

try {
    Write-Log "=== M365 Email Backup Environment Setup ==="
    Write-Log "Starting environment validation and setup..."

    # 1. Check PowerShell version
    Write-Log "`n[1/6] Checking PowerShell version..."
    $psVersion = $PSVersionTable.PSVersion
    Write-Log "PowerShell version: $psVersion"

    if ($psVersion.Major -lt 7) {
        Write-Log "PowerShell 7+ is required. Current version: $psVersion" -IsError
        Write-Log "Please install PowerShell 7+ from: https://github.com/PowerShell/PowerShell/releases" -IsError
        exit 1
    }
    Write-Log "PowerShell version check passed ✓"

    # 2. Check and install Microsoft Graph modules
    Write-Log "`n[2/6] Checking Microsoft Graph PowerShell modules..."

    $requiredModules = @(
        'Microsoft.Graph.Authentication',
        'Microsoft.Graph.Mail',
        'Microsoft.Graph.Users'
    )

    foreach ($module in $requiredModules) {
        Write-Log "Checking for $module..."
        if (-not (Get-Module -ListAvailable -Name $module)) {
            Write-Log "Installing $module..."
            try {
                Install-Module -Name $module -Scope CurrentUser -Force -AllowClobber -Repository PSGallery
                Write-Log "$module installed successfully ✓"
            } catch {
                Write-Log "Failed to install ${module}: $($_.Exception.Message)" -IsError
                throw
            }
        } else {
            Write-Log "$module already installed ✓"
        }
    }

    # 3. Check for 7z installation
    Write-Log "`n[3/6] Checking for 7-Zip installation..."
    $7zPaths = @(
        "C:\Program Files\7-Zip\7z.exe",
        "C:\Program Files (x86)\7-Zip\7z.exe",
        "/usr/local/bin/7z",
        "/opt/homebrew/bin/7z"
    )

    $7zFound = $false
    foreach ($path in $7zPaths) {
        if (Test-Path $path) {
            Write-Log "7-Zip found at: $path ✓"
            $7zFound = $true
            break
        }
    }

    if (-not $7zFound) {
        # Try to find in PATH
        $7zCommand = Get-Command 7z -ErrorAction SilentlyContinue
        if ($7zCommand) {
            Write-Log "7-Zip found in PATH: $($7zCommand.Source) ✓"
            $7zFound = $true
        }
    }

    if (-not $7zFound) {
        Write-Log "7-Zip not found. Attempting to install..." -IsWarning

        if ($IsMacOS) {
            Write-Log "Attempting to install via Homebrew..."
            try {
                brew install p7zip
                Write-Log "7-Zip installed successfully ✓"
            } catch {
                Write-Log "Failed to install 7-Zip via Homebrew. Please install manually:" -IsWarning
                Write-Log "  brew install p7zip" -IsWarning
            }
        } elseif ($IsWindows) {
            Write-Log "Please install 7-Zip manually from: https://www.7-zip.org/" -IsWarning
            Write-Log "Or use: winget install 7zip.7zip" -IsWarning
        } elseif ($IsLinux) {
            Write-Log "Please install p7zip using your package manager:" -IsWarning
            Write-Log "  Ubuntu/Debian: sudo apt-get install p7zip-full" -IsWarning
            Write-Log "  RHEL/CentOS: sudo yum install p7zip" -IsWarning
        }
    }

    # 4. Create directory structure
    Write-Log "`n[4/6] Creating directory structure..."
    $directories = @(
        "./data",
        "./data/archives",
        "./logs"
    )

    foreach ($dir in $directories) {
        if (-not (Test-Path $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Write-Log "Created: $dir ✓"
        } else {
            Write-Log "Already exists: $dir ✓"
        }
    }

    # Create .gitkeep files
    $gitkeepFiles = @("./data/.gitkeep", "./logs/.gitkeep")
    foreach ($file in $gitkeepFiles) {
        if (-not (Test-Path $file)) {
            New-Item -ItemType File -Path $file -Force | Out-Null
        }
    }

    # 5. Validate Graph API connectivity
    Write-Log "`n[5/6] Validating Microsoft Graph connectivity..."
    Write-Log "Attempting to connect to Microsoft Graph..."
    Write-Log "You will be prompted to sign in with your Microsoft account."

    try {
        Import-Module Microsoft.Graph.Authentication
        $scopes = @("Mail.Read", "Mail.ReadBasic", "MailboxSettings.Read")
        Connect-MgGraph -Scopes $scopes -NoWelcome

        $context = Get-MgContext
        Write-Log "Successfully connected to Microsoft Graph ✓"
        Write-Log "Tenant ID: $($context.TenantId)"
        Write-Log "Account: $($context.Account)"

        Disconnect-MgGraph 2>$null | Out-Null
        Write-Log "Disconnected from Microsoft Graph ✓"
    } catch {
        Write-Log "Failed to connect to Microsoft Graph: $($_.Exception.Message)" -IsError
        Write-Log "Please ensure you have internet connectivity and valid credentials." -IsError
        throw
    }

    # 6. Test permissions
    Write-Log "`n[6/6] Testing file system permissions..."
    $testFile = "./data/permission-test.tmp"
    try {
        "test" | Out-File -FilePath $testFile -Force
        Remove-Item $testFile -Force
        Write-Log "File system permissions check passed ✓"
    } catch {
        Write-Log "Failed to write to data directory: $($_.Exception.Message)" -IsError
        throw
    }

    # Summary
    Write-Log "`n=== SETUP SUMMARY ==="
    Write-Log "✓ PowerShell version: $psVersion"
    Write-Log "✓ Microsoft Graph modules installed"
    Write-Log "✓ 7-Zip available: $7zFound"
    Write-Log "✓ Directory structure created"
    Write-Log "✓ Microsoft Graph connectivity verified"
    Write-Log "✓ File system permissions validated"
    Write-Log "`n=== SETUP COMPLETE ==="
    Write-Log "Environment is ready for email backup operations."
    Write-Log "Next steps:"
    Write-Log "  1. Review config.json and adjust settings as needed"
    Write-Log "  2. Run ./backup-email.ps1 to start backing up emails"
    Write-Log "  3. Check logs in ./logs/ for detailed information"

} catch {
    Write-Log "`nSetup failed: $($_.Exception.Message)" -IsError
    Write-Log "Error details: $($_.Exception.GetType().FullName)" -IsError
    if ($_.ScriptStackTrace) {
        Write-Log "Stack trace: $($_.ScriptStackTrace)" -IsError
    }
    exit 1
}
