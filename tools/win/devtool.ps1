# Runs one tool of C:\garnet-tools on the phone's desktop (not elevated) and leaves its files in -Out. Called by tools/pc/devtool.sh.
param([Parameter(Mandatory)][ValidateSet('cts', 'validate', 'capture', 'hang', 'replay', 'pix', 'frames', 'debug')][string]$Tool, [Parameter(Mandatory)][string]$Out, [string]$Exe, [string]$Arg, [int]$Seconds = 10)
$ErrorActionPreference = 'Stop'; $t = 'C:\garnet-tools'; $t0 = Get-Date; $task = 'garnet-devtool'
if ($Tool -ne 'cts' -and -not (Test-Path -LiteralPath $Exe -PathType Leaf)) { throw "not on the phone: $Exe" }
$dir = if ($Exe) { Split-Path $Exe } else { $Out }; $name = [IO.Path]::GetFileNameWithoutExtension($Exe); $run = "`"$Exe`" $Arg > `"$Out\app.txt`" 2>&1"
$limit = $Seconds; $cmd = @('@echo off', "cd /d `"$dir`"", "set PATH=$t\vc;%PATH%", "set VK_LAYER_PATH=$t\vk")   # vc: Visual C++ libraries, absent in this Windows
switch ($Tool) {
    'cts' { $limit = 900; $cmd += "`"$t\cts\deqp-vk.exe`" --deqp-archive-dir=$t\cts --deqp-caselist-file=$Out\cases.list --deqp-log-images=disable --deqp-log-shader-sources=disable --deqp-watchdog=enable --deqp-log-filename=$Out\cts.qpa > $Out\app.txt 2>&1" }
    'validate' { $layer = 'VkLayer_khronos_validation.dll'; $cmd += 'set VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation', "set VK_LAYER_SETTINGS_PATH=$t\vk\vk_layer_settings.txt", $run }
    'capture' { $layer = 'VkLayer_gfxreconstruct.dll'; $cmd += 'set VK_INSTANCE_LAYERS=VK_LAYER_LUNARG_gfxreconstruct', "set GFXRECON_CAPTURE_FILE=$Out\app.gfxr", 'set GFXRECON_CAPTURE_FILE_TIMESTAMP=false', $run }
    'hang' { $layer = 'VkLayer_crash_diagnostic.dll'   # the layer ignores its CDL_ variables; 1.5 s: before Windows resets the GPU
        Set-Content "$Out\vk_layer_settings.txt" "lunarg_crash_diagnostic.output_path = $Out", 'lunarg_crash_diagnostic.watchdog_timeout_ms = 1500' -Encoding Ascii
        $cmd += 'set VK_INSTANCE_LAYERS=VK_LAYER_LUNARG_crash_diagnostic', "set VK_LAYER_SETTINGS_PATH=$Out\vk_layer_settings.txt", $run }
    'replay' { $limit = 120; $cmd += "`"$t\vk\gfxrecon-replay.exe`" --screenshots $(if ($Arg) { $Arg } else { 1 }) --screenshot-format png --screenshot-dir $Out `"$Exe`" > $Out\app.txt 2>&1" }
    'pix' { $limit = 120; $px = "`"$t\pix\pixtool.exe`""; $cl = if ($Arg) { "--command-line=`"$Arg`"" }
        $cmd += "$px launch `"$Exe`" $cl --setenv=`"PATH=$t\vc;%PATH%`" take-capture --frames=1 save-capture $Out\app.wpix > $Out\app.txt 2>&1", "taskkill /f /im `"$name.exe`" >nul 2>&1", "$px open-capture $Out\app.wpix save-event-list $Out\events.csv save-screenshot $Out\shot.png > $Out\read.txt 2>&1" }   # the program holds app.txt open
    'debug' { $limit = 180; $cmd += "`"$t\dbg\cdb.exe`" -y srv*$t\sym*https://msdl.microsoft.com/download/symbols -g -G -lines -c `".lastevent;.ecxr;kp 30;q`" `"$Exe`" $Arg > $Out\app.txt 2>&1" }
    'frames' { $cmd += $run }
}
$cmd += ">$Out\exit.tmp echo %errorlevel%", "ren $Out\exit.tmp exit.txt"
Set-Content "$Out\run.cmd" $cmd -Encoding Ascii
$who = New-ScheduledTaskPrincipal -UserId (Get-CimInstance Win32_ComputerSystem).UserName -LogonType Interactive -RunLevel Limited
$set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask $task -Principal $who -Settings $set -Force -Action (New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\cmd.exe" -Argument "/d /c $Out\run.cmd") | Out-Null
$k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'; $n = 'AllowDevelopmentWithoutDevLicense'; $old = (Get-ItemProperty $k -EA 0).$n; $loaded = $false
try {
    if ($Tool -eq 'pix') { if (-not (Test-Path $k)) { New-Item $k | Out-Null }; Set-ItemProperty $k $n 1 -Type DWord }   # PIX needs Developer Mode
    if ($Tool -eq 'frames') { $pm = Start-Process "$t\pm\PresentMon.exe" "--session_name $task --process_name $name.exe --process_name dwm.exe --output_file $Out\frames.csv --timed $($Seconds + 2) --terminate_after_timed --no_console_stats" -PassThru -WindowStyle Hidden; Start-Sleep 2 }
    Start-ScheduledTask $task
    while (-not (Test-Path "$Out\exit.txt") -and ((Get-Date) - $t0).TotalSeconds -lt $limit + 3) {
        Start-Sleep -Milliseconds 300
        if ($layer -and -not $loaded) { $loaded = @(Get-Process $name -EA 0 | ForEach-Object { $_.Modules.ModuleName }) -contains $layer }
    }
    if ($pm -and -not $pm.WaitForExit(15000)) { $pm.Kill() }
    if (Test-Path "$Out\exit.txt") { "exit $((Get-Content "$Out\exit.txt").Trim())" } else { "stopped after $limit s" }
    if ($layer) { "layer loaded: $loaded" }
} finally {
    if ($Exe) { Get-Process -EA 0 | Where-Object Path -eq $Exe | ForEach-Object { [void]$_.CloseMainWindow(); if (-not $_.WaitForExit(3000)) { Stop-Process $_ -Force } } }
    Stop-ScheduledTask $task -EA 0; Unregister-ScheduledTask $task -Confirm:$false; Get-Process deqp-vk, cdb, pixtool, gfxrecon-replay -EA 0 | Stop-Process -Force
    if ($Tool -eq 'frames') { cmd /c "logman stop $task -ets >nul 2>&1" }
    if ($Tool -eq 'pix') { if ($null -eq $old) { Remove-ItemProperty $k $n } else { Set-ItemProperty $k $n $old -Type DWord }; Remove-Item "$env:TEMP\pixtool.log", "$env:TEMP\20*.wpix" -EA 0 }
}
"whea $(@(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $t0 } -EA 0).Count) crashes $(@(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000; StartTime = $t0 } -EA 0).Count)"
