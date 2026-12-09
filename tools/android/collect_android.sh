#!/usr/bin/env bash
# collect_android.sh -- strictly READ-ONLY hardware fact collection for garnet (SM7435).
# Runs on the PC. Requires SERIAL. No device writes, mounts, reboots or setprop.
# Every device read is byte-bounded; unreadable paths are skipped silently.
# No global abort: each step ends in || : and runs as a direct su -c command.

PROJECT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
if [ -f "$PROJECT/tools/local.env" ]; then
  # Preserve explicitly supplied environment values over local.env.
  _adb_was_set=${GARNET_ADB_SERIAL+x}
  _adb_serial=${GARNET_ADB_SERIAL-}
  set -a; . "$PROJECT/tools/local.env"; set +a
  [ "$_adb_was_set" = x ] && GARNET_ADB_SERIAL=$_adb_serial
  unset _adb_serial _adb_was_set
fi
SERIAL="${SERIAL:-${GARNET_ADB_SERIAL:-}}"
COLLECT_ROOT="$PROJECT/collect"
TS="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$COLLECT_ROOT/collect_android_$TS"

die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
info() { printf '[*] %s\n' "$*" >&2; }

# ---- preconditions -------------------------------------------------------
command -v adb >/dev/null 2>&1 || die "adb not found in PATH"
[ -n "${SERIAL:-}" ] || die "GARNET_ADB_SERIAL is required (or set SERIAL)"

printf 'Running: adb -s %s shell getprop ro.product.device\n' "$SERIAL" >&2
DEV="$(adb -s "$SERIAL" shell getprop ro.product.device 2>/dev/null | tr -d '\r')"
printf 'Result: adb -s %s shell getprop ro.product.device => %s\n' "$SERIAL" "$DEV" >&2
[ "$DEV" = garnet ] || die "ro.product.device is '$DEV', expected 'garnet' for serial '$SERIAL'; refusing"

# Root shell check (read-only probe).
if ! adb -s "$SERIAL" exec-out "su -c 'cat /proc/version 2>/dev/null'" 2>/dev/null | head -c 64 | grep -q .; then
  die "root shell (su) unavailable on $SERIAL"
fi

umask 077
mkdir -p -m 700 "$COLLECT_ROOT" || die "cannot create $COLLECT_ROOT"
mkdir -m 700 "$OUT" || die "cannot create $OUT"

# ---- helpers -------------------------------------------------------------
# Direct root command; $1 must not contain single quotes (use double quotes inside).
su_cmd() { adb -s "$SERIAL" exec-out "su -c '$1'" 2>/dev/null; }

# Single bounded file read: remote path, local file, byte cap.
read_file() { su_cmd "head -c $3 '$1' 2>/dev/null" > "$2" 2>/dev/null || :; }

# ---- basic facts ---------------------------------------------------------
info "getprop"
su_cmd 'getprop' | head -c 262144 > "$OUT/getprop.txt" 2>/dev/null || :

info "uname / cmdline / cpuinfo / interrupts / iomem"
su_cmd 'uname -a 2>/dev/null' | head -c 4096 > "$OUT/uname.txt" 2>/dev/null || :
read_file /proc/cmdline      "$OUT/cmdline.txt"    16384
read_file /proc/cpuinfo      "$OUT/cpuinfo.txt"    524288
read_file /proc/interrupts   "$OUT/interrupts.txt" 1048576
read_file /proc/iomem        "$OUT/iomem.txt"      1048576

# ---- dmesg: full capture, filtered copy made on the PC ------------------
info "dmesg (full, capped 16 MiB)"
su_cmd 'dmesg 2>/dev/null' | head -c 16777216 > "$OUT/dmesg_full.txt" 2>/dev/null || :

info "dmesg filtered subsets (PC-side grep of dmesg_full.txt)"
grep -Eai 'spmi|pmic|arb|apid|pon|gpio|pinctrl|tlmm|qup|spi|i2c|touch|goodix|focaltech|fts|battery|glink|pmic_glink|charger|wlan|icnss|wpss|bt|epss|cpufreq|lmh|thermal|tsens|psci|cpuidle|gunyah|watchdog|wdog|ufs|smmu|iommu|clk|rpmh|aop|qmp' "$OUT/dmesg_full.txt" 2>/dev/null | head -c 4194304 > "$OUT/dmesg_filtered.txt" 2>/dev/null || :

# ---- live device tree (streamed tar, no device-side file) ----------------
info "live device tree (tar stream)"
su_cmd 'tar -C /sys/firmware/devicetree -cf - base 2>/dev/null' > "$OUT/dt_base.tar" 2>/dev/null || :
dt_size="$(stat -c %s "$OUT/dt_base.tar" 2>/dev/null || echo 0)"
if [ "$dt_size" -gt 41943040 ]; then
  printf 'WARNING: dt_base.tar is %s bytes (>40 MiB)\n' "$dt_size" >&2
fi

# ---- debugfs (read only if already mounted) -----------------------------
DBG_OK=0
if [ -n "$(su_cmd 'ls /sys/kernel/debug 2>/dev/null' | head -c 4096)" ]; then
  DBG_OK=1
else
  printf 'NOTE: /sys/kernel/debug is not mounted or not readable; skipping debugfs outputs.\n' >&2
fi

if [ "$DBG_OK" -eq 1 ]; then
  info "debugfs: regmap list"
  su_cmd 'ls -1 /sys/kernel/debug/regmap 2>/dev/null' | head -c 65536 > "$OUT/debug_regmap_list.txt" 2>/dev/null || :

  info "debugfs: PMIC/SPMI regmap registers (<=200k each)"
  su_cmd 'for d in /sys/kernel/debug/regmap/*; do [ -d "$d" ] || continue; n=${d##*/}; case "$n" in *spmi*|*pmic*|*pmk8350*|*pm6450*|*pm8350b*|*pm6150l*|*pmr735a*) echo "===== $d/registers ====="; head -c 204800 "$d/registers" 2>/dev/null; echo;; esac; done' | head -c 8388608 > "$OUT/debug_regmap_registers.txt" 2>/dev/null || :

  info "debugfs: pinctrl"
  su_cmd 'for d in /sys/kernel/debug/pinctrl/*; do [ -d "$d" ] || continue; for p in pins pinmux-pins gpio; do f="$d/$p"; [ -f "$f" ] || continue; echo "===== $f ====="; head -c 131072 "$f" 2>/dev/null; done; done' | head -c 4194304 > "$OUT/debug_pinctrl.txt" 2>/dev/null || :

  info "debugfs: gpio / clk / regulator / interconnect summaries"
  read_file /sys/kernel/debug/gpio                            "$OUT/debug_gpio.txt"                 131072
  read_file /sys/kernel/debug/clk/clk_summary                 "$OUT/debug_clk_summary.txt"          262144
  read_file /sys/kernel/debug/regulator/regulator_summary     "$OUT/debug_regulator_summary.txt"    262144
  read_file /sys/kernel/debug/interconnect/interconnect_summary "$OUT/debug_interconnect_summary.txt" 262144

  info "debugfs: spmi* if present"
  su_cmd 'for d in /sys/kernel/debug/spmi*; do [ -e "$d" ] || continue; echo "===== $d ====="; if [ -d "$d" ]; then ls -lR "$d" 2>/dev/null | head -c 8192; find "$d" -type f 2>/dev/null | head -c 4096 | while read -r f; do echo "--- $f"; head -c 16384 "$f" 2>/dev/null; done; else head -c 16384 "$d" 2>/dev/null; fi; done' | head -c 1048576 > "$OUT/debug_spmi.txt" 2>/dev/null || :
fi

# ---- CPU power management ------------------------------------------------
info "cpufreq / cpuidle"
su_cmd 'for f in /sys/devices/system/cpu/cpu*/cpufreq/*; do [ -f "$f" ] || continue; echo "===== $f ====="; head -c 16384 "$f" 2>/dev/null; done' | head -c 8388608 > "$OUT/cpufreq.txt" 2>/dev/null || :

su_cmd 'for cpu in /sys/devices/system/cpu/cpu*/cpuidle; do [ -d "$cpu" ] || continue; for st in "$cpu"/state*; do [ -d "$st" ] || continue; for p in name desc latency residency usage time; do f="$st/$p"; [ -f "$f" ] || continue; echo "===== $f ====="; head -c 8192 "$f" 2>/dev/null; done; done; done' | head -c 8388608 > "$OUT/cpuidle.txt" 2>/dev/null || :

# ---- thermal / battery / input -------------------------------------------
info "thermal zones"
su_cmd 'for z in /sys/class/thermal/thermal_zone*; do [ -d "$z" ] || continue; for p in type temp; do f="$z/$p"; [ -f "$f" ] || continue; echo "===== $f ====="; head -c 4096 "$f" 2>/dev/null; done; for tp in "$z"/trip_point_*; do [ -f "$tp" ] || continue; echo "===== $tp ====="; head -c 4096 "$tp" 2>/dev/null; done; done' | head -c 4194304 > "$OUT/thermal.txt" 2>/dev/null || :

info "power_supply / input devices"
su_cmd 'for d in /sys/class/power_supply/*; do f="$d/uevent"; [ -f "$f" ] || continue; echo "===== $f ====="; head -c 8192 "$f" 2>/dev/null; done' | head -c 1048576 > "$OUT/power_supply_uevent.txt" 2>/dev/null || :
read_file /proc/bus/input/devices "$OUT/input_devices.txt" 524288

# ---- buses / modules / firmware / remoteproc -----------------------------
info "spmi devices"
su_cmd 'for d in /sys/bus/spmi/devices/*; do [ -e "$d" ] || continue; echo "===== $d ====="; for p in uevent modalias; do f="$d/$p"; [ -f "$f" ] || continue; echo "--- $p"; head -c 8192 "$f" 2>/dev/null; done; if [ -f "$d/of_node/name" ]; then printf -- "--- of_node name: "; head -c 256 "$d/of_node/name" 2>/dev/null; echo; fi; done' | head -c 2097152 > "$OUT/spmi_devices.txt" 2>/dev/null || :

info "platform devices / modules / firmware listing / remoteproc"
su_cmd 'ls -1 /sys/bus/platform/devices 2>/dev/null' | head -c 131072 > "$OUT/platform_devices.txt" 2>/dev/null || :
read_file /proc/modules "$OUT/modules.txt" 131072
su_cmd 'ls -lR /vendor/firmware* 2>/dev/null' | head -c 524288 > "$OUT/vendor_firmware_listing.txt" 2>/dev/null || :

su_cmd 'for d in /sys/class/remoteproc/*; do [ -d "$d" ] || continue; for p in name state firmware; do f="$d/$p"; [ -f "$f" ] || continue; echo "===== $f ====="; head -c 4096 "$f" 2>/dev/null; done; done' | head -c 524288 > "$OUT/remoteproc.txt" 2>/dev/null || :

# ---- manifest ------------------------------------------------------------
info "writing manifest"
{
  printf 'collect_android %s\n' "$TS"
  printf 'SERIAL=%s\n' "$SERIAL"
  printf 'ro.product.device=%s\n' "$DEV"
  printf '\nFiles (bytes):\n'
  for f in "$OUT"/*; do
    [ -f "$f" ] || continue
    printf '%10s  %s\n' "$(stat -c %s "$f" 2>/dev/null || echo 0)" "${f##*/}"
  done
} > "$OUT/MANIFEST.txt" 2>/dev/null || :

total="$(du -sm "$OUT" 2>/dev/null | cut -f1)"
if [ "$total" -ge 50 ]; then
  printf 'WARNING: total ~%s MiB (target <50 MiB)\n' "$total" >&2
fi

info "done: $OUT"
printf '%s\n' "$OUT"
