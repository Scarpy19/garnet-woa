# qcpmic7280 PM6450 patch

Runtime state: `../STATUS.md`; install/recovery commands: `drivers/qcpmic-patch/README.md`; boot evidence: recipe log G46–G48.

## Why and ABI (OBSERVED)
- G46: SID1 REVID `51/4D`; qcpmic7280 accepts a fixed subtype set, not `0x4D`, so it leaves SID1 unregistered. BTN1 correct pin is `0xC1` = SID1 PM6450 GPIO1 at `0x8800`; `0x40` is PMK8350 RTC alarm, not vol+.
- Android DT names vol+ `pm6450_gpios` GPIO1, active-low. PM6450 has nine GPIOs; row mapping `0xC1–0xC9` to slot1 peripherals `0x88–0x90` fits this. PMCF order/slot mapping is otherwise UNKNOWN.
- G20c (`0xC1`) failed Code 10 `0xC000009E`; G44/G45 (`0x40`) caused an ActiveBoth reconfigure storm. Never use `0x40`.

## Patch (OBSERVED)
- Input: Qualcomm Reference Drivers, `WOA-Project/Qualcomm-Reference-Drivers@ad6e4728`, qcpmic7280 1.0.4056.4400, SHA-256 `541b974b313654458e38c052a2c98b2fb26d646d08cf6843c3f95383483aaabd`.
- File offset `0x1E358` / RVA `0x1EF58`, 16 bytes:
  `680240F9 1F0113EB 00010054 E86240F9` → `BF340171 21010054 05068052 F3FFFF17`.
  This maps subtype `0x4D` to model `0x30` then uses the native accept path. Other subtypes are unchanged. One WPP trace is sacrificed.
- `0x30` uses a PM7325-wide PPID list; no direct init-path SPMI writes were found. Indirect-path behaviour and any future non-GPIO client remain UNKNOWN. Nothing in current DSDT uses PM7325 regulators or ADC.
- Unsigned output: SHA-256 `ed8e1e91a7e5d54b6ff63571cf7eb407f197cfa8902d43409f681af7d09420a0`, checksum `0x58A62`, size `0x51A00`. The independent review confirmed bytes, control flow, liveness, and model gates.

## Install and recovery (OBSERVED)
- Use `drivers/qcpmic-patch/README.md`, `tools/pc/qcpmic_patch.py`, and `tools/win/qcpmic_swap.ps1`; sign embedded with SHA-256 using `CN=GARNET TEST SIGNING 2020` while test-signing is on.
- Installed DriverStore target: `C:\Windows\System32\DriverStore\FileRepository\qcpmic7280.inf_arm64_ca2ef756af4c6126\qcpmic7280.sys`; signed SHA-256 `8412968f26bfa6567b7ed21a2f97e6aff7979f261bf3e689ea4526d179237395`.
- Backups: `qcpmic7280.sys.orig` and `.old`, plus `C:\drivers\qcpmic-patch\qcpmic7280.sys.orig`. If Windows starts, restore `.orig` there. If winload cannot start, only the pre-approved one-time PC recovery is permitted: `tools/pc/recover_qcpmic.sh --yes`.
- INFERRED: g8b avoids device initialization but cannot bypass a boot-start driver signature/DriverEntry failure; offline recovery is the actual high-impact fallback.

## Verdict (OBSERVED)
G47 with BTN1 `0xC1` and signed patched qcpmic booted to desktop without the G44/G45 worker storm; PMIC/PM01 and all buttons started. User confirmed vol+, vol−, power, and touch work. This is the required vol+ recipe.

## Search reconciliation
- OBSERVED: PM6450 has nine GPIOs in Linux sources; its REVID subtype was not documented there.
- OBSERVED: no PM6450-specific Qualcomm Windows PMIC pair or public ACPI precedent was found; 7280/8180/8380 packages share ACPI IDs.
- Superseded: `_search_volup.md` proposed G46 image experiments before the static pin-table correction and G46 REVID evidence. Current verdict above supersedes it.

## Legal
`qcpmic7280.sys` is Qualcomm proprietary software. Do not redistribute it or the signed binary; distribute only the patch script and provenance.
