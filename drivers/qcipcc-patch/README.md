# qcipcc-patch — qcipcc8280.sys IPCC MMIO base for garnet

## Status
**New install: use the [driver kit](../../docs/DRIVER_KIT.md#qcpmic-and-qcipcc)**, which ships this patch (client24 variant) as a normal package (OBSERVED on 25H2, 2026-12-22). The manual install and rollback below are the 23H2 record.
On 23H2: `oem15.inf`, **works on G57/G59**. OBSERVED = bytes/disassembly + runtime;
INFERRED = runtime effect; UNKNOWN = remaining unverified paths.
Register/offset inventory: `docs/informes/WIN_BATTERY.md`.

## Why
`qcipcc8280.sys` 1.0.4195.6500 hard-codes its `MmMapIoSpaceEx` region to
SC8280XP physical `0x400000`, length `0xfd000`, and computes every IPCC register
address as `mapped_va + ((8 + client*0x40)<<12) + reg` (static index `8` comes from
`.data+0xEC`). Client 0 therefore lands at `mapped_va+0x8000`. Garnet's IPCC is
`0x0ED18000` (DT, size `0x1000`); mapping `0x0ED10000`/`0x9000` puts client 0 at
the right page without touching ACPI `_CRS`. The original mapping probe reads
`mapped_va+0xfc000`, outside any `0x9000` mapping, so it must be skipped.

## Hashes
| File | sha256 |
|---|---|
| `qcipcc8280.sys` **original** (from the [8280 QRD CAB](../../docs/DRIVER_KIT.md#manual-source-downloads)) | `bce9d92de4e0af4e3fbe80f66d3d8e2be4191bac5d165e273408212aa30b3502` |
| `qcipcc8280.sys` **patched unsigned** (`out/`, PE checksum `0x16680`, size `0x6800`) | `12dfec1da20545f0a048868e86d6e297f74d6a21071ec5c536ac08228dde1000` |
| `qcipcc8280.sys` **signed + staged** (2026-11-29, oem15.inf) | `c7227650532845d05012edb623281ccdb650c9391d92deb057917e68747d2ca4` |
| staged INF (original with `DriverVer` `6500`→`6501`) | `3366cf49e002a6c76613775f3ab8bc20b2487102d521e84a1d54cf84def24c60` |
| staged catalog (v2.0, INF+SYS) | `a5c1dc226ee908b6a0948b6404b584d96a5450794d99effcba50e8b93b5f3349` |

Output lives only in `drivers/qcipcc-patch/out/` (0700, gitignored). Never commit
or redistribute the Qualcomm binary; ship only `tools/pc/patch_qcipcc.py`.

## Patch bytes (all in original file coordinates)
| File off | RVA | OLD | NEW | Effect |
|---|---|---|---|---|
| `0x397C` | `0x457C` | `a9010035` | `0d000014` | `cbnz w9,0x45b0` → `b 0x45b0`: skip probe read at `base+0xfc000`, force `x10=1` (all 4 client "ready" flags set) |
| `0x3A00` | `0x4600` | `00d00f00` | `00900000` | `MmMapIoSpaceEx` length `0xFD000` → `0x9000` |
| `0x4EF0` | `0x70F0` | `0000400000000000` | `0000d10e00000000` | `MmMapIoSpaceEx` phys `0x400000` → `0x0ED10000` |

SecurityDir (`0x190`) zeroed and file truncated at `0x6800` (old Authenticode);
PE checksum at `0x140` recomputed. `python3 -I tools/pc/patch_qcipcc.py` refuses a
wrong original sha256, wrong old bytes, wrong PE headers, or an output path outside
`out/`.

## MMIO offsets reached (client 0 = GSIV `0x105`, the one on garnet)
All within `base+0x8000..+0x8FFF` with `base=0x0ED10000`:
`+0x8008` mask/ack bit31 (ISR `0x140002ac0`, init `0x1400043e0`),
`+0x800C` SEND_ID `client<<16|signal` (TX `0x14000366c`),
`+0x8010` RECV_ID (DPC `0x140003b40`, drain `0x1400039ec`),
`+0x8014/+0x8018` TX variant/clear (`0x140003fb8`, `0x140004218`),
`+0x801C` signal clear (DPC `0x140003b90`),
`+0x8800..+0x8858` 23-word pending bitmap scan (`0x140003870`).
Outside the page, **not exercised on garnet** unless those interrupts/callbacks
exist: client 1/2/3 blocks at `+0x48000/+0x88000/+0xC8008…`; the removed probe at
`+0xFC000`. Expected value at `+0x8010` idle is `0xFFFFFFFF`.

## Verify (PC, static)
```sh
# ORIG = directory with the extracted CAB
python3 -I tools/pc/patch_qcipcc.py "$ORIG/qcipcc8280.sys" \
  drivers/qcipcc-patch/out/qcipcc8280.sys \
  --expect-sha256 bce9d92de4e0af4e3fbe80f66d3d8e2be4191bac5d165e273408212aa30b3502
sha256sum drivers/qcipcc-patch/out/qcipcc8280.sys   # 12dfec1d…8dde1000
llvm-objdump -d --start-address=0x140004578 --stop-address=0x1400045b8 \
  drivers/qcipcc-patch/out/qcipcc8280.sys           # b 0x1400045b0
```
Wrong-hash input aborts before writing. Re-running overwrites `out/` only.

## Sign and install (from running Windows 23H2 ARM64; elevated PowerShell)
Prereq: `bcdedit /set testsigning on` (reboot if off); your own test code-signing
cert in `LocalMachine\My`, `Root`, `TrustedPublisher` (see
`drivers/minipep/INSTALL.md`). Windows RTC lags: test cert needs an old NotBefore.
```powershell
$stage = 'C:\drivers\qcipcc-patch'
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item qcipcc8280.sys, qcipcc8280.inf "$stage\"
$cert = Get-Item Cert:\LocalMachine\My\YOUR_THUMBPRINT
Set-AuthenticodeSignature "$stage\qcipcc8280.sys" $cert -HashAlgorithm SHA256
New-FileCatalog -Path $stage -CatalogFilePath "$stage\qcipcc8280.cat" -CatalogVersion 2.0
Set-AuthenticodeSignature "$stage\qcipcc8280.cat" $cert -HashAlgorithm SHA256
(Get-AuthenticodeSignature "$stage\qcipcc8280.sys").Status   # must be Valid
pnputil /add-driver "$stage\qcipcc8280.inf" /install
pnputil /enum-devices /deviceid 'ACPI\QCOM06C2' /drivers
```
The INF binds `ACPI\QCOM06C2`, boot-start service `qcipcc`. `pnputil` may keep the
already-bound original binary: the authoritative image is the service `ImagePath`.
Record `HKLM:\SYSTEM\CurrentControlSet\Services\qcipcc\ImagePath`, back up that
file, then replace it with the signed copy (takeown/icacls on the DriverStore dir;
rename original → `.orig`, copy signed in, `Write-VolumeCache C`), verify
`Get-AuthenticodeSignature` + sha256 at the destination, then reboot. No offline
DISM, no restore points.

## Verify (device)
`pnputil /enum-devices /deviceid 'ACPI\QCOM06C2'` shows the driver with no Code 10;
service `ImagePath` file sha256 = signed hash; no WHEA/interrupt storm in Event
Viewer. If IPCC still storms, revert (below) before further debugging.

## Install log (2026-11-29, G58, from running Windows over SSH)
Staged `C:\drivers\qcipcc-patched\` with the original DriverStore INF (sha256
`803b4dbb02af13b1b364b4b6ab7c90dfe01d002981ee8ef4de7c2d2f39168f96`, verified
identical before bump) and the patched SYS. Only change to the INF: `DriverVer`
last field `1.0.4195.6500` → `1.0.4195.6501` (staged INF sha256 `3366cf49…`).
Signed `.sys` first with `CN=GARNET TEST SIGNING 2020` (LocalMachine\My), then
`New-FileCatalog -CatalogVersion 2.0` over the stage (INF+SYS), then signed the
`.cat`; both `Get-AuthenticodeSignature.Status = Valid`, `Test-FileCatalog = Valid`.
`ACPI\QCOM06C2\0` was `Disconnected` (no live device). Plain
`pnputil /delete-driver oem10.inf` was refused ("one or more devices presently
installed"), so `/uninstall /force` was used on that disconnected node and
succeeded. `pnputil /add-driver C:\drivers\qcipcc-patched\qcipcc8280.inf`
(stage only, no `/install`) published **oem15.inf**. Final `pnputil /enum-drivers`
shows qcipcc8280.inf only as `oem15.inf`, provider Qualcomm Incorporated, version
`1.0.4195.6501`, signer `GARNET TEST SIGNING 2020`. No qcrpen/qcglink packages or
registry touched. `Write-VolumeCache C` exit 0. The stale disconnected device node
still prints `Driver Name: oem10.inf`; patched binary later boot-tested and bound as `oem15.inf` on G57/G59.

## Rollback
Windows boots: restore the saved `.orig` over the service `ImagePath`, or
`pnputil /delete-driver oemN.inf /uninstall /force` for the added package, then
reboot. Windows does not boot: user reinstalls Windows (no offline writes, no
restore points).

## Legal
`qcipcc8280.sys` is a Qualcomm proprietary binary. Do not redistribute; ship the
patch script only.

## Client24 variant (Wi-Fi gate, 2026-12-07)
`patch_qcipcc.py --client24` adds 6 edits to the base 3: descriptor bytes RVA 0x7114/0x712C/0x7144/0x715C `0x17→0x19` (remote-client bound), pending scan RVA 0x38E8 `cmp w22,#0x17→#0x19`, reset cleanup RVA 0x4490 `mov w23,#0x17→#0x19` (only other 0x17 at 0x1EF0 = WPP msg id). Audit `collect/battery/2026-12-07-qcipcc-client24.md`. Unsigned output `out/c24/qcipcc8280.sys` sha256 `fe06181c287fba6a3fb76bb48019d39ab14afc0ad1e6d141dc4dbaa5513e5452`; base output re-generated = `out/qcipcc8280.sys` (byte-identical).
Installed 2026-12-07 (G66 Windows, over ssh) by `install_qcipcc_c24.ps1` (archived 2026-12-23: `git show 26d3fa0:tools/win/install_qcipcc_c24.ps1`): replaced service ImagePath `DriverStore\FileRepository\qcipcc8280.inf_arm64_ce169aa7f5bb7bc4\qcipcc8280.sys` with signed c24 (`8f0967b176e1cf86f046bed1eaffe28e740eef1181bffa0209971e87a60db918`); backup of signed base (`c7227650…`) at `C:\drivers\qcipcc-c24\qcipcc8280.c23.sys`. Rollback: same script `-Rollback`, reboot. Boot-tested 2/2 OK on G66 (battery live, no WHEA); client-24 traffic not yet exercised.
