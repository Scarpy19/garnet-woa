# Read-only: dump HKLM\HARDWARE\RESOURCEMAP\System Resources as key|value|hex (REG_RESOURCE_LIST via reg query).
$k = $null
foreach ($l in (reg query 'HKLM\HARDWARE\RESOURCEMAP\System Resources' /s)) {
    if ($l -match '^HKEY_.*\\([^\\]+)$') { $k = $Matches[1] }
    elseif ($l -match '^\s+(\S+)\s+REG_RESOURCE_LIST\s+([0-9A-Fa-f]+)') { '{0}|{1}|{2}' -f $k, $Matches[1], $Matches[2] }
}
