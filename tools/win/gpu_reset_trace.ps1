# garnet-gpu reset trial: prints the reset part of HKLM\SOFTWARE\GarnetGpu\Trace (written by hw_a710.c built with GG_RESET). Read only.
$t = (Get-ItemProperty HKLM:\SOFTWARE\GarnetGpu -ErrorAction SilentlyContinue).Trace
if (-not $t -or $t.Length -lt 484) { "no reset trace (length $($t.Length))"; exit 1 }
function U([int]$at) { [BitConverter]::ToUInt32($t, $at) }
$steps = 'none', 'checks and oob', 'bus halt', 'sqe and bus halt', 'reset pulse', 'checks after', 'registers', 'me_init', 'cp_test', 'secure_exit', 'oob drop and gate', 'done'
"reset op $(U 220) step $(U 224) ($($steps[(U 224)])) resets $(U 228); first failure line $(U 4) got $('{0:x}' -f (U 8)) want $('{0:x}' -f (U 12))"
"sqe halt readback $('{0:x}' -f (U 484))"
$names = 'GPUCC05c CM3_340 CM3_070 CM3_648 CB4_FSR CB4_FAR CB4_FSYNR0 CB4_FSYNR1 CB3_FSR HALT HALT_ACK INT RBBM_STATUS RB_BASE RPTR WPTR SQE_CNTL SQE_BASE APRIV 238a0 INT_MASK' -split ' '
'{0,-12}{1,10}{2,10}{3,10}' -f 'register', 'before', 'reset', 'end'
for ($i = 0; $i -lt 21; $i++) { '{0,-12}{1,10:x}{2,10:x}{3,10:x}' -f $names[$i], (U (232 + 4 * $i)), (U (316 + 4 * $i)), (U (400 + 4 * $i)) }
