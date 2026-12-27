# KMDF ARM64 build + test-sign on Linux — feasibility

**Verdict: feasible.** Minimal KMDF 1.15 ARM64 `.sys` compiled, linked and embedded-signed
entirely on this Linux PC; no Windows build machine needed. PnP/INF catalog generation is
Windows-only (`Inf2Cat.exe` x86-only, no Linux equivalent found); the project instead installs
drivers with `New-FileCatalog`+`Set-AuthenticodeSignature` on-device over SSH (see AGENTS.md
Build/deploy). This toolchain underlies both `drivers/minipep` and `drivers/ft3683touch`.

## Toolchain
`clang`/`clang-cl`/`lld-link`/`llvm-lib`/`llvm-rc` 21.1.8, `openssl` 3.5.5. `osslsigncode` not
packaged; obtained via `apt-get download`+`dpkg-deb -x` (no sudo) into
`tools/kmdf_toolchain/osslsigncode-pkg/`.

## Setup from a clean clone
`wdk/` and `sdk/` are not tracked (Microsoft license terms apply to the downloads). Needs `curl`,
`unzip`, bash, clang/lld/llvm. `make_driver_folder.sh` runs this by itself (verified 2026-12-22 on a clean clone):
```bash
tools/kmdf_toolchain/setup.sh
```
`ft3683touch/build.sh` signs only when `SIGN_PFX` is set; that also needs `osslsigncode` (in
`tools/kmdf_toolchain/osslsigncode-pkg/`, see `SOURCES.txt`).

## Sources (URLs+SHA256 in `tools/kmdf_toolchain/SOURCES.txt`)
- `Microsoft.Windows.WDK.ARM64` NuGet 10.0.26100.1 (162MiB extracted): `km/ntddk.h`,
  `wdf/kmdf/1.15/wdf.h`, `Lib/.../km/ARM64/{ntoskrnl,hal,bufferoverflowfastfailk}.lib`,
  `Lib/wdf/kmdf/ARM64/1.15/{wdfldr,wdfdriverentry}.lib`.
- `Microsoft.Windows.SDK.CPP` 10.0.26100.1: only `shared/` headers kept (13MiB) for `sal.h`/
  `specstrings.h`/`driverspecs.h` (missing from WDK nupkg).
- `xwin` checked but unused (MSVC CRT+SDK only, no WDK/KMDF). EWDK ISO not needed.

## Linux case-sensitivity fixes (applied to extracted copies only)
`wdm.h`: `&##_variable`→`& _variable` (clang rejects token paste). Symlinks for case mismatches:
`DriverSpecs.h`→`driverspecs.h`; several kmdf 1.15 headers lowercased.

## Verified build (`tools/kmdf_toolchain/build.sh`)
Compile: `clang-cl --target=aarch64-pc-windows-msvc -m64 /kernel /nologo /c /Od /Z7 /D_ARM64_
/D_WIN64 ... /I`<wdk includes>` /Fohello.obj hello.c` — `/kernel` alone sufficient, no
`-mno-red-zone` needed. 59 SAL/intrinsic warnings, 0 errors.
Link: `lld-link /nologo /dll /driver /machine:arm64 /subsystem:native /entry:FxDriverEntry
/nodefaultlib /out:hello.sys hello.obj <ntoskrnl,hal,bufferoverflowfastfailk>.lib
<wdfldr,wdfdriverentry>.lib` → 7168B COFF-ARM64, `IMAGE_SUBSYSTEM_NATIVE`, entry `FxDriverEntry`,
imports `WDFLDR.SYS`. KMDF 1.15 drivers run fine on Windows 11 23H2 and 25H2 (build-old/run-new).

## WDDM miniport (links offline, never loaded)
Same toolchain, `drivers/garnet-wddm/build.sh` (private):
- `/DDXGKDDI_INTERFACE_VERSION=0xC004` for WDDM 2.7; the header default is 3.2. `/std:c11`, SDK `shared/` before WDK `shared/`.
- Link `displib`, `ntoskrnl`, `hal`, `bufferoverflowfastfailk`, and `libcntpr` last (cookie helpers that `displib` calls); entry `GsDriverEntry`.
- `ntifs.h` does not mix with `dispmprt.h`: declare what is missing by hand. Never use the mingw target: enum width differs.

## Signing (works locally)
```sh
openssl req -x509 -newkey rsa:2048 -keyout testcert.key -out testcert.cer -days 3650 -nodes \
  -subj "/CN=GARNET TEST SIGNING" -addext "extendedKeyUsage=codeSigning" \
  -addext "basicConstraints=critical,CA:FALSE" -addext "keyUsage=critical,digitalSignature"
openssl pkcs12 -export -out testcert.pfx -inkey testcert.key -in testcert.cer -passout pass:test123
osslsigncode sign -pkcs12 testcert.pfx -pass test123 -h sha256 -n "Garnet KMDF test driver" \
  -i "https://example.invalid" -in hello.sys -out hello-signed.sys
osslsigncode verify -in hello-signed.sys -CAfile testcert.cer   # "Signature verification: ok"
```

## Windows-side load (as used in practice)
Test-signing is ON (project decision). Copy signed `.sys` to `C:\drivers\<name>`, then
`New-FileCatalog`+`Set-AuthenticodeSignature` (cert in LocalMachine\My: `CN=GARNET TEST SIGNING 2020` on the
23H2 stick, `CN=Garnet Test Signing` on 25H2) + `pnputil /add-driver <inf> /install` for PnP devices (minipep, ft3683touch).
A plain non-PnP service (`sc create .../sc start`) also works for a quick smoke test and needs no
INF/catalog at all.

## Unknowns/limits
**UNVERIFIED:** exact `Wdf01000.sys` runtime binding and SI verification were not independently
replayed in this offline review; minipep/ft3683touch installation is operational evidence, not a
replacement for that check. Debug prints need KD/DbgView or registry/RAM breadcrumbs (see
`drivers/ft3683touch/INSTALL.md`). `test123` above is a throwaway example; certificate/PFX rules:
[`docs/DRIVER_KIT.md#signing`](../DRIVER_KIT.md#signing).
