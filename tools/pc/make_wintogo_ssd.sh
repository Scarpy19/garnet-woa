#!/usr/bin/env bash
# Write Windows 11 ARM64 to a USB SSD from Linux (Windows To Go style). ERASES THE DISK.
# Method and limits: docs/REPLICATION_GUIDE.md, "Windows on a USB SSD from Linux".
set -euo pipefail

# BCD-SYS (GPL-3.0) does what bcdboot does. Pinned; its AppImage bundles its own dependencies.
BCDSYS_URL=https://github.com/jpz4085/BCD-SYS/releases/download/v2.4/bcd-sys-2.4-x86_64.AppImage
BCDSYS_SHA=54eaeb8808830055bb2ff006ed539cb495f97f141cfc0dbe803e75f7207e4a05
WIMLIB=${WIMLIB:-wimlib-imagex}

die() { echo "ERROR: $*" >&2; exit 1; }

list_usb() {
  local p
  for p in /dev/disk/by-id/usb-*; do
    [[ -e $p && $p != *-part[0-9]* ]] || continue
    echo "$p  $(lsblk -dnro SIZE "$p")  labels: $(lsblk -nro LABEL "$p" | xargs)"
  done
}

# Everything after the image is applied: boot files, BCD, offline settings, checks.
# $1 = mounted Windows, $2 = mounted ESP, $3 = locale, $4 = BCD-SYS AppImage
configure() {
  local win=$1 esp=$2 loc=$3 bcdsys=$4 bcd loader out k
  local cfg=$win/Windows/System32/config
  bcd=$esp/EFI/Microsoft/Boot/BCD

  # -s is essential: without it BCD-SYS adds a boot entry to this PC's firmware.
  "$bcdsys" --appimage-extract-and-run "$win" -s "$esp" -l "$loc"
  [[ -s $bcd ]] || die "BCD-SYS made no BCD"
  # BCD-SYS always names the fallback loader BOOTX64.efi; ARM64 firmware looks for bootaa64.efi.
  rm -f "$esp/EFI/BOOT/BOOTX64.efi"
  mkdir -p "$esp/EFI/BOOT"
  cp "$win/Windows/Boot/EFI/bootmgfw.efi" "$esp/EFI/BOOT/bootaa64.efi"

  loader=$(hivexregedit --export --unsafe-printable-strings "$bcd" '\Objects\{9dea862c-5cdd-4e70-acc1-f32b344d4795}\Elements\23000003' | grep -oiE '\{[0-9a-f-]{36}\}' | tail -1)
  [[ $loader =~ ^\{[0-9a-fA-F-]{36}\}$ && $loader != "{9dea862c-"* ]] || die "Windows entry not found in the BCD"
  # testsigning on (project drivers), recovery off, hypervisor off (clashes with the UEFI kernel patcher)
  hivexregedit --merge --prefix BCD "$bcd" <<EOF
Windows Registry Editor Version 5.00

[BCD\\Objects\\$loader\\Elements\\16000049]
"Element"=hex(3):01

[BCD\\Objects\\$loader\\Elements\\16000009]
"Element"=hex(3):00

[BCD\\Objects\\$loader\\Elements\\250000f0]
"Element"=hex(3):00,00,00,00,00,00,00,00
EOF

  # SanPolicy 4: internal disks stay offline, so Windows never writes to the phone's UFS.
  hivexregedit --merge --prefix SYSTEM "$cfg/SYSTEM" <<'EOF'
Windows Registry Editor Version 5.00

[SYSTEM\ControlSet001\Control]
"PortableOperatingSystem"=dword:00000001

[SYSTEM\ControlSet001\Services\partmgr\Parameters]
"SanPolicy"=dword:00000004

[SYSTEM\ControlSet001\Control\BitLocker]
"PreventDeviceEncryption"=dword:00000001

[SYSTEM\ControlSet001\Control\DeviceGuard]
"EnableVirtualizationBasedSecurity"=dword:00000000
EOF
  # First start with a local account: BypassNRO allows continuing without network,
  # HideOnlineAccountScreens hides the Microsoft sign-in page if there is network.
  hivexregedit --merge --prefix SOFTWARE "$cfg/SOFTWARE" <<'EOF'
Windows Registry Editor Version 5.00

[SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE]
"BypassNRO"=dword:00000001
EOF
  mkdir -p "$win/Windows/Panther"
  cat >"$win/Windows/Panther/unattend.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="arm64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <OOBE>
        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
      </OOBE>
    </component>
  </settings>
</unattend>
EOF

  # Read back
  [[ $(od -An -tx2 -j $(( $(od -An -tu4 -j60 -N4 "$esp/EFI/BOOT/bootaa64.efi") + 4 )) -N2 "$esp/EFI/BOOT/bootaa64.efi" | tr -d ' ') == aa64 ]] || die "bootaa64.efi is not ARM64"
  out=$(hivexregedit --export "$bcd" "\\Objects\\$loader\\Elements")
  for k in 16000049 16000009 250000f0 11000001 21000001; do grep -q "\\\\$k\]" <<<"$out" || die "BCD element $k missing"; done
  out=$(hivexregedit --export "$cfg/SYSTEM" '\ControlSet001\Services\partmgr\Parameters')
  grep -q '"SanPolicy"=dword:00000004' <<<"$out" || die "SanPolicy not set"
  out=$(hivexregedit --export "$cfg/SYSTEM" '\ControlSet001\Control\BitLocker')
  grep -q '"PreventDeviceEncryption"=dword:00000001' <<<"$out" || die "BitLocker setting not set"
  out=$(hivexregedit --export "$cfg/SOFTWARE" '\Microsoft\Windows\CurrentVersion\OOBE')
  grep -q '"BypassNRO"=dword:00000001' <<<"$out" || die "BypassNRO not set"
}

check_target() {
  [[ $TARGET == /dev/disk/by-id/usb-* && $TARGET != *-part[0-9]* && -b $TARGET ]] || die "use a whole disk path: /dev/disk/by-id/usb-..."
  DISK=$(readlink -f "$TARGET")
  [[ $(lsblk -dnro TYPE "$DISK") == disk && $(lsblk -dnro TRAN "$DISK") == usb ]] || die "$DISK is not a USB disk"
  [[ -z $(lsblk -nro MOUNTPOINTS "$DISK" | tr -d '[:space:]') ]] || die "$DISK is in use: unmount its partitions first"
  (( $(lsblk -bdnro SIZE "$DISK") >= 60000000000 )) || die "$DISK is smaller than 60 GB"
}

cleanup() {
  set +e
  [[ -n ${TMP:-} ]] || return
  umount "$TMP/esp" "$TMP/win" "$TMP/iso" 2>/dev/null
  rm -f "$TMP/bcd-sys"; rmdir "$TMP/esp" "$TMP/win" "$TMP/iso" "$TMP" 2>/dev/null
}

main() {
  EDITION="Windows 11 Pro"; LOC=en-gb
  while [[ ${1:-} == --* ]]; do
    case $1 in
      --edition) EDITION=${2:?}; shift 2;;
      --locale) LOC=${2:?}; shift 2;;
      *) break;;
    esac
  done
  if (($# != 2)); then
    echo "Usage: sudo $0 [--edition 'Windows 11 Pro'] [--locale en-gb] IMAGE.iso|.wim|.esd /dev/disk/by-id/usb-..."
    list_usb; exit 2
  fi
  local image=$1 wim=$1 c answer info
  TARGET=$2
  ((EUID == 0)) || die "run with sudo"
  [[ -r $image ]] || die "cannot read $image"
  for c in "$WIMLIB" ntfs-3g mkfs.ntfs mkfs.fat sgdisk hivexregedit curl; do
    command -v "$c" >/dev/null || die "$c missing. Debian/Ubuntu: apt install wimtools ntfs-3g gdisk dosfstools libwin-hivex-perl curl"
  done
  check_target

  TMP=$(mktemp -d); trap cleanup EXIT
  mkdir "$TMP/iso" "$TMP/win" "$TMP/esp"
  if [[ ${image,,} == *.iso ]]; then
    mount -o ro,loop "$image" "$TMP/iso"
    wim=$(find "$TMP/iso/sources" -maxdepth 1 -iname 'install.wim' -o -maxdepth 1 -iname 'install.esd' | head -1)
    [[ -n $wim ]] || die "no install.wim or install.esd in the ISO"
  fi
  info=$("$WIMLIB" info "$wim" "$EDITION") || { "$WIMLIB" info "$wim" | grep '^Name:'; die "edition '$EDITION' not in the image"; }
  grep -qE '^Architecture: +ARM64' <<<"$info" || die "the image is not ARM64"
  curl -fsSL -o "$TMP/bcd-sys" "$BCDSYS_URL"
  echo "$BCDSYS_SHA  $TMP/bcd-sys" | sha256sum -c --quiet || die "BCD-SYS hash mismatch"
  chmod +x "$TMP/bcd-sys"

  grep -E '^(Name|Build|Service Pack Build|Default Language):' <<<"$info"
  echo "Target: $TARGET"
  lsblk -o NAME,SIZE,VENDOR,MODEL,SERIAL,FSTYPE,LABEL "$DISK"
  read -r -p "ALL DATA on this disk will be lost. Type ERASE to continue: " answer </dev/tty
  [[ $answer == ERASE ]] || die "cancelled"
  local before=$DISK; check_target; [[ $DISK == "$before" ]] || die "the target changed"

  sgdisk -Z "$DISK" >/dev/null
  sgdisk -n1:0:+300M -t1:ef00 -n2:0:+16M -t2:0c01 -n3:0:0 -t3:0700 "$DISK" >/dev/null
  udevadm settle; sleep 1
  local p1=$TARGET-part1 p3=$TARGET-part3
  [[ -b $p1 && -b $p3 ]] || die "new partitions did not appear"
  mkfs.fat -F32 -n ESP "$p1" >/dev/null
  mkfs.ntfs -f -L Windows "$p3" >/dev/null
  udevadm settle; sleep 3
  # The desktop may mount new volumes by itself; wimlib needs the partition unmounted.
  for c in "$p1" "$p3"; do while findmnt -S "$(readlink -f "$c")" >/dev/null; do umount "$(readlink -f "$c")"; done; done

  "$WIMLIB" apply "$wim" "$EDITION" "$(readlink -f "$p3")"
  mount -t ntfs-3g "$(readlink -f "$p3")" "$TMP/win"
  mount -t vfat "$(readlink -f "$p1")" "$TMP/esp"
  configure "$TMP/win" "$TMP/esp" "$LOC" "$TMP/bcd-sys"
  echo "Writing pending data, wait..."
  sync
  umount "$TMP/esp"; umount "$TMP/win"
  echo "OK: Windows is on $TARGET. Safe to unplug."
}

# Sourcing the file gives access to configure() for tests.
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
