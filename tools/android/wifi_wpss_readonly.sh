# Read-only Wi-Fi/WPSS facts (garnet Android, KernelSU). Run: adb shell -T "su -c sh" < this
# No writes, no mounts, no tracing. NEVER touches qfprom nvmem.
echo "== remoteproc"
for r in /sys/class/remoteproc/remoteproc*; do echo "$r $(cat $r/name 2>/dev/null) $(cat $r/state 2>/dev/null) $(cat $r/firmware 2>/dev/null)"; done
echo "== subsys"
for s in /sys/bus/msm_subsys/devices/*; do [ -e "$s/name" ] && echo "$s $(cat $s/name) $(cat $s/state 2>/dev/null)"; done 2>/dev/null
echo "== dmesg wpss/icnss/wlfw/qrtr/cnss (first 160)"
dmesg 2>/dev/null | grep -i -E 'wpss|icnss|wlfw|qrtr|cnss|wlan_pd|adrastea|bdf|regdb|fw_ready|msa' | head -160
echo "== qrtr lookup tools"
for t in qrtr-lookup qrtr_lookup; do command -v $t && $t 2>&1 | head -80; done
ls /sys/kernel/debug/qrtr* /sys/kernel/debug/icnss* 2>/dev/null
for f in /sys/kernel/debug/icnss/stats /sys/kernel/debug/icnss/fw_debug /sys/kernel/debug/icnss2/stats; do [ -r $f ] && { echo "-- $f"; head -60 $f; }; done
echo "== icnss sysfs"
ls /sys/bus/platform/drivers/ 2>/dev/null | grep -i -E 'icnss|cnss|wlan|qcom_q6v5|pas'
for d in /sys/bus/platform/drivers/icnss2/* /sys/devices/platform/soc/*.qcom,wpss*; do [ -d "$d" ] && echo "$d"; done 2>/dev/null
echo "== firmware files adrastea/wlan"
ls -l /vendor/firmware_mnt/image/adrastea/ 2>/dev/null | head -40
ls -l /vendor/firmware/wlan* /vendor/firmware/bdwlan* /vendor/firmware/regdb* /vendor/firmware/*/bd* 2>/dev/null | head -40
for f in /vendor/firmware_mnt/image/adrastea/bd*.bin /vendor/firmware_mnt/image/adrastea/regdb*.bin /vendor/firmware_mnt/image/adrastea/*.elf; do [ -f "$f" ] && sha256sum "$f"; done 2>/dev/null
echo "== wlan props / driver"
getprop | grep -i -E 'wlan|wifi|wpss|cnss' | head -40
cat /sys/module/wlan/version 2>/dev/null; ls /sys/module | grep -i -E 'wlan|cnss|icnss|qrtr' 
echo "== DT wpss/icnss"
for n in /proc/device-tree/soc/remoteproc@8a00000 /proc/device-tree/soc/wlan@17110040 /proc/device-tree/soc/qcom,icnss*; do [ -d $n ] && { echo "-- $n"; ls $n | head -60; }; done 2>/dev/null
find /proc/device-tree -maxdepth 3 -iname '*icnss*' -o -maxdepth 3 -iname '*wpss*' 2>/dev/null | head
