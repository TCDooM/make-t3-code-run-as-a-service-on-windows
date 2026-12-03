<p align="center">
  <img src="assets/icon.svg" width="80" height="80" alt="T3 Code Service Icon">
</p>

# Run T3 Code as a Windows Background Service

> Automatically run [T3 Code](https://t3.codes) headless at Windows system boot without requiring user login, with zero desktop app collisions, full OpenCode provider support, and remote access via T3 Connect / LAN.

---

## The Problem

By default, running `t3 service install` on Windows configures a **Scheduled Task** (`schtasks`) with `<LogonTrigger>` and `<LogonType>InteractiveToken</LogonType>`. This means:
1. **Requires Interactive Login**: T3 Code will not start when your computer reboots until someone physically logs into the Windows desktop session.
2. **Desktop Collisions**: Running `t3 serve` concurrently with the desktop app results in `ServerAlreadyRunningError` due to SQLite database locking on `server-owner.sqlite`.
3. **Microsoft Account / PIN Incompatibility**: Windows Service Control Manager (SCM) cannot authenticate using Windows Hello PINs, making service configuration difficult on modern Windows 10/11 machines linked to Microsoft Accounts.
4. **Provider / Tool Isolation**: Running headless under a background service account often fails with `ENOENT` or `Access Denied` because OpenCode, Git credentials, and API keys are locked inside your personal user profile.

---

## The Solution

This repository provides an automated, production-ready solution:
- **True SCM Service via WinSW**: Uses [WinSW](https://github.com/winsw/winsw) (Windows Service Wrapper) to register T3 Code into Windows Service Control Manager (`services.msc`) with `StartType: Automatic` (Delayed). It runs in **Session 0** before any user logs in.
- **Zero Collision Architecture**: Configured with T3 Code's daemon launcher (`__service-launcher`), which gracefully idles when your desktop app is open and immediately takes over when the app closes or the PC boots.
- **Dedicated Service Account (`t3service`)**: Creates an isolated, non-expiring local service account with correct NTFS permissions, bypassing Microsoft Account and PIN authentication issues.
- **Full Provider & OpenCode Parity**: Includes automated sync for OpenCode's SQLite database (`opencode.db`), saved model providers, API keys, Git configs, and SSH keys.

---

## Repository Files

| File | Purpose |
| :--- | :--- |
| **`create-service-user.ps1`** | Creates the local `t3service` account, sets up NTFS permissions, and initializes config |
| **`install.ps1`** | Downloads WinSW (if needed), registers the Windows Service, and starts it |
| **`copy-configs-to-t3service.ps1`** | Syncs OpenCode databases, model caches, provider settings, and git keys to the service account |
| **`uninstall.ps1`** | Stops and completely unregisters the Windows Service |
| **`t3-service.template.xml`** | Generic service definition template for WinSW |
| **`t3-service.xml`** | Active local service configuration (*ignored by Git to prevent password leaks*) |

---

## Quick Start Guide

### Step 1: Create the Dedicated Service User
Open **PowerShell as Administrator** in this directory:
```powershell
.\create-service-user.ps1
```
You will be prompted to enter a password for the new `t3service` account. The script will:
- Create the local account with `PasswordNeverExpires`.
- Grant NTFS Modify permissions on `~/.t3`.
- Generate `t3-service.xml` with your configured credentials.

### Step 2: Install and Start the Service
In the same Administrator PowerShell prompt, run:
```powershell
.\install.ps1
```
This registers `t3code` as a native Windows service and starts it.

### Step 3: Sync Provider Details & OpenCode Database
To give the background service access to all your configured AI providers, models, and credentials:
```powershell
.\copy-configs-to-t3service.ps1
```
This copies:
- OpenCode's SQLite database (`~/.local/share/opencode`)
- Provider configurations and tokens (`~/.config/opencode`)
- Cached model manifests (`~/.cache/opencode`)
- Git and SSH keys (`.gitconfig`, `.ssh`)
- Places `opencode.exe` into `~/.t3/bin` (accessible by the service on PATH)
- Restarts the service cleanly

---

## Verification & Management

- **Check Service Status**:
  ```powershell
  Get-Service t3code
  # or
  .\t3-service.exe status
  ```
- **View Logs**:
  - Wrapper logs: `logs/t3-service.wrapper.log`
  - T3 Code service logs: `logs/boot-service.log`
  - Error logs: `logs/t3-service.err.log`
- **Stop / Restart**:
  ```powershell
  .\t3-service.exe stop
  .\t3-service.exe restart
  ```
- **Uninstall Service**:
  ```powershell
  .\uninstall.ps1
  ```

---

## Connecting Remotely (Mobile / Browser / Web)

Because T3 Code will be running 24/7 without needing you to log in at the PC:
1. Enable **T3 Connect** or **LAN access** from your terminal:
   ```cmd
   t3 up --connect
   # or
   t3 up --lan
   ```
2. You can now reach your T3 Code instance from any browser or the T3 Code mobile app!

---

## Security

- `t3-service.xml` contains the plaintext password of your local service account and is added to `.gitignore`. **Do not commit `t3-service.xml`**.
- The `t3service` account is a standard unprivileged user added only to the local `Users` group.
