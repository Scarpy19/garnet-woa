# collect_android.sh -- read-only hardware facts for Windows ACPI (garnet / SM7435).
Run on the PC; requires root on the device (Magisk su).
Usage: SERIAL=<adb-serial> tools/android/collect_android.sh
Refuses if SERIAL unset or getprop ro.product.device != garnet.
Never writes to the device: no sys/proc writes, mounts, reboots, setprop or dd.
debugfs is read only if already mounted; otherwise a note is printed and skipped.
Creates a private 0700 dir collect/collect_android_<UTC timestamp>/.
Outputs: getprop, uname, cmdline, cpuinfo, interrupts, iomem, dmesg_full, dmesg_filtered.
dt_base.tar, debug_* (regmap/pinctrl/gpio/clk/regulator/interconnect/spmi), cpufreq, cpuidle.
thermal, power_supply, input, spmi, platform, modules, firmware list, remoteproc, MANIFEST.
