#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 [--sha256 HASH] ISO /dev/disk/by-id/usb-..."
  echo "       $0 [--list]"
}

list_usb() {
  for path in /dev/disk/by-id/usb-*; do
    [[ -L $path && $path != *-part[0-9]* ]] || continue
    d=$(readlink -f "$path")
    [[ $(lsblk -dnro TYPE "$d") == disk ]] || continue
    [[ $(udevadm info -q property -n "$d" | sed -n 's/^ID_BUS=//p') == usb ]] || continue
    printf '%s\t' "$path"
    lsblk -dno SIZE,MODEL "$d" | tr '\n' ' '
    lsblk -lno LABEL "$d" | awk 'NF{if (n++) printf ","; printf "%s", $0} END{print ""}'
  done
}

if (($# == 0)) || [[ ${1:-} == --list ]]; then usage; list_usb; exit 0; fi
EXPECTED=""
if [[ ${1:-} == --sha256 ]]; then
  (($# == 4)) || { usage >&2; exit 2; }
  EXPECTED=${2,,}; shift 2
fi
(($# == 2)) || { usage >&2; exit 2; }
ISO=$(realpath -- "$1")
TARGET=$2
[[ -f $ISO && -r $ISO ]] || { echo "REFUSE: ISO is not readable"; exit 1; }
[[ $EXPECTED == "" || $EXPECTED =~ ^[0-9a-f]{64}$ ]] || { echo "REFUSE: invalid SHA-256"; exit 1; }

need=(udisksctl gdbus udevadm lsblk losetup rsync sha256sum find awk sed readlink grep stat findmnt swapon head tail tr sleep)
missing=()
for c in "${need[@]}" mkfs.vfat mkfs.ntfs; do command -v "$c" >/dev/null || missing+=("$c"); done
((${#missing[@]} == 0)) || { echo "Missing: ${missing[*]} (packages: udisks2, udev, util-linux, rsync, coreutils, dosfstools, ntfs-3g)"; exit 1; }

created_loops=()
created_mounts=()
cleanup() {
  local x
  for x in "${created_mounts[@]}"; do udisksctl unmount -b "$x" >/dev/null 2>&1 || true; done
  for ((x=${#created_loops[@]}-1; x>=0; x--)); do udisksctl loop-delete -b "${created_loops[x]}" >/dev/null 2>&1 || true; done
}
trap cleanup EXIT

loops_before=$(losetup -ln -O NAME)
hash=$(sha256sum "$ISO" | awk '{print $1}')
if [[ -n $EXPECTED && $hash != "$EXPECTED" ]]; then echo "REFUSE: ISO SHA-256 mismatch ($hash)"; exit 1; fi
loop=$(udisksctl loop-setup -r -f "$ISO" | sed -n 's/.* as \(\/dev\/loop[0-9]*\).*/\1/p')
[[ -n $loop ]] || { echo "REFUSE: could not set up ISO loop"; exit 1; }
if ! grep -Fxq "$loop" <<<"$loops_before"; then created_loops+=("$loop"); fi
if [[ -z $(lsblk -dnro MOUNTPOINTS "$loop") ]]; then
  udisksctl mount -b "$loop" >/dev/null
  created_mounts+=("$loop")
fi
iso_mount=$(lsblk -dnro MOUNTPOINTS "$loop")
[[ -n $iso_mount ]] || { echo "REFUSE: could not mount ISO"; exit 1; }
iso_mount=$(realpath "$iso_mount")
[[ -f $iso_mount/efi/boot/bootaa64.efi && -f $iso_mount/sources/boot.wim ]] || { echo "REFUSE: missing ARM64 EFI boot or sources/boot.wim"; exit 1; }
[[ -f $iso_mount/sources/install.wim || -f $iso_mount/sources/install.esd ]] || { echo "REFUSE: missing sources/install.wim or install.esd"; exit 1; }
echo "ISO SHA-256: $hash"
total=$(stat -c %s "$ISO")
noninstall=0
while IFS= read -r -d '' f; do
  rel=${f#"$iso_mount"/}
  [[ $rel == sources/* && $rel != sources/boot.wim ]] && continue
  size=$(stat -c %s "$f")
  ((size <= 4294967295)) || { echo "REFUSE: WINBOOT file exceeds FAT32 limit: $rel"; exit 1; }
  noninstall=$((noninstall + size))
done < <(find "$iso_mount" -type f -print0)
((noninstall <= 2147483648)) || { echo "REFUSE: WINBOOT content exceeds 2 GiB"; exit 1; }

test_loop=0
if [[ ${GARNET_TEST_LOOP_TARGET:-} == 1 && $TARGET =~ ^/dev/loop[0-9]+$ ]]; then test_loop=1; fi
disk=""
check_target() {
  if ((test_loop)); then
    [[ $(lsblk -dnro TYPE "$TARGET") == loop ]] || { echo "REFUSE: test target is not a loop device"; exit 1; }
  else
    [[ $TARGET == /dev/disk/by-id/usb-* && -L $TARGET ]] || { echo "REFUSE: use a /dev/disk/by-id/usb-* whole-disk path"; exit 1; }
    [[ $(lsblk -dnro TYPE "$TARGET") == disk && $(udevadm info -q property -n "$TARGET" | sed -n 's/^ID_BUS=//p') == usb ]] || { echo "REFUSE: target is not a USB whole disk"; exit 1; }
  fi
  disk=$(readlink -f "$TARGET")
  [[ $(lsblk -dnro TYPE "$disk") == disk || $test_loop == 1 ]] || { echo "REFUSE: target is not a whole disk"; exit 1; }
  [[ $disk != "$loop" ]] || { echo "REFUSE: target is the ISO loop"; exit 1; }
  while IFS= read -r p; do
    while IFS= read -r mp; do
      [[ -z $mp ]] && continue
      echo "REFUSE: target has mounted $mp; unmount it"
      exit 1
    done < <(findmnt -rn -S "$p" -o TARGET)
    if swapon --noheadings --show=NAME | grep -Fxq "$p"; then
      echo "REFUSE: target has active swap $p; disable it"
      exit 1
    fi
  done < <(lsblk -lnpo NAME "$disk")
  iso_src=$(findmnt -nro SOURCE -T "$ISO" | sed 's/\[.*$//')
  if [[ $iso_src == /dev/* ]] && lsblk -srnpo NAME "$iso_src" | grep -Fxq "$disk"; then
    echo "REFUSE: target holds the ISO"
    exit 1
  fi
  bytes=$(lsblk -bdnro SIZE "$disk")
  ((bytes >= total + 2147483648 + 1073741824)) || { echo "REFUSE: target too small"; exit 1; }
}

show_target() {
  echo "Target: $TARGET"
  udevadm info -q property -n "$disk" | grep -E '^(ID_MODEL=|ID_SERIAL=|ID_BUS=)' || true
  lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS "$disk"
}
check_target
show_target
[[ -t 0 ]] || { echo "REFUSE: confirmation requires a tty"; exit 1; }
read -r -p "Type ERASE to destroy this disk: " answer </dev/tty
[[ $answer == ERASE ]] || { echo "Cancelled"; exit 1; }

check_target
obj="/org/freedesktop/UDisks2/block_devices/$(basename "$disk")"
gcall=(gdbus call --system --timeout 300 --dest org.freedesktop.UDisks2 --object-path "$obj")
"${gcall[@]}" --method org.freedesktop.UDisks2.Block.Format gpt '{}'
udevadm settle
create_partition() {
  local fs=$1 label=$2; shift 2
  if "${gcall[@]}" --method org.freedesktop.UDisks2.PartitionTable.CreatePartitionAndFormat "$@"; then return; fi
  udevadm settle
  local p
  p=$(while IFS= read -r part; do [[ $(lsblk -dnro LABEL "$part") == "$label" ]] && { echo "$part"; break; }; done < <(lsblk -lnpo NAME "$disk" | tail -n +2))
  [[ -n $p && $(lsblk -dnro FSTYPE "$p") == "$fs" && $(lsblk -dnro LABEL "$p") == "$label" ]] || return 1
  echo "UDisks reported an error after creating $p; verified $fs label $label"
}
create_partition vfat WINBOOT 1048576 2147483648 ebd0a0a2-b9e5-4433-87c0-68b6b72699c7 WINBOOT '{}' vfat "{'label':<'WINBOOT'>}"
udevadm settle
create_partition ntfs WINFILES 2148532224 0 ebd0a0a2-b9e5-4433-87c0-68b6b72699c7 WINFILES '{}' ntfs "{'label':<'WINFILES'>}"
udevadm settle
bootpart=""
filespart=""
while IFS= read -r p; do
  case $(lsblk -dnro LABEL "$p") in
    WINBOOT) bootpart=$p ;;
    WINFILES) filespart=$p ;;
  esac
done < <(lsblk -lnpo NAME "$disk" | tail -n +2)
[[ -n $bootpart && -n $filespart ]] || { echo "ERROR: expected WINBOOT and WINFILES partitions"; exit 1; }
track_mount() {
  local p=$1 x
  for x in "${created_mounts[@]}"; do [[ $x == "$p" ]] && return; done
  created_mounts+=("$p")
}
unmount_part() {
  local p=$1 x
  if findmnt -rn -S "$p" >/dev/null; then udisksctl unmount -b "$p"; fi
  for x in "${!created_mounts[@]}"; do [[ ${created_mounts[x]} == "$p" ]] && unset 'created_mounts[x]'; done
  return 0
}
mount_part() {
  local p=$1 ro=${2:-} m opts
  m=$(findmnt -nro TARGET -S "$p" | head -n1 || true)
  if [[ -z $m ]]; then
    if [[ $ro == ro ]]; then
      udisksctl mount -o ro -b "$p" >/dev/null 2>&1 || true
    else
      udisksctl mount -b "$p" >/dev/null 2>&1 || true
    fi
    track_mount "$p"
    m=$(findmnt -nro TARGET -S "$p" | head -n1 || true)
  fi
  [[ -n $m ]] || { echo "ERROR: failed to mount $p"; return 1; }
  track_mount "$p"
  if [[ $ro == ro ]]; then
    for attempt in 1 2; do
      opts=$(findmnt -nro OPTIONS -S "$p" | head -n1 || true)
      [[ ,$opts, == *,ro,* ]] && break
      udisksctl unmount -b "$p" >/dev/null 2>&1 || true
      udisksctl mount -o ro -b "$p" >/dev/null 2>&1 || true
      sleep 1
      m=$(findmnt -nro TARGET -S "$p" | head -n1 || true)
    done
    opts=$(findmnt -nro OPTIONS -S "$p" | head -n1 || true)
    [[ ,$opts, == *,ro,* ]] || { echo "ERROR: $p is not mounted read-only"; return 1; }
  fi
  MOUNT_PATH=$m
}
mount_part "$bootpart"; b=$MOUNT_PATH
mount_part "$filespart"; f=$MOUNT_PATH
# Setup uses the drive holding its own SetupHost.exe as media; WINBOOT must not have it.
winboot_filter=(--include='/sources/' --include='/sources/boot.wim' --exclude='/sources/***')
rsync -r "${winboot_filter[@]}" "$iso_mount/" "$b/"
rsync -r "$iso_mount/" "$f/"
sync
mount_part "$bootpart" ro; b=$MOUNT_PATH
mount_part "$filespart" ro; f=$MOUNT_PATH
if find "$b/sources" -mindepth 1 -maxdepth 1 ! -name boot.wim -print -quit | grep -q .; then
  echo "ERROR: unexpected file in WINBOOT/sources"; exit 1
fi
[[ -f $b/sources/boot.wim ]] || { echo "ERROR: WINBOOT/sources/boot.wim missing"; exit 1; }
for args in "winboot" "winfiles"; do
  if [[ $args == winboot ]]; then filter=("${winboot_filter[@]}"); dst=$b; else filter=(); dst=$f; fi
  if ! output=$(rsync -rcn --delete -i "${filter[@]}" "$iso_mount/" "$dst/"); then
    echo "ERROR: $args verification rsync failed"; exit 1
  fi
  [[ -z $output ]] || { echo "ERROR: $args verification found differences:"; printf '%s\n' "$output"; exit 1; }
done
unmount_part "$bootpart"
unmount_part "$filespart"
if (( ! test_loop )); then udisksctl power-off -b "$disk"; fi
echo "OK: installer USB created and verified."
