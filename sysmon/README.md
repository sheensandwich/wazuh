# Sysmon for Wazuh (Windows)

- `sysmonconfig.xml` is SwiftOnSecurity/sysmon-config (v74, CC BY 4.0, header kept). Local edits are listed below.
- `install-sysmon.ps1` installs Sysmon (Microsoft-signed, verified) or updates the config. Re-run to update.
- `agent-conf-sysmon.xml` is appended to the manager's shared `agent.conf` so Windows agents ship `Microsoft-Windows-Sysmon/Operational`.

Order matters: install Sysmon FIRST, then append the snippet. If the agent loaded the snippet before Sysmon existed it logs `Could not EvtSubscribe() ... (15007)` and never retries; fix with `Restart-Service WazuhSvc` on the Windows host (happened on 2026-12-27).

Deploy: on the Windows host in an elevated PowerShell:
`iwr -useb <raw url of install-sysmon.ps1> -OutFile $env:TEMP\install-sysmon.ps1; powershell -ExecutionPolicy Bypass -File $env:TEMP\install-sysmon.ps1 -ConfigUrl <raw url of sysmonconfig.xml>`
Success prints one line starting `SYSMON_OK`. Then append the snippet on the manager (backup `agent.conf` first, run `verify-agent-conf`) and, if the agent was already running with the snippet, `Restart-Service WazuhSvc`. Log: `%ProgramData%\SysmonSetup\install.log`.

## Local edits to sysmonconfig.xml
(none yet)
