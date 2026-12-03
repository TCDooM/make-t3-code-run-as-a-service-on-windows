<#
.SYNOPSIS
Copies OpenCode database, provider credentials, model caches, git configs, and SSH keys
from C:\Users\TCDoo to C:\Users\t3service so that the T3 Code background service has
full capability parity with your local user session.

.DESCRIPTION
Must be run in an Administrator PowerShell window.
#>

$ErrorActionPreference = "Stop"

# 1. Ensure Administrator privileges
$currentPrincipal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "This script requires Administrator privileges. Please right-click PowerShell and select 'Run as administrator'."
    exit 1
}

$sourceUser = "C:\Users\TCDoo"
$targetUser = "C:\Users\t3service"
$serviceUser = "t3service"
$projectDir = "C:\Users\TCDoo\.t3\projects\make-t3-code-run-as-a-service-on-windows"
$xmlPath = Join-Path $projectDir "t3-service.xml"

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "Syncing configurations and provider credentials to $targetUser" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# 2. Stop t3code service if running so binaries/databases aren't locked during copy
$exePath = Join-Path $projectDir "t3-service.exe"
$svc = Get-Service -Name "t3code" -ErrorAction SilentlyContinue
if ($svc -and $svc.Status -eq "Running") {
    Write-Host "Stopping t3code service before syncing files..." -ForegroundColor Cyan
    if (Test-Path $exePath) {
        & $exePath stop
    } else {
        Stop-Service -Name "t3code" -Force
    }
    Start-Sleep -Seconds 2
}

# 2b. Kill orphaned opencode.exe servers left behind by a previous service run.
#     WinSW stops the service process but not its child OpenCode servers, which then
#     keep the managed-service port (default 28894) busy and block the next start.
Get-CimInstance Win32_Process -Filter "Name='opencode.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.SessionId -eq 0 } |
    ForEach-Object {
        $proc = $_
        $ownerUser = $null
        try { $ownerUser = (Invoke-CimMethod -InputObject $proc -MethodName GetOwner -ErrorAction Stop).User } catch {}
        if (-not $ownerUser -or $ownerUser -eq $serviceUser) {
            Write-Host "Stopping orphaned opencode.exe (PID $($proc.ProcessId), session 0)..." -ForegroundColor Yellow
            Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
        } else {
            Write-Host "Skipping opencode.exe (PID $($proc.ProcessId)) owned by $ownerUser" -ForegroundColor DarkGray
        }
    }
Start-Sleep -Milliseconds 500

# 3. Ensure target root directory exists and is accessible
if (-not (Test-Path $targetUser)) {
    New-Item -ItemType Directory -Path $targetUser -Force | Out-Null
}

# 4. Ensure opencode binary is available in C:\Users\TCDoo\.t3\bin
$t3Bin = "C:\Users\TCDoo\.t3\bin"
$opencodeSrc = "C:\Users\TCDoo\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"
if (Test-Path $opencodeSrc) {
    Write-Host "Ensuring opencode.exe is in $t3Bin..." -ForegroundColor Cyan
    Copy-Item $opencodeSrc -Destination (Join-Path $t3Bin "opencode.exe") -Force
}

# Helper function to robocopy directories cleanly
function Sync-Directory ($src, $dest) {
    if (Test-Path $src) {
        Write-Host "Copying: $src -> $dest" -ForegroundColor Yellow
        if (-not (Test-Path $dest)) {
            New-Item -ItemType Directory -Path $dest -Force | Out-Null
        }
        # Robocopy /E: recursive including empty, /R:1 /W:1: fast retry, /XF: exclude locks and db files (handled atomically below)
        robocopy.exe $src $dest /E /R:1 /W:1 /XF "*.lock" "*.lock-journal" "opencode.db" "opencode.db-shm" "opencode.db-wal" /NFL /NDL /NJH /NJS | Out-Null
        
        # Copy SQLite database + WAL/SHM together as a matched set; remove stale destination WAL/SHM first
        $dbSrc = Join-Path $src "opencode.db"
        if (Test-Path $dbSrc) {
            foreach ($suffix in @("", "-wal", "-shm")) {
                $destFile = Join-Path $dest ("opencode.db" + $suffix)
                if (Test-Path $destFile) {
                    Remove-Item $destFile -Force -ErrorAction SilentlyContinue
                }
                $srcFile = Join-Path $src ("opencode.db" + $suffix)
                if (Test-Path $srcFile) {
                    Copy-Item $srcFile -Destination $destFile -Force
                }
            }
        }
    } else {
        Write-Host "Source directory not found (skipping): $src" -ForegroundColor DarkGray
    }
}

# Helper function to copy individual files
function Sync-File ($src, $dest) {
    if (Test-Path $src) {
        Write-Host "Copying file: $src -> $dest" -ForegroundColor Yellow
        $parent = Split-Path $dest -Parent
        if (-not (Test-Path $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Copy-Item $src -Destination $dest -Force
    }
}

# 4. Copy OpenCode data (database, providers, model configurations, caches)
Sync-Directory (Join-Path $sourceUser ".local\share\opencode") (Join-Path $targetUser ".local\share\opencode")
Sync-Directory (Join-Path $sourceUser ".local\state\opencode") (Join-Path $targetUser ".local\state\opencode")
Sync-Directory (Join-Path $sourceUser ".config\opencode") (Join-Path $targetUser ".config\opencode")
Sync-Directory (Join-Path $sourceUser ".cache\opencode") (Join-Path $targetUser ".cache\opencode")

# 5. Copy developer profiles (Git credentials, SSH keys)
Sync-File (Join-Path $sourceUser ".gitconfig") (Join-Path $targetUser ".gitconfig")
Sync-Directory (Join-Path $sourceUser ".ssh") (Join-Path $targetUser ".ssh")
Sync-File (Join-Path $sourceUser ".npmrc") (Join-Path $targetUser ".npmrc")

# 6. Sync provider API keys into the service account's user environment.
#    The service runs as t3service and inherits that account's HKCU\Environment,
#    so writing the keys there gives headless sessions the same LLM providers as
#    your desktop session. Keeping them out of t3-service.xml avoids committing secrets.
$providerKeyNames = @(
    "OPENROUTER_API_KEY",
    "GEMINI_API_KEY",
    "GROQ_API_KEY",
    "ANTHROPIC_API_KEY",
    "OPENAI_API_KEY",
    "XAI_API_KEY",
    "DEEPSEEK_API_KEY"
)

$providerKeys = [ordered]@{}
foreach ($name in $providerKeyNames) {
    $val = [Environment]::GetEnvironmentVariable($name, "User")
    if (-not $val) { $val = [Environment]::GetEnvironmentVariable($name, "Machine") }
    if (-not $val) { $val = [Environment]::GetEnvironmentVariable($name, "Process") }
    if ($val) { $providerKeys[$name] = $val }
}

if ($providerKeys.Count -eq 0) {
    Write-Host "No provider API keys found in your environment; skipping provider key sync." -ForegroundColor DarkGray
} else {
    $serviceSid = (New-Object System.Security.Principal.NTAccount($serviceUser)).Translate(
        [System.Security.Principal.SecurityIdentifier]).Value
    $hiveKey = "HKU\$serviceSid"
    $envKeyPath = "Registry::HKEY_USERS\$serviceSid\Environment"
    $ntUserDat = Join-Path $targetUser "NTUSER.DAT"
    $loadedHive = $false

    try {
        # The hive is unloaded when the service account is not logged in; load it to write.
        if (-not (Test-Path -Path $envKeyPath -ErrorAction SilentlyContinue)) {
            if (Test-Path -Path "Registry::HKEY_USERS\$serviceSid" -ErrorAction SilentlyContinue) {
                # Hive is mounted but the Environment key is missing; create it in place.
                New-Item -Path $envKeyPath -Force | Out-Null
            } else {
                Write-Host "Loading $serviceUser registry hive to write provider keys..." -ForegroundColor Cyan
                & reg.exe load $hiveKey $ntUserDat | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    throw "reg.exe load $hiveKey failed (exit $LASTEXITCODE). Is the $serviceUser profile present at $ntUserDat?"
                }
                $loadedHive = $true
            }
        }

        foreach ($name in $providerKeys.Keys) {
            New-ItemProperty -Path $envKeyPath -Name $name -Value $providerKeys[$name] -PropertyType String -Force | Out-Null
            Write-Host "Synced provider key: $name -> $serviceUser user environment" -ForegroundColor Yellow
        }
    } finally {
        if ($loadedHive) {
            # Give the registry a moment to release handles before unloading.
            Start-Sleep -Milliseconds 500
            [gc]::Collect()
            [gc]::WaitForPendingFinalizers()
            for ($attempt = 0; $attempt -lt 5; $attempt++) {
                & reg.exe unload $hiveKey 2>$null | Out-Null
                if ($LASTEXITCODE -eq 0) { break }
                Start-Sleep -Milliseconds 400
            }
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Could not unload $hiveKey; it may stay mounted until the next reboot."
            }
        }
    }
}

# Ensure Git trusts repositories owned by TCDoo when running as t3service
$targetGitConfig = Join-Path $targetUser ".gitconfig"
$safeDirOutput = & git config --file $targetGitConfig --get-all safe.directory 2>$null
if (-not ($safeDirOutput -contains "*")) {
    Write-Host "Adding safe.directory = * to $targetGitConfig..." -ForegroundColor Cyan
    & git config --file $targetGitConfig --add safe.directory "*"
}

# 7. Set NTFS permissions for t3service on copied paths and traverse access on C:\Users\TCDoo
Write-Host "Configuring NTFS permissions for t3service..." -ForegroundColor Cyan
# Non-propagating (NP) Read+Execute on C:\Users\TCDoo prevents EPERM when tools call realpath/chdir on parent dirs
& icacls.exe $sourceUser /grant "t3service:(NP)RX" /Q | Out-Null
# Grant permissions only on copied folders/files (avoids legacy AppData\Local\Application Data junction)
foreach ($relPath in @(".local", ".config", ".cache", ".ssh", ".gitconfig", ".npmrc")) {
    $fullTarget = Join-Path $targetUser $relPath
    if (Test-Path $fullTarget) {
        if (Test-Path $fullTarget -PathType Container) {
            & icacls.exe $fullTarget /grant "t3service:(OI)(CI)F" /T /L /C /Q | Out-Null
        } else {
            & icacls.exe $fullTarget /grant "t3service:F" /Q | Out-Null
        }
    }
}

# 7. Update t3-service.xml to point USERPROFILE to C:\Users\t3service
if (Test-Path $xmlPath) {
    Write-Host "Updating t3-service.xml environment variables..." -ForegroundColor Cyan
    $xmlContent = Get-Content $xmlPath -Raw
    
    $xmlContent = $xmlContent -replace '<env name="USERPROFILE" value=".*?" />', '<env name="USERPROFILE" value="C:\Users\t3service" />'
    $xmlContent = $xmlContent -replace '<env name="HOMEPATH" value=".*?" />', '<env name="HOMEPATH" value="\Users\t3service" />'
    $xmlContent = $xmlContent -replace '<env name="LOCALAPPDATA" value=".*?" />', '<env name="LOCALAPPDATA" value="C:\Users\t3service\AppData\Local" />'
    $xmlContent = $xmlContent -replace '<env name="APPDATA" value=".*?" />', '<env name="APPDATA" value="C:\Users\t3service\AppData\Roaming" />'
    
    Set-Content -Path $xmlPath -Value $xmlContent -Encoding UTF8
    Write-Host "Updated t3-service.xml environment variables to C:\Users\t3service." -ForegroundColor Green
}

# 8. Restart the service if installed
Write-Host "Restarting t3code Windows service..." -ForegroundColor Cyan
$exePath = Join-Path $projectDir "t3-service.exe"
if (Test-Path $exePath) {
    $svc = Get-Service -Name "t3code" -ErrorAction SilentlyContinue
    if ($svc) {
        if ($svc.Status -eq "Running") {
            & $exePath stop
            Start-Sleep -Seconds 2
        }
        & $exePath start
        Start-Sleep -Seconds 2
        $svcStatus = (Get-Service -Name "t3code").Status
        Write-Host "Service status: $svcStatus" -ForegroundColor Green
    }
}

Write-Host @"

============================================================
Sync Complete!
All OpenCode databases, model caches, provider details, and git
configs have been copied to C:\Users\t3service.
============================================================
"@ -ForegroundColor Green
