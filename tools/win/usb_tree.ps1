# USB tree of the running Windows: hub, port, state, speed, VID:PID, problem code and name. Read only, no install; needs admin.
#   powershell -NoProfile -ExecutionPolicy Bypass -File usb_tree.ps1
# "SS-capable" = the device could run at SuperSpeed but does not (cable, adapter or a USB 2.0 port).
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class Usb {
  [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)]
  static extern SafeFileHandle CreateFileW(string n, uint access, uint share, IntPtr sa, uint how, uint flags, IntPtr t);
  [DllImport("kernel32", SetLastError = true)]
  static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] i, int il, byte[] o, int ol, out int n, IntPtr ov);
  public static SafeFileHandle Open(string path) { return CreateFileW(path, 0x40000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero); }
  public static byte[] Ask(SafeFileHandle h, uint code, byte[] b) { int n; return DeviceIoControl(h, code, b, b.Length, b, b.Length, out n, IntPtr.Zero) ? b : null; }
}
'@
$speeds = 'Low 1.5M', 'Full 12M', 'High 480M', 'Super 5G+'
$states = 'empty', 'connected', 'FAILED ENUMERATION', 'GENERAL FAILURE', 'OVERCURRENT', 'NOT ENOUGH POWER', 'NOT ENOUGH BANDWIDTH', 'HUB NESTED TOO DEEPLY', 'LEGACY HUB', 'enumerating', 'reset'
$all = @{}; $kids = @{}
foreach ($d in Get-PnpDevice -PresentOnly | Where-Object InstanceId -match '^(USB|USBSTOR|HID|ACPI|PCI)\\') {
    $p = @{}; foreach ($x in Get-PnpDeviceProperty -InputObject $d -KeyName DEVPKEY_Device_Parent, DEVPKEY_Device_Address, DEVPKEY_Device_ProblemCode) { $p[$x.KeyName] = $x.Data }
    $n = [pscustomobject]@{ Id = $d.InstanceId; Name = $d.FriendlyName; Port = $p['DEVPKEY_Device_Address']; Problem = [int]$p['DEVPKEY_Device_ProblemCode'] }
    $all[$n.Id] = $n; $parent = "$($p['DEVPKEY_Device_Parent'])"
    if (-not $kids[$parent]) { $kids[$parent] = @() }; $kids[$parent] += $n
}
function Show-Hub($hub, $depth) {
    $pad = '  ' * $depth
    $h = [Usb]::Open('\\?\' + $hub.Id.Replace('\', '#') + '#{f18a0e88-c30c-11d0-8815-00a0c906bed8}')
    if ($h.IsInvalid) { "$pad(hub cannot be opened, error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))"; return }
    try {
        $info = [Usb]::Ask($h, 0x220408, (New-Object byte[] 76)) # IOCTL_USB_GET_NODE_INFORMATION
        if (-not $info) { "$pad(no hub information)"; return }
        for ($port = 1; $port -le $info[6]; $port++) {
            $b = New-Object byte[] 1024; $b[0] = $port
            $c = [Usb]::Ask($h, 0x220448, $b) # IOCTL_USB_GET_NODE_CONNECTION_INFORMATION_EX
            if (-not $c) { "${pad}port ${port}: no answer"; continue }
            $state = [BitConverter]::ToInt32($c, 31)
            if ($state -eq 0) { "${pad}port ${port}: empty"; continue }
            $v = New-Object byte[] 16; $v[0] = $port; $v[4] = 16; $v[8] = 4
            $v = [Usb]::Ask($h, 0x22045C, $v) # ..._EX_V2: SuperSpeed flags
            $speed = $speeds[[Math]::Min([int]$c[23], 3)]
            if ($v) { if ($v[12] -band 1) { $speed = $speeds[3] } elseif ($v[12] -band 2) { $speed += ' SS-capable' } }
            $dev = @($kids[$hub.Id] | Where-Object Port -eq $port)[0]
            "{0}port {1}: {2} | {3} | {4:x4}:{5:x4} USB {6:x}.{7:x2} | problem {8} | {9}" -f $pad, $port, $states[$state], $speed,
                [BitConverter]::ToUInt16($c, 12), [BitConverter]::ToUInt16($c, 14), $c[7], $c[6], $dev.Problem, $dev.Name
            if ($c[24] -and $dev) { Show-Hub $dev ($depth + 1) }
            elseif ($dev) { foreach ($k in $kids[$dev.Id]) { "$pad    problem $($k.Problem) | $($k.Name)" } }
        }
    } finally { $h.Close() }
}
$roots = @($all.Values | Where-Object Id -like 'USB\ROOT_HUB*')
if (-not $roots) { 'no USB root hub'; exit 1 }
foreach ($r in $roots) { "$($r.Name) | problem $($r.Problem)"; Show-Hub $r 1 }
