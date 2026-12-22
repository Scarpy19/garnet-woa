#!/usr/bin/env bash
# Download and prepare the Microsoft headers and libraries used to build the drivers (about 200 MB).
# Safe to run again: does nothing when they are ready. Why each fix is needed: docs/informes/KMDF_TOOLCHAIN.md
set -euo pipefail
cd "$(dirname "$0")"
[ -e .ready ] && { echo "Toolchain ready"; exit 0; }
for t in curl unzip sha256sum clang-cl lld-link llvm-rc; do
  command -v "$t" >/dev/null || { echo "Missing program: $t (install curl unzip clang lld llvm)" >&2; exit 1; }
done
if [ -d wdk ] || [ -d sdk ]; then
  echo "tools/kmdf_toolchain/wdk or sdk exists but is not marked ready. Delete both and run again." >&2; exit 1
fi
tmp=$(mktemp -d ./setup.XXXXXX); trap 'rm -rf "$tmp"' EXIT
echo "Downloading Microsoft headers (about 200 MB)..."
n=https://api.nuget.org/v3-flatcontainer
curl -fsSLo "$tmp/wdk.nupkg" $n/microsoft.windows.wdk.arm64/10.0.26100.1/microsoft.windows.wdk.arm64.10.0.26100.1.nupkg
curl -fsSLo "$tmp/sdk.nupkg" $n/microsoft.windows.sdk.cpp/10.0.26100.1/microsoft.windows.sdk.cpp.10.0.26100.1.nupkg
(cd "$tmp" && sha256sum -c) <<'SUMS'
221f5fbd021623f7eb6926aadce07bfeda186c3c6293f6c901d9143e3f662a0c  wdk.nupkg
b4730a467a8f29145fc0136b2b3f626767e985f6aa6e32f1352953c38d6ff5d2  sdk.nupkg
SUMS
unzip -q "$tmp/wdk.nupkg" -d "$tmp/wdk"
unzip -q "$tmp/sdk.nupkg" 'c/Include/10.0.26100.0/shared/*' -d "$tmp/sdk"
sed -i 's/&##_variable/\& _variable/g' "$tmp/wdk/c/Include/10.0.26100.0/km/wdm.h"
ln -s driverspecs.h "$tmp/sdk/c/Include/10.0.26100.0/shared/DriverSpecs.h"
for h in WdfQueryInterface WdfWMI wdfDmaEnabler wdfDmaTransaction wdfCommonBuffer; do
  ln -s "${h,,}.h" "$tmp/wdk/c/Include/wdf/kmdf/1.15/$h.h"
done
mv "$tmp/wdk" wdk; mv "$tmp/sdk" sdk; touch .ready
echo "Toolchain ready"
