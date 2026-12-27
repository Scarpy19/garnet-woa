# Desktop shortcut "Edge WebGPU": separate Edge profile without the rule that only Microsoft-signed DLLs load in the GPU process.
# Less protected than normal Edge: trusted pages only. The normal Edge is not changed. -Remove deletes the shortcut, not the profile.
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
$user = (Get-CimInstance Win32_ComputerSystem).UserName
if (-not $user) { throw 'nobody is logged on at the screen' }
$sid = (New-Object Security.Principal.NTAccount($user)).Translate([Security.Principal.SecurityIdentifier]).Value
$home_ = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid").ProfileImagePath
$key = [Microsoft.Win32.Registry]::Users.OpenSubKey("$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders")
$desktop = $key.GetValue('Desktop', '%USERPROFILE%\Desktop', 'DoNotExpandEnvironmentNames') -replace '%USERPROFILE%', $home_
$lnk = Join-Path $desktop 'Edge WebGPU.lnk'
if ($Remove) { Remove-Item -LiteralPath $lnk; 'shortcut removed'; return }
if (Test-Path -LiteralPath $lnk) { throw 'shortcut exists' }
$edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe" | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'Edge not found' }
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$s.TargetPath = $edge
$s.Arguments = "--user-data-dir=`"$home_\AppData\Local\EdgeWebGPU`" --no-first-run --no-default-browser-check --enable-unsafe-webgpu --allow-third-party-modules https://webgpu.github.io/webgpu-samples/"
$s.Description = 'WebGPU on the Garnet driver. Less protected: trusted pages only.'
$s.Save()
"created $(Test-Path -LiteralPath $lnk)"
