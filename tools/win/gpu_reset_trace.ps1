# garnet-gpu reset trial: prints the reset part of HKLM\SOFTWARE\GarnetGpu\Trace (written by hw_a710.c built with GG_RESET). Read only.
# -Previous: the trace of the Windows boot before this one (TracePrev, from 0.0.84.0): why the reset before a blue screen 0x116 failed.
param([switch]$Previous)
$t = (Get-ItemProperty HKLM:\SOFTWARE\GarnetGpu -ErrorAction SilentlyContinue).$(if ($Previous) { 'TracePrev' } else { 'Trace' })
if (-not $t -or $t.Length -lt 484) { "no reset trace (length $($t.Length))"; exit 1 }
function U([int]$at) { [BitConverter]::ToUInt32($t, $at) }
$steps = 'none', 'checks and oob', 'bus halt', 'sqe and bus halt', 'reset pulse', 'checks after', 'registers', 'me_init', 'cp_test', 'secure_exit', 'oob drop and gate', 'done'
"reset op $(U 220) step $(U 224) ($($steps[(U 224)])) resets $(U 228); first failure line $(U 4) got $('{0:x}' -f (U 8)) want $('{0:x}' -f (U 12))"
"sqe halt readback $('{0:x}' -f (U 484))"
$names = 'GPUCC05c CM3_340 CM3_070 CM3_648 CB4_FSR CB4_FAR CB4_FSYNR0 CB4_FSYNR1 CB3_FSR HALT HALT_ACK INT RBBM_STATUS RB_BASE RPTR WPTR SQE_CNTL SQE_BASE APRIV 238a0 INT_MASK' -split ' '
'{0,-12}{1,10}{2,10}{3,10}' -f 'register', 'before', 'reset', 'end'
# From 0.0.25.0 on: where the command processor was, last reset and first reset of the boot.
if ($t.Length -ge 628) {
    foreach ($at in 488, 600) { "$(if ($at -eq 488) { 'last ' } else { 'first' }) IB1 {1:x}{0:x8} left {2:x}  IB2 {4:x}{3:x8} left {5:x}  STATUS3 {6:x}" -f (0..6 | ForEach-Object { U ($at + 4 * $_) }) }
    'first reset, before: ' + ((0..20 | ForEach-Object { "$($names[$_])=$('{0:x}' -f (U (516 + 4 * $_)))" }) -join ' ')
}
# From 0.0.70.0 on: clock gating register of the last start or reset (on before 0.0.70.0 too). Wanted: after 8aa8aa82, 0 different.
if ($t.Length -ge 644) { "clock gating before $('{0:x}' -f (U 632)) after $('{0:x}' -f (U 636)) different $(U 640)" }
# From 0.0.27.0 on: CP state and command words of the first and the last hang (hang_look in hw_a710.c).
$k = Get-ItemProperty HKLM:\SOFTWARE\GarnetGpu
if (-not $Previous) { foreach ($n in 'HangFirst', 'HangLast') { if ($k.$n) { "$n $([Convert]::ToBase64String($k.$n))" } } }
for ($i = 0; $i -lt 21; $i++) { '{0,-12}{1,10:x}{2,10:x}{3,10:x}' -f $names[$i], (U (232 + 4 * $i)), (U (316 + 4 * $i)), (U (400 + 4 * $i)) }
