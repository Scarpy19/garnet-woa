[CmdletBinding(SupportsShouldProcess=$true)]
param([switch]$Rollback)
$ErrorActionPreference = 'Stop'
$name = 'GarnetGlinkBootFix'
$state = 'C:\drivers\garnet-glink-switch\bootfix-enabled.txt'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run elevated.'
}
$task = Get-ScheduledTask -TaskName $name -ErrorAction Stop
if ($Rollback) {
    if (-not (Test-Path -LiteralPath $state)) { throw 'Saved task state missing.' }
    $enabled = (Get-Content -LiteralPath $state -Raw).Trim()
    if ($enabled -notin @('True','False')) { throw 'Invalid saved task state.' }
    if ($PSCmdlet.ShouldProcess($name, 'Restore saved enabled state')) {
        if ($enabled -eq 'True') { Enable-ScheduledTask -TaskName $name | Out-Null }
        else { Disable-ScheduledTask -TaskName $name | Out-Null }
    }
} else {
    if (Test-Path -LiteralPath $state) { throw 'Task state already saved; rollback before repeating.' }
    if ($PSCmdlet.ShouldProcess($name, 'Save state and disable')) {
        New-Item -ItemType Directory -Force -Path (Split-Path $state) | Out-Null
        [string]$task.Settings.Enabled | Set-Content -LiteralPath $state -NoNewline
        Disable-ScheduledTask -TaskName $name | Out-Null
    }
}
