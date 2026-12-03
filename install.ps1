<#
.SYNOPSIS
Installs and starts the T3 Code Windows Service using WinSW.
Must be run in an Administrator PowerShell window.
#>

$ErrorActionPreference = "Stop"

$currentPrincipal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "This script requires Administrator privileges. Please right-click PowerShell and choose 'Run as administrator'."
    exit 1
}

$projectDir = $PSScriptRoot
if (-not $projectDir) {
    $projectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$xmlPath = Join-Path $projectDir "t3-service.xml"
$exePath = Join-Path $projectDir "t3-service.exe"

# Ensure t3-service.exe is present (download if missing)
if (-not (Test-Path $exePath)) {
    Write-Host "WinSW wrapper not found. Downloading WinSW v2.14.2..." -ForegroundColor Cyan
    $winswUrl = "https://github.com/winsw/winsw/releases/download/v2.14.2/WinSW-x64.exe"
    Invoke-WebRequest -Uri $winswUrl -OutFile $exePath -UseBasicParsing
    Write-Host "WinSW downloaded to $exePath." -ForegroundColor Green
}

# Ensure t3-service.xml exists
if (-not (Test-Path $xmlPath)) {
    $templatePath = Join-Path $projectDir "t3-service.template.xml"
    if (Test-Path $templatePath) {
        Write-Warning "t3-service.xml not found. Please run .\create-service-user.ps1 first, or copy t3-service.template.xml to t3-service.xml and configure your credentials."
    } else {
        Write-Error "Could not find $xmlPath"
    }
    exit 1
}

# Stop existing service if running
$status = & $exePath status
if ($status -eq "Started") {
    Write-Host "Stopping existing service..." -ForegroundColor Yellow
    & $exePath stop
}

# Uninstall previous registration if already installed
if ($status -ne "NonExistent") {
    Write-Host "Uninstalling existing service registration..." -ForegroundColor Yellow
    & $exePath uninstall
}

# Install and start
Write-Host "Installing T3 Code Windows Service..." -ForegroundColor Cyan
& $exePath install

Write-Host "Starting T3 Code Windows Service..." -ForegroundColor Cyan
& $exePath start

Write-Host "`nChecking service status:" -ForegroundColor Cyan
& $exePath status

Write-Host "`nService setup complete!" -ForegroundColor Green
