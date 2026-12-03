<#
.SYNOPSIS
Creates a local Windows account for the T3 Code service.
.DESCRIPTION
Run in an elevated Windows PowerShell session. This does not configure or restart
any service, modify existing users, grant folder access, or store the password.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateNotNullOrEmpty()]
    [string]$ServiceUserName = 't3service'
)

$ErrorActionPreference = 'Stop'
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script in an Administrator PowerShell window.'
}

if (Get-LocalUser -Name $ServiceUserName -ErrorAction SilentlyContinue) {
    throw "Local user '$ServiceUserName' already exists. No account or password was changed."
}

if ($PSCmdlet.ShouldProcess($ServiceUserName, 'Create local service account')) {
    $password = Read-Host "Password for the new local account $ServiceUserName" -AsSecureString
    if ($password.Length -eq 0) { throw 'An empty password is not allowed.' }
    New-LocalUser -Name $ServiceUserName -Password $password `
        -Description 'T3 Code service account' | Out-Null
    Write-Host "Created local user '$ServiceUserName'. Configure its service logon and folder access as described in README.md."
    Write-Host 'Windows password-expiration policies still apply.'
}
