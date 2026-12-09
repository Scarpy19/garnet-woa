# Short battery-chain soak: sample every $Step s for $Minutes min.
# Logs battery (mWh, mV, charging), chain device status, Int/DPC, Modern Standby count.
param([int]$Minutes = 15, [int]$Step = 60, [string]$Log = 'C:\tools\battsoak.log')
$ids = 'QCOM06C2','QCOM06E1','QCOM0684','QCOM068E','QCOM062A'
"# start $(Get-Date -Format s) boot=$((Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToString('s'))" | Out-File $Log -Encoding ascii
$end = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $end) {
  $s = Get-WmiObject -Namespace root\wmi -Class BatteryStatus -EA SilentlyContinue
  $bad = (Get-PnpDevice -EA SilentlyContinue | ? { $id = $_.InstanceId; ($ids | ? { $id -match $_ }) -and $_.Status -ne 'OK' } | % { $_.InstanceId }) -join ','
  $c = (Get-Counter '\Processor(_Total)\% Interrupt Time','\Processor(_Total)\% DPC Time' -EA SilentlyContinue).CounterSamples
  $ms = @(Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-Kernel-Power';Id=506} -MaxEvents 50 -EA SilentlyContinue).Count
  "{0} rem={1} mV={2} chg={3} rate={4} dis={5} bad=[{6}] int={7:N1} dpc={8:N1} ms506={9}" -f (Get-Date -Format HH:mm:ss),$s.RemainingCapacity,$s.Voltage,$s.Charging,$s.ChargeRate,$s.DischargeRate,$bad,$c[0].CookedValue,$c[1].CookedValue,$ms | Out-File $Log -Append -Encoding ascii
  Start-Sleep $Step
}
"# end $(Get-Date -Format s)" | Out-File $Log -Append -Encoding ascii
