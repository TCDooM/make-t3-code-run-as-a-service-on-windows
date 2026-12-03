<#
.SYNOPSIS
Stops and uninstalls the T3 Code Windows Service.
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
$exePath = Join-Path $projectDir "t3-service.exe"

if (-not (Test-Path $exePath)) {
    Write-Error "Could not find $exePath"
    exit 1
}

Write-Host "Stopping T3 Code Service..." -ForegroundColor Yellow
& $exePath stop

Write-Host "Uninstalling T3 Code Service..." -ForegroundColor Yellow
& $exePath uninstall

Write-Host "Service uninstalled successfully." -ForegroundColor Green
