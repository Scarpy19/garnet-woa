$ErrorActionPreference = 'Stop'
foreach ($guid in @('{E2EB84C1-4068-4994-A48F-F3AC0D38DC29}', '{107A41BF-EB76-4FB8-A567-E7EF56968BBE}', '{F9D15453-8335-434C-AA72-FCD925F135F3}', '{AE865C08-4A07-404D-BE51-D9A0465E23E5}', '{B726CD96-88C9-4562-AF45-45DD2B96E32E}')) {
    Write-Output "INTERFACE $guid"
    $path = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceClasses\$guid"
    if (Test-Path $path) {
        Get-ChildItem $path -Recurse | ForEach-Object {
            Write-Output $_.Name
            Get-ItemProperty $_.PSPath | Format-List
        }
    } else { Write-Output 'ABSENT' }
}
$pil = Get-PnpDevice -PresentOnly | Where-Object InstanceId -match '^ACPI\\QCOM04DF\\'
$pil | Format-List Status,FriendlyName,InstanceId
foreach ($device in $pil) {
    Get-PnpDeviceProperty -InstanceId $device.InstanceId |
        Where-Object KeyName -match 'DriverInfPath|Service|Problem|DriverVersion' |
        Format-Table KeyName,Data -AutoSize
    $hardware = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($device.InstanceId)\Device Parameters"
    if (Test-Path $hardware) {
        Get-ItemProperty $hardware | Format-List
        Get-ChildItem $hardware -Recurse | ForEach-Object {
            Write-Output $_.Name
            Get-ItemProperty $_.PSPath | Format-List
        }
    }
}
Write-Output 'PIL SERVICE'
Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Services\qcPILC | Format-List
Write-Output 'TRACE SESSIONS'
logman query -ets
Write-Output 'PIL TRACE FILES'
Get-ChildItem C:\Windows\System32\LogFiles\WMI -Filter '*PIL*' -ErrorAction SilentlyContinue |
    Select-Object Name,Length,LastWriteTime
Write-Output 'TREE DEVICES / DRIVERS'
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'QCOM04DE|QCOM0876' -or $_.FriendlyName -match 'TrEE|Trusted Execution' } |
    Format-List Status,FriendlyName,InstanceId
Get-CimInstance Win32_SystemDriver | Where-Object Name -match 'tree|qsee|scm' |
    Format-Table Name,State,PathName -AutoSize
