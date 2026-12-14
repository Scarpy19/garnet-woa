# VOLATILE GPU/GMU trace (garnet Android, root; user-approved 2026-12-14). Run: adb -s "$GARNET_ADB_SERIAL" shell -T "su -c sh" < this
# RAM-only side effects: mounts debugfs/tracefs if absent, private ftrace instance (removed at end), screen off/on via input keyevent.
# No storage writes, no sysfs/debugfs writes other than the ftrace instance. NEVER touches qfprom nvmem.
[ "$(getprop ro.product.device)" = garnet ] || { echo "not garnet"; exit 1; }
mountpoint -q /sys/kernel/debug || mount -t debugfs debugfs /sys/kernel/debug || echo "debugfs mount failed"
T=/sys/kernel/tracing; [ -r $T/available_events ] || { mountpoint -q $T || mount -t tracefs tracefs $T; }
[ -r $T/available_events ] || T=/sys/kernel/debug/tracing
echo "== T=$T"
D=/sys/kernel/debug
echo "== clk gpu/gmu (before)"; grep -i -E 'gpu|gmu|gx_|gfx' $D/clk/clk_summary 2>/dev/null | head -80
echo "== icc summary (before)"; head -300 $D/interconnect/interconnect_summary 2>/dev/null
echo "== regulator summary"; head -200 $D/regulator/regulator_summary 2>/dev/null
echo "== kgsl debugfs"; find $D/kgsl -maxdepth 3 2>/dev/null | head -80
for f in $(find $D/kgsl -maxdepth 3 -type f -perm -0400 2>/dev/null | grep -v -e '/ctx/' -e 'snapshot' | head -60); do echo "-- $f: $(head -c 800 $f 2>/dev/null | tr '\n' ' ')"; done
echo "== rpmh/rsc debugfs"; ls -d $D/*rpmh* $D/*rsc* $D/*cmd* $D/*aop* $D/*qmp* 2>/dev/null
I=$T/instances/garnet_gpu
[ -d $I ] && rmdir $I; mkdir $I || { echo "instance create failed"; exit 1; }
echo 8192 > $I/buffer_size_kb
n=0
for e in $(grep -i -E '^(kgsl|adreno|gmu)[a-z_]*:|:(kgsl_hfi|gmu_|kgsl_pwr|kgsl_bus|kgsl_gmu|kgsl_clk|kgsl_rail|kgsl_regwrite|adreno_hw_preempt|kgsl_pwrstats|kgsl_gpubusy)' $T/available_events | grep -v -E 'kgsl_(register_event|fire_event|issueibcmds|readtimestamp|waittimestamp|user_pwrlevel|mem_|context_|drawobj|tz_|bus_|a3xx|a5xx|aux_|mmu|ib|reg|sync)' ); do
  echo 1 > $I/events/${e%%:*}/${e#*:}/enable 2>/dev/null && n=$((n+1))
done
for e in rpmh:rpmh_send_msg rpmh:rpmh_tx_done interconnect:icc_set_bw power:clock_set_rate power:clock_enable power:clock_disable regulator:regulator_set_voltage regulator:regulator_enable regulator:regulator_disable; do
  grep -q "^$e$" $T/available_events && echo 1 > $I/events/${e%%:*}/${e#*:}/enable 2>/dev/null && n=$((n+1))
done
echo "== enabled $n events:"; cat $I/set_event
echo 1 > $I/tracing_on
echo "== screen off (GMU slumber), 8 s"; input keyevent 26; sleep 8
echo "== screen on (GMU cold boot + HFI start), 6 s"; input keyevent 26; sleep 6
echo 0 > $I/tracing_on
echo "== kgsl state after"; for f in gpuclk devfreq/cur_freq default_pwrlevel ifpc ifpc_count acd bcl gmu_fw_version; do echo "-- $f: $(cat /sys/class/kgsl/kgsl-3d0/$f 2>/dev/null)"; done
echo "== clk gpu/gmu (after)"; grep -i -E 'gpu|gmu|gx_|gfx' $D/clk/clk_summary 2>/dev/null | head -80
echo "== TRACE"; cat $I/trace
echo 0 > $I/events/enable; rmdir $I && echo "== instance removed"
echo "== done (debugfs/tracefs mounts left; cleared at reboot)"
