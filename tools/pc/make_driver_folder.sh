#!/usr/bin/env bash
# Build every driver and collect what the phone needs in one folder for a USB stick.
#   tools/pc/make_driver_folder.sh OUT_DIR
# The phone must be in Android, rooted, with USB debugging on. It is only read: Wi-Fi board file and
# the Wi-Fi and Bluetooth addresses. They stay in ~/garnet-phone-data (or $GARNET_DATA) and are
# reused next time. OUT_DIR holds your addresses and Qualcomm files: do not share it.
set -euo pipefail
umask 077
die() { echo "ERROR: $*" >&2; exit 1; }
[ $# = 1 ] || { sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 1; }
repo=$(cd "$(dirname "$0")/../.." && pwd)
out=$(realpath -m -- "$1")
data=${GARNET_DATA:-$HOME/garnet-phone-data}
case $repo in *[[:space:]]*) die "move the project to a folder without spaces: $repo" ;; esac
[ ! -e "$out" ] || die "$out exists; delete it or choose another folder"
python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))' || die "Python 3.11 or later is needed"
command -v cabextract >/dev/null || die "missing program: cabextract"

mkdir -p "$data"
board=$data/bd_n16g.bin
if [ ! -s "$board" ] || [ ! -s "$data/wifi_mac.txt" ] || [ ! -s "$data/bt_mac.txt" ]; then
  command -v adb >/dev/null || die "missing program: adb"
  serial=${GARNET_ADB_SERIAL:-$(adb devices | awk '$2 == "device" { print $1 }')}
  [ -n "$serial" ] && [ "$(wc -w <<<"$serial")" = 1 ] ||
    die "connect only your phone, in Android with USB debugging allowed (see: adb devices)"
  model=$(adb -s "$serial" shell getprop ro.product.device </dev/null | tr -d '\r')
  [ "$model" = garnet ] || die "this phone is '$model', not garnet"
  f=/vendor/firmware/adrastea/bd_n16g.bin
  sum=$(adb -s "$serial" shell -T "su -c sh" <<<"sha256sum $f" | cut -d' ' -f1) || die "no root access (allow it on the phone)"
  adb -s "$serial" shell -T "su -c sh" <<<"cat $f" > "$board.part"
  echo "$sum  $board.part" | sha256sum --quiet -c - || die "the Wi-Fi file did not copy correctly"
  mv "$board.part" "$board"
  python3 -I "$repo/tools/pc/provision_macs.py" --from-android --serial "$serial" --outdir "$data"
fi

bash "$repo/tools/kmdf_toolchain/setup.sh"
part=$out.part; rm -rf "$part"; mkdir -p "$part"
GARNET_WLAN_MAC=$(<"$data/wifi_mac.txt") GARNET_BT_MAC=$(<"$data/bt_mac.txt") \
  python3 "$repo/tools/qc-drivers/build.py" --firmware-dir "$data" --out-dir "$part/kit" > "$out.log" 2>&1 ||
  { tail -20 "$out.log" >&2; die "driver build failed; full log: $out.log"; }
for f in DRIVERS.cmd drivers_step.ps1 install-drivers.ps1 Install-GarnetAmssStats.ps1 Install-GarnetWlanMac.ps1 \
         REMOVE_DRIVERS.cmd remove_drivers.ps1 GARNET.cmd first_run.ps1 garnet_settings.ps1; do
  cp "$repo/tools/win/$f" "$part/"
done
mv "$part" "$out"
echo "OK: $(ls "$out/kit" | wc -l) driver packages. Copy this folder to the USB stick: $out"
