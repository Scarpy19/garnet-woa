#!/usr/bin/env bash
# collect_android_full.sh -- READ-ONLY full hardware/firmware collection for garnet (Android, KernelSU root).
# Complements collect_android.sh (DT, dmesg, interrupts, iomem, cpufreq, thermal... already collected).
# No device writes: no files created on the phone, no mounts, no setprop; everything streams via adb exec-out.
# No debugfs/devmem on this kernel. Usage: SERIAL=<serial> tools/android/collect_android_full.sh
set -u
PROJECT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
if [ -f "$PROJECT/tools/local.env" ]; then
  _adb_was_set=${GARNET_ADB_SERIAL+x}
  _adb_serial=${GARNET_ADB_SERIAL-}
  set -a; . "$PROJECT/tools/local.env"; set +a
  [ "$_adb_was_set" = x ] && GARNET_ADB_SERIAL=$_adb_serial
  unset _adb_serial _adb_was_set
fi
SERIAL="${SERIAL:-${GARNET_ADB_SERIAL:-}}"
[ -n "$SERIAL" ] || { echo "GARNET_ADB_SERIAL is required (or set SERIAL)" >&2; exit 1; }
DEV="$(adb -s "$SERIAL" shell getprop ro.product.device 2>/dev/null | tr -d '\r')"
[ "$DEV" = garnet ] || { echo "device '$DEV' is not garnet; refusing" >&2; exit 1; }
umask 077
OUT="$PROJECT/collect/android_full_$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p -m 700 "$PROJECT/collect" && mkdir -m 700 "$OUT" || exit 1
su_cmd() { adb -s "$SERIAL" exec-out "su -c '$1'" 2>/dev/null; }
step() { echo "[*] $1" >&2; }

# Remote helper: dump readable regular files under dirs, 4 KiB cap each, no symlink following.
DUMP='dump(){ for d in "$@"; do find $d -maxdepth ${DEPTH:-3} -type f 2>/dev/null | while read f; do echo "### $f"; head -c 4096 "$f" 2>&1; echo; done; done; }'

step sysfs
su_cmd "$DUMP; DEPTH=1 dump /sys/class/regulator/*/" > "$OUT/regulators.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/kernel/irq/*/" > "$OUT/irq_map.txt"
su_cmd "for g in /sys/kernel/iommu_groups/*; do echo \"## \$g\"; ls \$g/devices; cat \$g/reserved_regions 2>/dev/null; done" > "$OUT/iommu_groups.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/devices/soc0/" > "$OUT/soc0.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/class/kgsl/kgsl-3d0/ /sys/class/devfreq/*/" > "$OUT/gpu_devfreq.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/class/gpio/*/ /sys/bus/gpio/devices/*/; ls -l /sys/bus/gpio/devices/" > "$OUT/gpio_chips.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/class/power_supply/*/ /sys/class/backlight/*/ /sys/class/leds/*/" > "$OUT/power_backlight_leds.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/class/drm/*/" > "$OUT/drm.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/class/typec/*/ /sys/class/usb_role/*/ /sys/class/udc/*/" > "$OUT/usb_typec.txt"
su_cmd "$DUMP; DEPTH=1 dump /sys/bus/spmi/devices/*/" > "$OUT/spmi_full.txt"
su_cmd "ls -l /sys/bus/platform/devices/ /sys/bus/*/devices/*/driver 2>/dev/null" > "$OUT/driver_bindings.txt"
su_cmd "for m in /sys/module/*/parameters; do for p in \$m/*; do echo \"\$p=\$(head -c 256 \$p 2>/dev/null)\"; done; done" > "$OUT/module_params.txt"
su_cmd "cat /proc/asound/cards /proc/asound/pcm; ls -lR /proc/asound | head -c 200000" > "$OUT/asound.txt"
su_cmd "ls -l /sys/class/net; $DUMP; DEPTH=1 dump /sys/class/net/wlan0/device/ /sys/class/bluetooth/*/" > "$OUT/net_bt.txt"

# nvmem (qfprom0/spmi_sdam*) REMOVED: reading qfprom0 via sysfs rebooted the phone (2026-11-27, Android 16 OS3.0.5.0).

step "kernel config, partitions"
su_cmd "cat /proc/config.gz" > "$OUT/config.gz"
su_cmd "cat /proc/partitions; ls -l /dev/block/by-name/ /dev/block/bootdevice/by-name/ 2>/dev/null" > "$OUT/partitions.txt"
su_cmd "cat /proc/mounts" > "$OUT/mounts.txt"

step "userspace services"
su_cmd "getevent -lp" > "$OUT/getevent_lp.txt"
su_cmd "lshal 2>&1 | head -c 400000" > "$OUT/lshal.txt"
su_cmd "service list" > "$OUT/service_list.txt"
su_cmd "pm list features" > "$OUT/features.txt"
for s in sensorservice battery display SurfaceFlinger media.audio_policy audio input thermalservice usb vibrator_manager power; do
  su_cmd "dumpsys $s 2>&1 | head -c 2000000" > "$OUT/dumpsys_$s.txt"
done
su_cmd "dmesg" > "$OUT/dmesg_now.txt"

step "vendor configs (text) and firmware (read-only tar stream)"
su_cmd "cd / && find vendor/etc odm/etc -type f \\( -name \"*.xml\" -o -name \"*.conf\" -o -name \"*.ini\" -o -name \"*.json\" -o -name \"*.rc\" -o -name \"*.cfg\" -o -name \"*.txt\" -o -name \"*.prop\" \\) -size -4M 2>/dev/null | tar -cf - -T - 2>/dev/null" > "$OUT/vendor_etc_text.tar"
su_cmd "cd / && tar -cf - vendor/firmware vendor/bt_firmware vendor/dsp vendor/firmware_mnt 2>/dev/null" > "$OUT/vendor_firmware.tar"
su_cmd "cd / && tar -cf - mnt/vendor/persist 2>/dev/null" > "$OUT/persist.tar"   # per-device calibration (private)
su_cmd "cd / && ls -lR vendor/etc odm/etc 2>/dev/null" > "$OUT/vendor_etc_listing.txt"

( cd "$OUT" && find . -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS.txt )
echo "$OUT"; du -sh "$OUT"; find "$OUT" -type f -size 0 -printf "EMPTY %p\n"
