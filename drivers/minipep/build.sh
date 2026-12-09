#!/bin/sh
# Build garnetminipep.sys (KMDF 1.15, ARM64) with the verified Linux toolchain.
# Adapted from tools/kmdf_toolchain/build.sh; no device access, no network.
set -eu
D=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
T=$D/../../tools/kmdf_toolchain
WDK=$T/wdk/c
SDK=$T/sdk/c

clang-cl --target=aarch64-pc-windows-msvc -m64 /kernel /nologo /c /Od /Z7 \
  /D_ARM64_ /D_WIN64 /D_M_ARM64=1 \
  /DNT_TARGET_VERSION=0x0A00 /D_WIN32_WINNT=0x0A00 /DWINVER=0x0A00 /D_KERNEL_MODE_ \
  /I"$WDK/Include/10.0.26100.0/km" /I"$WDK/Include/10.0.26100.0/km/crt" \
  /I"$SDK/Include/10.0.26100.0/shared" /I"$WDK/Include/10.0.26100.0/shared" \
  /I"$WDK/Include/10.0.26100.0/um" /I"$WDK/Include/wdf/kmdf/1.15" \
  /Fo"$D/minipep.obj" "$D/minipep.c"

lld-link /nologo /dll /driver /machine:arm64 /subsystem:native /entry:FxDriverEntry \
  /nodefaultlib /out:"$D/minipep-unsigned.sys" "$D/minipep.obj" \
  "$WDK/Lib/10.0.26100.0/km/ARM64/ntoskrnl.lib" \
  "$WDK/Lib/10.0.26100.0/km/ARM64/hal.lib" \
  "$WDK/Lib/10.0.26100.0/km/ARM64/bufferoverflowfastfailk.lib" \
  "$WDK/Lib/wdf/kmdf/ARM64/1.15/wdfldr.lib" \
  "$WDK/Lib/wdf/kmdf/ARM64/1.15/wdfdriverentry.lib"

echo "Built unsigned driver: $D/minipep-unsigned.sys"
