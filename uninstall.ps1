<#
.SYNOPSIS
Stops and unregisters the t3code service using WinSW. Run as Administrator.
This does not delete the service account, profile, data, or configuration.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param()
$ErrorActionPreference = 'Stop'
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script in an Administrator PowerShell window.'
}
$exePath = Join-Path $PSScriptRoot 't3-service.exe'
if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { throw "WinSW wrapper not found: $exePath" }
$service = Get-Service -Name t3code -ErrorAction SilentlyContinue
if (-not $service) { Write-Host 'Service t3code is not installed.'; return }
if ($PSCmdlet.ShouldProcess('t3code', 'Stop and unregister Windows service')) {
    if ($service.Status -ne 'Stopped') {
        & $exePath stop
        if ($LASTEXITCODE -ne 0) { throw "WinSW stop failed (exit $LASTEXITCODE)." }
        $service.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped, [TimeSpan]::FromSeconds(30))
    }
    & $exePath uninstall
    if ($LASTEXITCODE -ne 0) { throw "WinSW uninstall failed (exit $LASTEXITCODE)." }
    Write-Host 'Uninstall requested. Windows may delay removal while another application holds the service open.'
}
