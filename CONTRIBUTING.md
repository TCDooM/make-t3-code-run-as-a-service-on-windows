# Contributing

Thanks for helping improve this experimental Windows integration.

- Describe the problem and your Windows, T3 Code, WinSW, and PowerShell versions in an issue. Redact account names, paths, passwords, tokens, and project data from logs.
- Keep changes focused and document security implications, especially when touching accounts, permissions, databases, or credentials.
- Run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke.ps1` (subject to local policy). These checks do not create users or services; test actual installation, desktop coexistence, boot, and providers separately on a disposable machine.
- Never commit `t3-service.xml`, credentials, private keys, databases, or local logs. Do not include secrets in pull requests or issues.
- Report a possible security vulnerability privately to the repository owner rather than publishing exploit details or credentials in an issue.
