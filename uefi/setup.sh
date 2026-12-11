#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  echo "usage: $0 NEW_CHECKOUT_DIRECTORY" >&2
  exit 2
fi
here=$(cd -- "$(dirname -- "$0")" && pwd)
dest=$1
[[ ! -e "$dest" ]] || { echo "destination exists: $dest" >&2; exit 1; }
for tool in git python3 iasl; do command -v "$tool" >/dev/null; done

git clone https://github.com/Project-Silicium/Mu-Silicium.git "$dest"
dest=$(cd -- "$dest" && pwd)
git -C "$dest" checkout --detach 6b3d90b79e191e08171bfedd3980234a7e49d340
git -C "$dest" submodule update --init --recursive --jobs 8
for repo in Mu-Silicium Mu_Basecore Binaries; do
  dir=$dest
  [[ $repo == Mu-Silicium ]] || dir=$dest/$repo
  for patch in "$here/patches/$repo/"*.patch; do
    [[ -f $patch ]] || { echo "missing patches for $repo" >&2; exit 1; }
    git -C "$dir" apply --check "$patch"
    git -C "$dir" apply "$patch"
  done
done
python3 "$here/patch-usb-host.py" "$dest/Binaries/garnet/QcomPkg/Drivers/UsbConfigDxe/UsbConfigDxe.efi"
python3 "$here/patch-usb-host.py" "$dest/Binaries/garnet/QcomPkg/Drivers/XhciPciEmulationDxe/XhciPciEmulationDxe.efi" "$here/xhci-emul.json"
acpi=$dest/Silicium-ACPI/Platforms/Xiaomi/garnet
mkdir -p "$acpi"
cp "$here/acpi/"{DSDT.usb5.dsl,GTDT.dsl,PPTT.dsl,AcpiTables.inf} "$acpi/"
(
  cd "$acpi"
  iasl DSDT.usb5.dsl
  iasl GTDT.dsl
  iasl PPTT.dsl
)
(cd "$acpi" && sha256sum -c "$here/acpi/DSDT.usb5.sha256")
python3 "$here/acpi/prepare-tables.py" "$dest/Silicium-ACPI" "$acpi"
