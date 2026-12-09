# ft_frames.ps1 — decode FtFrameRing registry blob from DIAG 1.0.16.1-diag driver.
# Usage:  ssh garnet powershell -File C:\tools\ft_frames.ps1
# Output: one block per captured frame, oldest first; empty slots skipped.
#
# Entry layout (96 bytes):
#   offset  size  field
#   0       8     Timestamp   ULONG64 CNTVCT_EL0
#   8       4     PointCount  ULONG
#   12      84    Data        4-B header + up to 10 x 8-B contact records
#
# Contact record (8 bytes, within Data starting at byte 4):
#   XH = (event<<6) | X[11:8]   XL = X[7:0]
#   YH = (id<<4)   | Y[11:8]   YL = Y[7:0]
#   b4 (pressure?), b5 (area?), b6, b7

param([string]$Device = '0')
$ErrorActionPreference = 'Stop'

$regPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\ACPI\FTTS3683\$Device\Device Parameters"
$ringBlob = [byte[]](Get-ItemProperty -Path $regPath -Name FtFrameRing -ErrorAction Stop).FtFrameRing
$ringIdx  = [uint32](Get-ItemProperty -Path $regPath -Name FtFrameRingIdx -ErrorAction Stop).FtFrameRingIdx

$RING_COUNT  = 64
$ENTRY_SIZE  = 96
$DATA_OFF    = 12   # offset of Data[] in entry
$DATA_SIZE   = 84
$HDR_LEN     = 4    # protocol header bytes in Data[]
$RECORD_LEN  = 8

if ($ringBlob.Length -ne ($RING_COUNT * $ENTRY_SIZE)) {
    Write-Warning ("Unexpected blob size {0} (expected {1})" -f $ringBlob.Length, ($RING_COUNT * $ENTRY_SIZE))
}

Write-Host ("FtFrameRingIdx={0}  blob={1} B  ring={2} entries x {3} B" `
    -f $ringIdx, $ringBlob.Length, $RING_COUNT, $ENTRY_SIZE)
Write-Host ""

$shown = 0
for ($i = 0; $i -lt $RING_COUNT; $i++) {
    $slot = ($ringIdx + $i) % $RING_COUNT   # oldest first
    $off  = $slot * $ENTRY_SIZE

    $ts    = [BitConverter]::ToUInt64($ringBlob, $off)
    $count = [BitConverter]::ToUInt32($ringBlob, $off + 8)
    if ($ts -eq 0) { continue }

    $data = $ringBlob[($off + $DATA_OFF)..($off + $DATA_OFF + $DATA_SIZE - 1)]

    $proto  = ($data[1] -shr 4) -band 0x0F
    $hcount = $data[1] -band 0x0F
    $hex    = ($data | ForEach-Object { '{0:X2}' -f $_ }) -join ' '

    Write-Host ("Frame {0,3}  slot={1,2}  ts={2}  cnt={3}" -f $shown, $slot, $ts, $count)
    Write-Host ("  raw:   {0}" -f $hex)
    Write-Host ("  proto={0}  hdr_count={1}" -f $proto, $hcount)

    for ($c = 0; $c -lt $hcount -and $c -lt 10; $c++) {
        $b  = $HDR_LEN + $c * $RECORD_LEN
        $xh = $data[$b];     $xl = $data[$b + 1]
        $yh = $data[$b + 2]; $yl = $data[$b + 3]
        $b4 = $data[$b + 4]; $b5 = $data[$b + 5]
        $b6 = $data[$b + 6]; $b7 = $data[$b + 7]
        $evt = ($xh -shr 6) -band 0x03
        $id  = ($yh -shr 4) -band 0x0F
        $x   = (($xh -band 0x0F) -shl 8) -bor $xl
        $y   = (($yh -band 0x0F) -shl 8) -bor $yl
        Write-Host ("  C{0}: evt={1} id={2} x={3,4} y={4,4}  b4={5:X2} b5={6:X2} b6={7:X2} b7={8:X2}" `
            -f $c, $evt, $id, $x, $y, $b4, $b5, $b6, $b7)
    }
    $shown++
}
Write-Host ""
Write-Host "$shown frame(s) shown."
