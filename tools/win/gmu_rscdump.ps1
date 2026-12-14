param([string]$Out, [int[]]$Maps = @(13,14,15,16))
$ProgressPreference='SilentlyContinue'
& C:\drivers\garnet-gmuboot\gmuboot.ps1 -Action Peek -Map 13 -Off 0 | Out-Null
$l = New-Object System.Collections.Generic.List[string]
$b = $Maps[0]
foreach ($m in $Maps) { for ($o = 0; $o -lt 0x1000; $o += 4) {
  $s = [GarnetGmuBootRun]::Peek([uint32]$m, [uint32]$o); $v = $s.Split('=')[-1]
  if ($v -ne '0x00000000') { $l.Add(('{0:x5} {1}' -f ((($m-$b)*0x1000)+$o), $v)) } } }
$l | Set-Content $Out; Write-Host "nonzero=$($l.Count)"
