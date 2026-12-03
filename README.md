<img src="assets/icon.svg" width="64" height="64" alt="">

# T3 Code as a Windows service

An **experimental, community-maintained** way to start [T3 Code](https://t3.codes) at Windows boot, before anyone signs in. It uses [WinSW](https://github.com/winsw/winsw) to run T3's headless service launcher under a dedicated Windows account. This project is not affiliated with T3 Code or WinSW.

> **Not production-ready.** This integration depends on T3's undocumented `__service-launcher` and internal runtime files. It has been tried with T3 `0.1.13` on one Windows machine; other versions, fresh installs, boot behavior, providers, and upgrades require testing. Back up your T3 data before experimenting.

## Before you start

- 64-bit Windows, Windows PowerShell 5.1 or later, and administrator access.
- An installed T3 Code CLI with a working T3 home. Find its location before proceeding; do not create a second copy of its live database.
- A dedicated local service account with a password, or another appropriate Windows account with **Log on as a service**. A Windows Hello PIN is not a service password. Domain policy may override local settings.
- The service account needs access to the T3 home, workspaces, provider binaries, and any required credentials. Access to a T3 home can expose your projects, conversations, and secrets.
- The service wrapper and its configuration must be in a stable directory that the service account can read. Do not move or delete the directory after installation.

On the Windows version tested, `t3 service install` uses an interactive-user scheduled task and requires sign-in. Check `t3 service --help` for your installed version; this workaround may not be needed in future releases.

## Setup

1. **Back up your T3 home** using a consistent, offline backup. Avoid copying an active SQLite database, WAL, or lock files.
2. Optionally create a dedicated account in an **Administrator PowerShell** window:
   ```powershell
   .\create-service-user.ps1 -ServiceUserName t3service
   ```
   The script prompts for a password and refuses to modify an existing account. It does not create a profile, configure service logon, or grant access to any files. Create or initialize the Windows profile as appropriate for your system.
3. Make sure the T3 home contains `runtime\service-state.json` and the pinned `runtime\versions\<version>\t3.exe` it refers to. In the tested version, T3's `t3 service install` initialized these files; `t3 service uninstall` removed the scheduled task while leaving the runtime. These commands may stop agent turns or change an existing service, so check `t3 service status` and back up first. Do not delete ownership locks to force startup. This repository does not automate this version-dependent step.
4. Grant the service account only the access it needs to the T3 home, project paths, the runtime executable, the wrapper directory, and `logs`. T3 must be able to modify its own data. Use folder Security properties or `icacls`, and verify effective permissions as the service account. Protected ACLs and files outside the T3 home may need separate treatment.
5. Copy `t3-service.template.xml` to `t3-service.xml`, create a `logs` directory beside it, and edit **every** `YOUR_...` placeholder:
   ```powershell
   Copy-Item .\t3-service.template.xml .\t3-service.xml
   New-Item -ItemType Directory -Path .\logs -Force
   ```
   `YOUR_T3_RUNTIME_EXE` is the pinned `t3.exe` from step 3, `YOUR_T3_HOME` is the T3 home itself, and `YOUR_SERVICE_PROFILE` is the initialized account profile. Set `YOUR_PROVIDER_BIN` to a directory the account can execute, or remove that entry from `PATH`. Set the account name and password in `serviceaccount`. XML-escape special characters such as `&` and `<` in values.

   **The XML password is plaintext.** Restrict access to the file and backups to trusted administrators and the service account as needed. `t3-service.xml` is Git-ignored, but that does not encrypt it or protect it from other local users, backups, or forced Git adds. Never put credentials in an issue or commit. WinSW's `allowservicelogon` asks Windows to grant the service-logon right.
6. In the same elevated shell:
   ```powershell
   .\install.ps1
   ```
   The installer refuses to replace an existing `t3code` Windows service, validates placeholders, and downloads WinSW 2.14.2 x64 with SHA-256 verification if the wrapper is missing. An existing wrapper is not reverified. A successful SCM start does **not** prove that the backend or providers are ready.

## Providers and credentials

Provider CLIs, PATH entries, account credentials, and Windows credential stores are separate from T3's shared home. Configure and authenticate each provider for the service account using that provider's supported method. Windows user-bound credentials and DPAPI-protected files may not work when copied. GUI-dependent tools may not work in Windows Session 0.

The optional `copy-configs-to-t3service.ps1` copies only OpenCode `opencode.json` / `opencode.jsonc` files if present; it **does not** copy databases, credentials, SSH keys, Git configuration, or API keys. Inspect the files first: even configuration files may contain secrets. It does not overwrite existing files, modify ACLs, or restart the service:

```powershell
.\copy-configs-to-t3service.ps1 -SourceProfile 'C:\Users\YourUser' -TargetProfile 'C:\Users\t3service' -WhatIf
# Repeat without -WhatIf after reviewing the preview.
```

Install or expose the required provider binaries separately and test each one from the service environment. Git repositories owned by another account may need individual `safe.directory` entries; avoid the global `*` wildcard.

## Verify and troubleshoot

```powershell
Get-Service t3code
Get-Content .\logs\t3-service.wrapper.log -Tail 50
Get-Content .\logs\boot-service.log -Tail 50
```

- A **Running** service may just be an idle launcher. When the desktop server already owns the same home, the tested launcher logs `Another T3 Code server owns this T3 home` and waits. The reverse case—opening the desktop while the service owns the home—may require stopping the service or pairing separately; do not assume automatic handoff in both directions.
- To verify no-login startup, close the desktop, reboot, leave Windows at the sign-in screen, and connect remotely from another device. Confirm the backend and each provider work. Service status alone is insufficient.
- Configure remote access using T3's documented tools and check their current help first. In particular, `t3 up` may install or restart T3's own background task and interrupt active work. LAN exposure increases risk; use authentication and a trusted network.
- If an install reports the service is marked for deletion, close Services (`services.msc`) and other programs holding service handles, then retry after Windows removes it.
- If the service fails, inspect the wrapper log and Windows Event Viewer. Remove secrets and personal paths before sharing logs. A missing provider usually means its executable, permissions, or authentication is unavailable to the service account.
- T3 updates may change the internal launcher protocol, pinned runtime path, or remove old binaries. Review the config and retest after updates.

To stop and unregister this WinSW service, run `.\uninstall.ps1` as administrator. It does not delete the user account, data, credentials, or configuration.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke.ps1` for non-destructive checks, subject to local policy. Service installation, account creation, real provider access, and reboot behavior are **not** covered by the smoke tests. Never commit real service XML, logs, tokens, or SSH keys.

## License

This project is licensed under the [MIT License](LICENSE). WinSW and T3 Code are separate projects with their own licenses.
