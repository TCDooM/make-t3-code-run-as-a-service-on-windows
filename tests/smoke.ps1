# Non-destructive tests: no Windows users, services, credentials, or live T3 data.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = @('create-service-user.ps1', 'copy-configs-to-t3service.ps1', 'install.ps1', 'uninstall.ps1', 'tests\smoke.ps1')
foreach ($relative in $files) {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root $relative), [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) { throw "PowerShell parse failed for $relative`: $($errors[0].Message)" }
}
[xml]$template = Get-Content -LiteralPath (Join-Path $root 't3-service.template.xml') -Raw
if ($template.service.id -ne 't3code') { throw 'Unexpected template service ID.' }
if ($template.service.serviceaccount.password -ne 'REPLACE_WITH_YOUR_SERVICE_PASSWORD') { throw 'Template password must be a placeholder.' }

$temp = Join-Path ([IO.Path]::GetTempPath()) ('t3-service-test-' + [Guid]::NewGuid().ToString('N'))
try {
    $source = Join-Path $temp 'source'
    $target = Join-Path $temp 'target'
    New-Item -ItemType Directory -Path (Join-Path $source '.config\opencode'), $target -Force | Out-Null
    $inputFile = Join-Path $source '.config\opencode\opencode.json'
    $outputFile = Join-Path $target '.config\opencode\opencode.json'
    Set-Content -LiteralPath $inputFile -Value '{"test":true}'
    $copy = Join-Path $root 'copy-configs-to-t3service.ps1'
    & $copy -SourceProfile $source -TargetProfile $target -WhatIf
    if (Test-Path -LiteralPath $outputFile) { throw 'WhatIf unexpectedly copied a file.' }
    & $copy -SourceProfile $source -TargetProfile $target
    if (-not (Test-Path -LiteralPath $outputFile)) { throw 'Configuration file was not copied.' }
    Set-Content -LiteralPath $outputFile -Value 'existing'
    & $copy -SourceProfile $source -TargetProfile $target
    if ((Get-Content -LiteralPath $outputFile -Raw).Trim() -ne 'existing') { throw 'Existing file was overwritten.' }
    try {
        & $copy -SourceProfile $source -TargetProfile $source
        throw 'Copying into the source profile was allowed.'
    } catch {
        if ($_.Exception.Message -notmatch 'must be different') { throw }
    }
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
Write-Host 'Smoke tests passed.'
