# Read-only: state of the Qualcomm TLMM GPIO device (ACPI\QCOM0A0C\0).
# Usage: powershell -ExecutionPolicy Bypass -File .\gpio_check.ps1
$id = 'ACPI\QCOM0A0C\0'
Get-PnpDevice -InstanceId $id -ErrorAction SilentlyContinue |
    Format-List Status, FriendlyName, Problem
pnputil /enum-devices /instanceid $id /drivers
# Problem status (NTSTATUS) of the last start attempt
Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemStatus -ErrorAction SilentlyContinue |
    Format-List KeyName, Data
# Driver events (Kernel-PnP) mentioning the device, last 10
Get-WinEvent -LogName 'Microsoft-Windows-Kernel-PnP/Configuration' -MaxEvents 200 -ErrorAction SilentlyContinue |
    Where-Object { $_.Message -like '*QCOM0A0C*' } | Select-Object -First 10 TimeCreated, Id, Message |
    Format-List
