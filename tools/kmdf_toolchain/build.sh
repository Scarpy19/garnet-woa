#!/bin/sh
# Verified recipe: compile+link a minimal KMDF 1.15 ARM64 .sys on Linux, then embed-sign it.
# Run from this directory; requires the extracted wdk/ and sdk/ trees plus osslsigncode-pkg/.
set -eu
D=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
WDK=$D/wdk/c
SDK=$D/sdk/c
OSB=$D/osslsigncode-pkg/usr/bin/osslsigncode

clang-cl --target=aarch64-pc-windows-msvc -m64 /kernel /nologo /c /Od /Z7 \
  /D_ARM64_ /D_WIN64 /D_M_ARM64=1 \
  /DNT_TARGET_VERSION=0x0A00 /D_WIN32_WINNT=0x0A00 /DWINVER=0x0A00 /D_KERNEL_MODE_ \
  /I"$WDK/Include/10.0.26100.0/km" /I"$WDK/Include/10.0.26100.0/km/crt" \
  /I"$SDK/Include/10.0.26100.0/shared" /I"$WDK/Include/10.0.26100.0/shared" \
  /I"$WDK/Include/10.0.26100.0/um" /I"$WDK/Include/wdf/kmdf/1.15" \
  /Fo"$D/hello.obj" "$D/hello.c"

# /driver is a link-only option; clang-cl rejects it. /nodefaultlib removes the
# user-mode CRT defaults; bufferoverflowfastfailk.lib provides /GS + CFG symbols.
lld-link /nologo /dll /driver /machine:arm64 /subsystem:native /entry:FxDriverEntry \
  /nodefaultlib /out:"$D/hello.sys" "$D/hello.obj" \
  "$WDK/Lib/10.0.26100.0/km/ARM64/ntoskrnl.lib" \
  "$WDK/Lib/10.0.26100.0/km/ARM64/hal.lib" \
  "$WDK/Lib/10.0.26100.0/km/ARM64/bufferoverflowfastfailk.lib" \
  "$WDK/Lib/wdf/kmdf/ARM64/1.15/wdfldr.lib" \
  "$WDK/Lib/wdf/kmdf/ARM64/1.15/wdfdriverentry.lib"

# Regenerate a throwaway self-signed test cert (do not reuse outside a test PC).
openssl req -x509 -newkey rsa:2048 -keyout "$D/testcert.key" -out "$D/testcert.cer" \
  -days 3650 -nodes -subj "/CN=GARNET TEST SIGNING" \
  -addext "extendedKeyUsage=codeSigning" -addext "basicConstraints=critical,CA:FALSE" \
  -addext "keyUsage=critical,digitalSignature" 2>/dev/null
openssl pkcs12 -export -out "$D/testcert.pfx" -inkey "$D/testcert.key" \
  -in "$D/testcert.cer" -passout pass:test123 >/dev/null 2>&1
"$OSB" sign -pkcs12 "$D/testcert.pfx" -pass test123 -h sha256 \
  -n "Garnet KMDF test driver" -i "https://example.invalid" \
  -in "$D/hello.sys" -out "$D/hello-signed.sys"
"$OSB" verify -in "$D/hello-signed.sys" -CAfile "$D/testcert.cer"
