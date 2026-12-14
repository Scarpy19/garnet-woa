# Read-only GPU/GMU/RPMh facts (garnet Android, root). Run: adb -s "$GARNET_ADB_SERIAL" shell -T "su -c sh" < this
# No writes, no mounts, no tracing. NEVER touches qfprom nvmem. debugfs read only if already mounted.
[ "$(getprop ro.product.device)" = garnet ] || { echo "not garnet"; exit 1; }
hx() { od -An -tx1 -v "$1" 2>/dev/null | tr -s ' \n' ' '; echo; }
dtdump() { # recursive DT node dump: path, hex, printable string
  find "$1" -type f 2>/dev/null | sort | while read -r f; do echo "-- ${f#/sys/firmware/devicetree/base}"; hx "$f"; tr -c '[:print:]' ' ' < "$f" | head -c 300; echo; done
}
echo "== uptime $(cat /proc/uptime) kernel $(uname -r) build $(getprop ro.build.fingerprint)"
echo "== DT memory / ddr"
for n in /sys/firmware/devicetree/base/memory*; do dtdump "$n"; done
find /sys/firmware/devicetree/base -maxdepth 3 -iname '*ddr*' 2>/dev/null | head -40
echo "== DT gpu/gmu/smmu/gpucc/rsc/pdc nodes"
for n in /sys/firmware/devicetree/base/soc/qcom,kgsl-3d0@3d00000 /sys/firmware/devicetree/base/soc/qcom,gmu@3d69000 /sys/firmware/devicetree/base/soc/kgsl-smmu@3da0000; do echo "#### $n"; dtdump "$n"; done
find /sys/firmware/devicetree/base -maxdepth 3 \( -iname '*rsc*' -o -iname '*pdc*' -o -iname '*gpucc*' -o -iname '*clock-controller@3d9*' -o -iname '*cmd-db*' -o -iname '*aop*' -o -iname '*qmp*' -o -iname '*gpu*bw*' -o -iname '*gpu*cooling*' \) 2>/dev/null | sort
for n in $(find /sys/firmware/devicetree/base -maxdepth 3 \( -iname 'pdc*' -o -iname 'clock-controller@3d9*' -o -iname 'qcom,gpu-bcl*' -o -iname '*cmd-db*' \) -type d 2>/dev/null); do echo "#### $n"; dtdump "$n" | head -400; done
echo "== kgsl sysfs (all readable regular files, depth 2, no snapshot/dump)"
K=/sys/class/kgsl/kgsl-3d0
for f in $(find -L $K/ -maxdepth 2 -type f 2>/dev/null | grep -v -e '/snapshot/dump$' -e '/uevent$' -e '/subsystem/' -e '/device/' | sort); do [ -r "$f" ] && { echo "-- $f: $(head -c 600 "$f" 2>/dev/null | tr '\n' ' ')"; }; done
echo "== kgsl module params"
for f in /sys/module/msm_kgsl/parameters/* /sys/module/kgsl*/parameters/*; do [ -r "$f" ] && echo "-- $f: $(cat "$f" 2>/dev/null)"; done
echo "== gmu platform device sysfs"
G=$(ls -d /sys/devices/platform/soc/*qcom,gmu* 2>/dev/null | head -1); echo "G=$G"
for f in $(find "$G" -maxdepth 2 -type f 2>/dev/null | grep -v -e uevent -e '/driver_override$' | sort); do [ -r "$f" ] && echo "-- $f: $(head -c 400 "$f" 2>/dev/null | tr '\n' ' ')"; done
ls -l "$G/driver" "$G/supplier:"* 2>/dev/null
echo "== devfreq / bus"
for d in /sys/class/devfreq/*; do echo "-- $d $(cat $d/name 2>/dev/null) gov=$(cat $d/governor 2>/dev/null) cur=$(cat $d/cur_freq 2>/dev/null) avail=$(cat $d/available_frequencies 2>/dev/null | head -c 300)"; done
echo "== snapshot state"
for f in timestamp faultcount force_panic snapshot_crashdumper snapshot_legacy skip_ib_capture prioritize_unrecoverable; do echo "-- $f: $(cat $K/snapshot/$f 2>/dev/null)"; done
ls -l $K/snapshot/ 2>/dev/null
echo "== interrupts gpu/gmu"
grep -i -E 'kgsl|gmu|hfi|gpu' /proc/interrupts
echo "== iomem"
grep -i -E '3d[0-9a-f]{5}|b27|aoss|rsc|pdc' /proc/iomem
echo "== dmesg kgsl/gmu/adreno/rpmh/cmd-db/ddr/icc"
dmesg 2>/dev/null | grep -i -E 'kgsl|gmu|adreno|gpu|hfi|rpmh|cmd.db|ddr|lpddr|icc|interconnect|speed.?bin|aop|qmp' | head -400
echo "== modules"
grep -i -E 'kgsl|msm_drm|rpmh|cmd_db|qcom_aoss|icc|bwmon' /proc/modules
echo "== debugfs (if mounted)"
mount | grep -E 'debugfs|tracefs'
D=/sys/kernel/debug
if [ -d $D/clk ]; then
  grep -i -E 'gpu|gmu|gx|gfx|cx' $D/clk/clk_summary 2>/dev/null | head -120
  ls $D/kgsl $D/kgsl/* 2>/dev/null | head -60
  ls $D/rpmh* $D/interconnect 2>/dev/null | head -40
  head -400 $D/interconnect/interconnect_summary 2>/dev/null
  grep -i -E 'gx|gfx|cx|mx|ebi|ddr' $D/regulator/regulator_summary 2>/dev/null | head -80
else echo "debugfs not mounted"; fi
echo "== tracefs events (if present)"
for T in /sys/kernel/tracing /sys/kernel/debug/tracing; do [ -r $T/available_events ] && { echo "T=$T"; grep -i -E 'kgsl|gmu|hfi|adreno|rpmh|icc|interconnect|clk:|regulator|power:gpu' $T/available_events | head -200; break; }; done
echo "== firmware hashes"
for f in /vendor/firmware/gmu_gen70000.bin /vendor/firmware/a710_sqe.fw /vendor/firmware/a710_zap.mdt; do [ -f $f ] && sha256sum $f; done
echo "== done"
