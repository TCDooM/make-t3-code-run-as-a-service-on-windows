<#
.SYNOPSIS
Optionally copies selected OpenCode configuration files to a service profile.
.DESCRIPTION
Does not copy credentials, SSH keys, provider databases, session data, or caches.
Configuration files themselves may contain secrets; inspect them before copying.
Existing files are never overwritten. Run as an administrator with access to both
profiles. Use -WhatIf to preview. This does not restart or reconfigure the service.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$SourceProfile,
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetProfile
)

$ErrorActionPreference = 'Stop'
$source = (Resolve-Path -LiteralPath $SourceProfile -ErrorAction Stop).ProviderPath
$target = (Resolve-Path -LiteralPath $TargetProfile -ErrorAction Stop).ProviderPath
if ([string]::Equals($source.TrimEnd('\'), $target.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Source and target profiles must be different.'
}

# An allowlist avoids copying live SQLite databases, locks, tokens and private keys.
$files = @('.config\opencode\opencode.json', '.config\opencode\opencode.jsonc')
$copied = 0
foreach ($relative in $files) {
    $from = Join-Path $source $relative
    $to = Join-Path $target $relative
    if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { continue }
    if (Test-Path -LiteralPath $to) {
        Write-Warning "Skipping existing file: $to"
        continue
    }
    if ($PSCmdlet.ShouldProcess($to, "Copy configuration from $from")) {
        $parent = Split-Path -Parent $to
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        # Fail rather than overwrite if another process creates the destination.
        [System.IO.File]::Copy($from, $to, $false)
        $copied++
    }
}
Write-Host "Copied $copied configuration file(s). Provider authentication must be configured separately."
