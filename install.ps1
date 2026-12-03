<#
.SYNOPSIS
Installs the configured WinSW service. Run as Administrator.
.DESCRIPTION
Requires a manually configured t3-service.xml. Never replaces an existing
service. See README.md before using this experimental integration.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script in an Administrator PowerShell window.'
}

$xmlPath = Join-Path $PSScriptRoot 't3-service.xml'
$exePath = Join-Path $PSScriptRoot 't3-service.exe'
if (-not (Test-Path -LiteralPath $xmlPath -PathType Leaf)) {
    throw 't3-service.xml is missing. Follow the configuration steps in README.md.'
}
try { [xml]$config = Get-Content -LiteralPath $xmlPath -Raw -ErrorAction Stop }
catch { throw 't3-service.xml is not valid XML. Check its syntax without sharing its password.' }
if (-not $config.service -or $config.service.id -ne 't3code') { throw 'Expected service ID t3code in t3-service.xml.' }
if (-not $config.service.serviceaccount.user -or -not $config.service.serviceaccount.password) {
    throw 'Configure a dedicated service account and password before installing; do not run as LocalSystem.'
}
$configText = Get-Content -LiteralPath $xmlPath -Raw
if ($configText -match 'YOUR_[A-Z_]+|C:\\path\\to\\this\\project|REPLACE_WITH_YOUR_SERVICE_PASSWORD') {
    throw 'Replace the placeholders in t3-service.xml before installing.'
}
$runtime = [Environment]::ExpandEnvironmentVariables([string]$config.service.executable)
if (-not (Test-Path -LiteralPath $runtime -PathType Leaf)) { throw "T3 runtime not found: $runtime" }
if (Get-Service -Name 't3code' -ErrorAction SilentlyContinue) {
    throw 'Service t3code already exists. No changes made. Stop and uninstall it explicitly before reinstalling.'
}

if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
    $url = 'https://github.com/winsw/winsw/releases/download/v2.14.2/WinSW-x64.exe'
    $expectedHash = '77bc980a0ad882ada588d7682ad4281fcdf4a540e6dd599e35d3a28d1f622448'
    $download = Join-Path $PSScriptRoot 't3-service.download'
    if (Test-Path -LiteralPath $download) { throw "Remove or inspect the existing download file: $download" }
    try {
        Write-Host 'Downloading WinSW v2.14.2 (x64)...'
        Invoke-WebRequest -Uri $url -OutFile $download -UseBasicParsing
        if ((Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash -ne $expectedHash) {
            throw 'WinSW SHA-256 verification failed; the downloaded file was not installed.'
        }
        Move-Item -LiteralPath $download -Destination $exePath -ErrorAction Stop
    } finally {
        if (Test-Path -LiteralPath $download) { Remove-Item -LiteralPath $download -Force }
    }
}

Write-Host 'Installing t3code...'
& $exePath install
if ($LASTEXITCODE -ne 0) { throw "WinSW install failed (exit $LASTEXITCODE). The service was not started." }
Write-Host 'Starting t3code...'
& $exePath start
if ($LASTEXITCODE -ne 0) { throw "WinSW start failed (exit $LASTEXITCODE). Check the wrapper log and Windows Event Viewer." }
$service = Get-Service -Name t3code -ErrorAction Stop
$service.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [TimeSpan]::FromSeconds(30))
Write-Host 'Windows reports the service is running. Verify T3 and each provider separately; see README.md.'
