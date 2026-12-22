# qcpmic-patch — qcpmic7280.sys PM6450 subtype patch

**New install: use the [driver kit](../../docs/DRIVER_KIT.md#qcpmic-and-qcipcc)**, which ships this patch as a normal package (OBSERVED on 25H2, 2026-12-22). The manual swap and recovery below are the 23H2 record.

## Why
`qcpmic7280` 1.0.4056.4400 rejects REVID subtype `0x4D` (PM6450, SID1); only
subtypes in its hardcoded jump-table are accepted. On garnet SID1 is PM6450, so its
slot is never registered, qcpmicgpio slot 1 (pin base `0xC0`) gets Code 10
`0xC000009E`, and vol+ (PM6450 GPIO1 = pin `0xC1`) cannot fire.
Evidence: G46 REVID probe `s1=51/4D`. Fix verified: G47 + patched driver = vol+ WORKS (2026-11-29).
**OBSERVED:** G46 identified SID1 subtype `0x4D`, rejected by stock qcpmic.
The patch maps it to model `0x30`; PM6450 GPIO1 is pin `0xC1`. Pin `0x40`
is an RTC alarm, not volume-up, and caused a reconfigure storm in G44/G45.
The patch reuses a PM7325-wide peripheral list; indirect effects and future
non-GPIO clients remain UNKNOWN. G47 started the devices and the user confirmed
volume and power buttons.

## Hashes
- Source CAB `qcpmic7280.cab` sha256 **`4e912ac998171d5ab208254627e40ad6fd4987b268917439a89453ac93e16f4c`** (WOA-Project/Qualcomm-Reference-Drivers@ad6e4728).
| File | sha256 |
|---|---|
| `qcpmic7280.sys` **original** (from the CAB below) | `541b974b313654458e38c052a2c98b2fb26d646d08cf6843c3f95383483aaabd` |
| `qcpmic7280.sys` **patched unsigned** (checksum `0x58A62`, size `0x51A00`) | `ed8e1e91a7e5d54b6ff63571cf7eb407f197cfa8902d43409f681af7d09420a0` |
| `qcpmic7280.sys` **signed** (CN=GARNET TEST SIGNING 2020, installed 2026-11-29) | `8412968f26bfa6567b7ed21a2f97e6aff7979f261bf3e689ea4526d179237395` |

Signed hash is cert-specific; a different test cert yields a different value.

## Obtain the original sys
Source: `WOA-Project/Qualcomm-Reference-Drivers` repo (GitHub, public), commit `ad6e4728`,
path `7280_WINDOWS_CLS/200.0.15.0/qcpmic7280.cab`
([download link](../../docs/DRIVER_KIT.md#manual-source-downloads)). Extract the CAB (Windows `expand` or
Linux `cabextract`) and verify the sys hash above before patching.

## Patch on PC
```sh
python3 -I tools/pc/qcpmic_patch.py qcpmic7280.sys.orig qcpmic7280.sys
```
The script validates both input and output hashes and fails loudly on mismatch.

Patch mechanic: 16 bytes at file offset `0x1E358` (RVA `0x1EF58`):
```
OLD: 680240F9 1F0113EB 00010054 E86240F9
NEW: BF340171 21010054 05068052 F3FFFF17
```
Decoded: `cmp w5,#0x4d; b.ne 0x1EF80; mov w5,#0x30; b 0x1EF30` — if SUBTYPE==0x4D
remap to 0x30 (PM7325) and fall through to the accept block. Original Authenticode
stripped (SecurityDir zeroed, file truncated to `0x51A00`), PE checksum recomputed.

## Install on device (Windows, elevated PowerShell)
**Archived 2026-12-23 (user):** `qcpmic_swap.ps1` is no longer in the tree; get it with `git show 26d3fa0:tools/win/qcpmic_swap.ps1`. Only the 23H2 stick uses its result.
Prerequisites: test-signing ON (`bcdedit /set testsigning on`, then reboot).
Cert: your own test code-signing certificate imported to `LocalMachine\My`, `Root`, and
`TrustedPublisher` — see `drivers/minipep/INSTALL.md`.

```powershell
# 1. Copy files
Copy-Item qcpmic7280.sys C:\drivers\qcpmic-patch\
Copy-Item tools\win\qcpmic_swap.ps1 C:\drivers\qcpmic-patch\

# 2. Dry run (inspect DriverStore path)
cd C:\drivers\qcpmic-patch
.\qcpmic_swap.ps1 -CertThumbprint YOUR_THUMBPRINT -WhatIf

# 3. Real run (signs, takes ownership, swaps, flushes volume cache)
.\qcpmic_swap.ps1 -CertThumbprint YOUR_THUMBPRINT

# 4. Record the DriverStore path and signed sys hash printed by the script.
# 5. Reboot.
```

Installed 2026-11-29: DriverStore `qcpmic7280.inf_arm64_ca2ef756af4c6126\qcpmic7280.sys`.
Backups in that dir: `qcpmic7280.sys.orig` and `qcpmic7280.sys.old` (= original `541b974b…`).

## Activate (UEFI image requirement)
Requires an image built from [`uefi/`](../../uefi/README.md), or any image whose DSDT BTN1 `GpioInt` pin is `0x00C1`.
Without it BTN1 stays on `0x00C0` (PMK8350 RTC alarm) → patch is harmless but vol+ does not work.

```sh
fastboot boot /path/to/new-checkout/Mu-garnet.img
```

## Verify
In Device Manager: `ACPI\QCOM0A2B` (qcpmic, Code 0) and `ACPI\QCOM0A2D` (qcpmicgpio,
Code 0, two slots). Vol+ must generate a keypress. If qcpmicgpio still shows Code 10:
confirm signed sys hash matches `8412968f…`, confirm test cert is in TrustedPublisher,
confirm DSDT BTN1 pin is `0xC1` (recipe G48 or equivalent).

## Recovery
**Windows boots:** in the DriverStore path printed by `qcpmic_swap.ps1`, rename
`qcpmic7280.sys` → `qcpmic7280.sys.bad`, copy `qcpmic7280.sys.orig` →
`qcpmic7280.sys`, reboot.

**Windows does not boot:** plug USB stick into PC, run:
```sh
sudo python3 -I tools/pc/recover_qcpmic.sh   # dry run
sudo python3 -I tools/pc/recover_qcpmic.sh --yes
```
This is a one-time offline exception, pre-approved for this patch only. No other
offline Windows modification is permitted without explicit user approval.

## Legal
`qcpmic7280.sys` is a Qualcomm proprietary binary. Do not redistribute.
Ship only the patch script (`tools/pc/qcpmic_patch.py`).
