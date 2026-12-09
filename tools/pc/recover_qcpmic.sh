#!/usr/bin/env bash
# recover_qcpmic.sh - ONE-TIME offline recovery (user-approved exception, qcpmic patch only).
# Restores the original qcpmic7280.sys from qcpmic7280.sys.orig on the Windows USB stick
# (SanDisk 0781:5591) when patched Windows no longer boots. Plug the stick into the PC; the phone
# must NOT be attached as storage. Only touches that one file.
# Usage: sudo tools/pc/recover_qcpmic.sh            # inspect + print plan (read-only mount)
#        sudo tools/pc/recover_qcpmic.sh --yes      # do it
#        add --force-dirty to pass ntfs3 'force' if the volume is marked dirty
set -euo pipefail
ORIG_SHA=541b974b313654458e38c052a2c98b2fb26d646d08cf6843c3f95383483aaabd
VID=0781 PID=5591
YES=0 FORCE=0
for a in "$@"; do case "$a" in --yes) YES=1;; --force-dirty) FORCE=1;; *) echo "unknown arg $a"; exit 2;; esac; done
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)"; exit 1; }

prop() { udevadm info --query=property --name="$1" | sed -n "s/^$2=//p"; }

# 1. find exactly one whole disk that is the SanDisk USB stick
disks=()
for d in $(lsblk -dnpo NAME,TYPE | awk '$2=="disk"{print $1}'); do
  [ "$(prop "$d" ID_BUS)" = usb ] || continue
  [ "$(prop "$d" ID_VENDOR_ID)" = "$VID" ] && [ "$(prop "$d" ID_MODEL_ID)" = "$PID" ] && disks+=("$d")
done
lsblk -fpo NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS
[ "${#disks[@]}" = 1 ] || { echo "REFUSE: need exactly one USB disk $VID:$PID, found ${#disks[@]}"; exit 1; }
DISK=${disks[0]}
echo "USB stick: $DISK ($(prop "$DISK" ID_VENDOR) $(prop "$DISK" ID_MODEL) serial $(prop "$DISK" ID_SERIAL_SHORT))"

# 2. NTFS partitions of that disk only; locate the backup read-only
MNT=$(mktemp -d /tmp/qcpmic_recover.XXXXXX)
trap 'mountpoint -q "$MNT" && umount "$MNT"; rmdir "$MNT" 2>/dev/null || true' EXIT
PART="" ORIG=""
for p in $(lsblk -lnpo NAME,FSTYPE "$DISK" | awk '$2=="ntfs"{print $1}'); do
  [ "$p" = "$DISK" ] && continue
  [ -z "$(lsblk -no MOUNTPOINTS "$p" | tr -d '[:space:]')" ] || { echo "REFUSE: $p is mounted; unmount it first"; exit 1; }
  mount -t ntfs3 -o ro "$p" "$MNT" || continue
  f=$(find "$MNT" -maxdepth 6 -ipath "$MNT/windows/system32/driverstore/filerepository/qcpmic7280.inf_arm64_*/qcpmic7280.sys.orig" 2>/dev/null || true)
  if [ -n "$f" ]; then
    [ "$(printf '%s\n' "$f" | wc -l)" = 1 ] || { echo "REFUSE: several .orig found:"; echo "$f"; exit 1; }
    PART=$p; ORIG=${f#"$MNT"/}; break
  fi
  umount "$MNT"
done
[ -n "$PART" ] || { echo "REFUSE: no qcpmic7280.sys.orig found on $DISK"; exit 1; }
TGT=$(dirname "$ORIG")/qcpmic7280.sys
echo "Partition: $PART"
echo "Backup:    $ORIG  sha256 $(sha256sum "$MNT/$ORIG" | cut -d' ' -f1)"
echo "Current:   $TGT  sha256 $( [ -f "$MNT/$TGT" ] && sha256sum "$MNT/$TGT" | cut -d' ' -f1 || echo MISSING)"
[ "$(sha256sum "$MNT/$ORIG" | cut -d' ' -f1)" = "$ORIG_SHA" ] || { echo "REFUSE: backup hash != $ORIG_SHA"; exit 1; }
echo "PLAN: remount $PART rw (ntfs3), copy backup over $TGT, verify, sync, umount."
umount "$MNT"
[ "$YES" = 1 ] || { echo "Dry run. Re-run with --yes to apply."; exit 0; }

# 3. apply
OPTS=rw; [ "$FORCE" = 1 ] && OPTS=rw,force
mount -t ntfs3 -o "$OPTS" "$PART" "$MNT" || { echo "rw mount failed (dirty volume? try --force-dirty)"; exit 1; }
cp -f "$MNT/$ORIG" "$MNT/$TGT"
sync
NEW=$(sha256sum "$MNT/$TGT" | cut -d' ' -f1)
echo "After:     $TGT  sha256 $NEW"
umount "$MNT"; sync
[ "$NEW" = "$ORIG_SHA" ] && echo "OK: original qcpmic7280.sys restored. Boot Windows normally." || { echo "ERROR: hash mismatch after copy"; exit 1; }
