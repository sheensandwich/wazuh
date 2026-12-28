# Install or update Sysmon with the repo config. Idempotent: re-run to update the config.
# Run in an elevated PowerShell:
#   powershell -ExecutionPolicy Bypass -File install-sysmon.ps1 -ConfigUrl <raw url of sysmon/sysmonconfig.xml>
param(
    [string]$ConfigUrl = 'https://raw.githubusercontent.com/sheensandwich/wazuh/main/sysmon/sysmonconfig.xml',
    [string]$WorkDir   = "$env:ProgramData\SysmonSetup"
)
$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Output 'SYSMON_FAIL not elevated: run PowerShell as Administrator'; exit 1 }

New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
Start-Transcript -Path (Join-Path $WorkDir 'install.log') -Append | Out-Null
try {
    $zip = Join-Path $WorkDir 'Sysmon.zip'
    $dir = Join-Path $WorkDir 'bin'
    $cfg = Join-Path $WorkDir 'sysmonconfig.xml'

    Invoke-WebRequest -UseBasicParsing -Uri 'https://download.sysinternals.com/files/Sysmon.zip' -OutFile $zip
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    Expand-Archive -Path $zip -DestinationPath $dir -Force

    $exe = Join-Path $dir 'Sysmon64.exe'
    if (-not [Environment]::Is64BitOperatingSystem) { $exe = Join-Path $dir 'Sysmon.exe' }
    $sig = Get-AuthenticodeSignature $exe
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        throw "Sysmon binary signature not valid/Microsoft: $($sig.Status) $($sig.SignerCertificate.Subject)"
    }

    Invoke-WebRequest -UseBasicParsing -Uri $ConfigUrl -OutFile $cfg
    [xml](Get-Content -Raw $cfg) | Out-Null   # must parse as XML
    $hash = (Get-FileHash -Algorithm SHA256 $cfg).Hash

    $svc = Get-Service -Name 'Sysmon64','Sysmon' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($svc) {
        & $exe -accepteula -c $cfg | Out-Null
        $mode = 'config-updated'
    } else {
        & $exe -accepteula -i $cfg | Out-Null
        $mode = 'installed'
    }
    if ($LASTEXITCODE -ne 0) { throw "Sysmon exited with code $LASTEXITCODE" }

    Start-Sleep -Seconds 5
    $svc = Get-Service -Name 'Sysmon64','Sysmon' -ErrorAction SilentlyContinue | Select-Object -First 1
    $ver = (Get-Item $exe).VersionInfo.FileVersion
    $ev  = @(Get-WinEvent -LogName 'Microsoft-Windows-Sysmon/Operational' -MaxEvents 50 -ErrorAction SilentlyContinue)
    $agent = Get-Service -Name 'WazuhSvc' -ErrorAction SilentlyContinue
    Write-Output ("SYSMON_OK mode={0} version={1} service={2}/{3} config_sha256={4} events_seen={5} wazuh_agent={6}" -f $mode, $ver, $svc.Name, $svc.Status, $hash, $ev.Count, $agent.Status)
} catch {
    Write-Output ("SYSMON_FAIL " + $_.Exception.Message)
    exit 1
} finally {
    Stop-Transcript | Out-Null
}
