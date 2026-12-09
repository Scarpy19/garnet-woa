$ErrorActionPreference = 'Stop'
Get-CimInstance Win32_OperatingSystem | Select-Object LastBootUpTime
Get-CimInstance Win32_SystemDriver |
    Where-Object Name -match 'qcsubsys|qcpil|tftp|qcpdsr|qcglink|qcipcc' |
    Select-Object Name, State, PathName | Format-Table -AutoSize
Get-PnpDevice -PresentOnly |
    Where-Object InstanceId -match '^ACPI\\QCOM(0AE2|04DF|06DC)\\' |
    ForEach-Object {
        $_ | Select-Object Status, InstanceId
        $id = $_.InstanceId
        (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_DriverInfPath).Data
        $path = "HKLM:\SYSTEM\CurrentControlSet\Enum\$id"
        Get-ItemProperty "$path\WPSS" -ErrorAction SilentlyContinue
        Get-ItemProperty "$path\WPSS\Interfaces" -ErrorAction SilentlyContinue
    }
# Query only; do not stop/restart capture sessions or devices.
logman query -ets
