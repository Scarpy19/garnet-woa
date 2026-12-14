#!/bin/sh
set -eu
D=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
T=$D/../../tools/kmdf_toolchain
W=$T/wdk/c
S=$T/sdk/c
clang-cl --target=aarch64-pc-windows-msvc -m64 /kernel /nologo /c /O2 \
  /D_ARM64_ /D_WIN64 /D_M_ARM64=1 /DNT_TARGET_VERSION=0x0A00 /D_WIN32_WINNT=0x0A00 /DWINVER=0x0A00 /D_KERNEL_MODE_ ${CFLAGS_EXTRA:-} \
  /I"$W/Include/10.0.26100.0/km" /I"$W/Include/10.0.26100.0/km/crt" \
  /I"$S/Include/10.0.26100.0/shared" /I"$W/Include/10.0.26100.0/shared" /I"$W/Include/10.0.26100.0/um" \
  /Fo"$D/${OUT:-gpuccprobe}.obj" "$D/gpuccprobe.c"
lld-link /nologo /dll /driver /machine:arm64 /subsystem:native /entry:DriverEntry /nodefaultlib \
  /out:"$D/${OUT:-gpuccprobe}.sys" "$D/${OUT:-gpuccprobe}.obj" "$W/Lib/10.0.26100.0/km/ARM64/ntoskrnl.lib" "$W/Lib/10.0.26100.0/km/ARM64/hal.lib" \
  "$W/Lib/10.0.26100.0/km/ARM64/bufferoverflowfastfailk.lib"
