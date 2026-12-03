<#
.SYNOPSIS
Creates a dedicated Windows local user account for running the T3 Code background service,
configures NTFS folder permissions for T3 Code, and updates t3-service.xml.

.DESCRIPTION
Must be run in an Administrator PowerShell window.
You can edit the parameters at the top or run the script interactively.
#>

param(
    # Username for the dedicated service account
    [string]$ServiceUserName = "t3service",

    # Optional: Fill in a password here or leave empty to be prompted interactively
    [string]$PlainPassword = ""
)

$ErrorActionPreference = "Stop"

# 1. Ensure Administrator privileges
$currentPrincipal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "This script requires Administrator privileges. Please right-click PowerShell and select 'Run as administrator'."
    exit 1
}

$projectDir = $PSScriptRoot
if (-not $projectDir) {
    $projectDir = "C:\Users\TCDoo\.t3\projects\make-t3-code-run-as-a-service-on-windows"
}
$t3Home = "C:\Users\TCDoo\.t3"
$xmlPath = Join-Path $projectDir "t3-service.xml"

# 2. Get password if not provided
if ([string]::IsNullOrWhiteSpace($PlainPassword)) {
    Write-Host "Enter a password for the new service user account '$ServiceUserName':" -ForegroundColor Cyan
    $secure = Read-Host -AsSecureString
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    $PlainPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
}

if ([string]::IsNullOrWhiteSpace($PlainPassword)) {
    Write-Error "Password cannot be empty."
    exit 1
}

$securePassword = ConvertTo-SecureString $PlainPassword -AsPlainText -Force

# 3. Create or update the local user
$existingUser = Get-LocalUser -Name $ServiceUserName -ErrorAction SilentlyContinue
if ($null -eq $existingUser) {
    Write-Host "Creating local user '$ServiceUserName'..." -ForegroundColor Cyan
    New-LocalUser -Name $ServiceUserName `
                  -Password $securePassword `
                  -Description "Dedicated service account for T3 Code" `
                  -PasswordNeverExpires `
                  -UserMayNotChangePassword
    Write-Host "User '$ServiceUserName' created successfully." -ForegroundColor Green
} else {
    Write-Host "User '$ServiceUserName' already exists. Updating password..." -ForegroundColor Yellow
    Set-LocalUser -Name $ServiceUserName -Password $securePassword -PasswordNeverExpires $true
    Write-Host "Password updated for '$ServiceUserName'." -ForegroundColor Green
}

# 4. Add to local Users group
try {
    Add-LocalGroupMember -Group "Users" -Member $ServiceUserName -ErrorAction SilentlyContinue
} catch {}

# 5. Grant NTFS permissions on C:\Users\TCDoo\.t3 and traverse access on C:\Users\TCDoo
Write-Host "Granting '$ServiceUserName' permissions on '$t3Home' and traverse access on 'C:\Users\TCDoo'..." -ForegroundColor Cyan
try {
    # Non-propagating (NP) Read+Execute on C:\Users\TCDoo prevents EPERM when tools walk parent dirs/realpath without exposing user subfolders
    & icacls.exe "C:\Users\TCDoo" /grant "${ServiceUserName}:(NP)RX" /Q
    # Grant Modify (M) with Object/Container inherit to allow read/write to runtime, projects, userdata
    & icacls.exe $t3Home /grant "${ServiceUserName}:(OI)(CI)M" /T /C /Q
    Write-Host "Folder permissions granted on $t3Home." -ForegroundColor Green
} catch {
    Write-Warning "Failed to grant folder permissions via icacls: $_"
}

# 6. Update or create t3-service.xml
$templatePath = Join-Path $projectDir "t3-service.template.xml"
if (-not (Test-Path $xmlPath) -and (Test-Path $templatePath)) {
    Write-Host "Creating t3-service.xml from template..." -ForegroundColor Cyan
    Copy-Item $templatePath -Destination $xmlPath -Force
}

if (Test-Path $xmlPath) {
    Write-Host "Updating t3-service.xml with user '$ServiceUserName'..." -ForegroundColor Cyan
    $xmlContent = Get-Content $xmlPath -Raw
    $escapedPassword = [System.Security.SecurityElement]::Escape($PlainPassword)
    
    $xmlContent = [regex]::Replace($xmlContent, "<user>.*?</user>", "<user>$ServiceUserName</user>")
    $xmlContent = [regex]::Replace($xmlContent, "<password>.*?</password>", "<password>$escapedPassword</password>")
    
    Set-Content -Path $xmlPath -Value $xmlContent -Encoding UTF8
    Write-Host "t3-service.xml updated with account and credentials." -ForegroundColor Green
}

Write-Host @"

============================================================
Setup Complete!
Local User:   $ServiceUserName
T3 Home Dir:  $t3Home
XML Config:   $xmlPath

Next Steps:
1. In this Administrator PowerShell window, run:
   .\install.ps1
2. Check status:
   .\t3-service.exe status
============================================================
"@ -ForegroundColor Cyan
