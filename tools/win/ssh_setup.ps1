# One-time setup of OpenSSH Server for the garnet PC link (run elevated, after
# installing OpenSSH-ARM64-v10.4.0.0.msi). Key-only auth for administrators,
# Firewall limited to the supplied Bluetooth PAN subnet.
# Usage: .\ssh_setup.ps1 -PanSubnet '<BT_BRIDGE_CIDR network address>' -PubKeyFile <your PC's ssh public key>
param([Parameter(Mandatory)][string]$PanSubnet, [Parameter(Mandatory)][string]$PubKeyFile)
$ErrorActionPreference = 'Stop'
$keyFile = $PubKeyFile
$prog = Join-Path $env:ProgramData 'ssh'
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { throw 'sshd service missing: install the MSI first' }

# Start once so sshd generates host keys and default config in ProgramData\ssh
Start-Service sshd
Set-Service sshd -StartupType Automatic

# Admin authorized key (Windows OpenSSH reads this file for Administrators group)
$ak = Join-Path $prog 'administrators_authorized_keys'
Get-Content -Raw $keyFile | Set-Content -Encoding ascii -NoNewline $ak
icacls $ak /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null

# Key-only auth
$cfg = Join-Path $prog 'sshd_config'
$c = Get-Content $cfg | Where-Object { $_ -notmatch '^\s*PasswordAuthentication\b' }
@('PasswordAuthentication no') + $c | Set-Content -Encoding ascii $cfg

# Firewall: only the PAN subnet
Get-NetFirewallRule -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like '*OpenSSH*' } |
    Disable-NetFirewallRule
New-NetFirewallRule -DisplayName 'garnet sshd (BT PAN only)' -Direction Inbound -Protocol TCP `
    -LocalPort 22 -RemoteAddress $PanSubnet -Action Allow -Profile Any | Out-Null

# PowerShell as the default SSH shell
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -Force `
    -Value "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" | Out-Null

Restart-Service sshd
Get-Service sshd | Format-List Name, Status, StartType
Get-NetFirewallRule -DisplayName 'garnet sshd (BT PAN only)' | Get-NetFirewallAddressFilter |
    Select-Object -ExpandProperty RemoteAddress
'Done. User: ' + $env:USERNAME
