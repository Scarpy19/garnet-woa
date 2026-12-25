# Windows versions and UEFI boot patcher

The UEFI patcher uses KEP (`KernelErrataPatcherLib`). Evidence: static offline research in `collect/windows/2026-12-22-offline-research/winload/REPORT.md`; **OBSERVED** means in that report, not a boot result unless stated.

| Windows version/build | Status |
|---|---|
| 23H2 `22631.2715` | Rollback USB stick; **OBSERVED** booting, all project drivers work. |
| 24H2 | Briefly tried; **UNKNOWN** whether it works (not fully tested). |
| 25H2 `26200.6584` | Installer Setup **OBSERVED** booting on G107 (2026-12-22); no internal storage shown. Setup refuses to install (TPM/Secure Boot requirement; USB target; user report). Pro written to a USB SSD from Linux: **OBSERVED** (user, 2026-12-22) booting on G107 through OOBE (local account created) to the desktop. **Main version**: all project drivers work ([driver kit](../DRIVER_KIT.md#verification-status)). |
| 26H2 `26300.9974` (core files `26100.9974`) | **OBSERVED** recognised by static check; never booted. |
| 26H1 `28000.2804` | **OBSERVED** loader not matched (no semester match or shellcode); avoid. |
| Windows 10 | Hangs at “Getting ready”. |

## 25H2 ISO and KEP check

- ISO name, hash, source and editions: [replication guide](../REPLICATION_GUIDE.md#windows-11-25h2-installer-usb).
- **OBSERVED (static KEP check, exact ISO files):** WinPE and Pro checks were identical. `winload` `f7747f4ac18ccd66ebf6a043d979cf30c7731114c27c33ff2fc3c0610f491d31` recognised as Germanium. `ntoskrnl` `c667739004d1186daca2fd3fe7ccde61394bc068f385b4bb8cd5364d3005a734`: all 5/5 ACTLR/AMCNTENSET0/ICC_SGI1R accesses handled; IRM x10 variant applies. ISO BCD has no hypervisor launch element. Checks: `collect/windows/2026-12-22-offline-research/winload/kepcheck.py` and `ntcheck.py`.
- The static check alone does not establish bootability or storage visibility. **OBSERVED** (user, 2026-12-22): the Pro install then booted on G107 to the desktop (local account created), which supports the KEP patch working for this build (`26200.6584`). Boot detail: [first boot](../REPLICATION_GUIDE.md#first-boot-of-the-ssd).

## tiny11 offline check

2026-12-23, not built, not booted. Source: [tiny11builder](https://github.com/ntdevlabs/tiny11builder) `38f7ab6` (app 0.2.0, PowerShell script) against the 25H2 ISO above.

- **INFERRED: the normal Tiny11 mode should work on garnet.** It starts from the same ISO, so `winload`, `ntoskrnl` and the KEP result do not change.
- OBSERVED (source + Pro image file list): it removes 23 of the 42 preinstalled apps, Edge, WebView2 and OneDrive, and sets policies; the app also drops the XPS, Work Folders, Internet Explorer and Recall optional features. It removes no driver, PowerShell or network component. Update, Defender, Store and WinRE stay. The driver kit INFs and `garnet_settings.ps1` need nothing it removes (absent Edge services are tolerated).
- OBSERVED: the app supports ARM64 images and has an ARM64 release; the default workspace needs free space of twice the ISO, about 15 GB. The PowerShell script writes an `amd64` answer file even for ARM64; harmless here, because `make_wintogo_ssd.sh` writes its own ARM64 one.
- Route: build on the phone's Windows from the ISO, copy the result to the PC, write it with `tools/pc/make_wintogo_ssd.sh` (needs the edition name `Windows 11 Pro`, kept on export). **Setup would refuse the USB target, and writing erases the disk: use a different one from the main install.**
- UNKNOWN: a real boot, and any speed gain. `garnet_settings.ps1` already turns off part of the background load.
- Not chosen: Tiny11 Core — deletes most of WinSxS and disables servicing and Defender for good; driver installation at risk.
- Not chosen: third-party prebuilt ISOs — contents cannot be verified.

## 26H2 caveat
- **OBSERVED (static analysis):** injected GIC routine clobbers x20–x22 without saving them. `HalpInterruptSendIpi` keeps “interrupts were enabled” in w20 across the call; routine returns x20=8, so `msr daifclr, #2` always runs. A broadcast IPI with interrupts masked returns with them unmasked. Runtime effect **UNKNOWN**; possible rare hangs/re-entrancy, only broadcast IPIs (IRM bit set) reach it.
- Fix built in image G101 (`9346da4e…`): use x11/w12/x13 instead of x20/w21/x22 in both variants, same size. **OBSERVED (disassembly, 22621.2283 and 26100.9974):** the patched function returns right after the call without reading x11–x13, so they are free; exact 22631.2715 kernel not checked. OBSERVED (G101 boot 2026-12-22, 23H2): no regression, 8 CPUs, WHEA 0; effect on 26H2 not tested. In `uefi/` as `Mu-Silicium/0021`.
- Keep VBS and the hypervisor off. Static analysis finds the injected shellcode overwrites the first 0x80 bytes of `.text`, `_tlgWriteTransfer_BlLogEtwWriteTransfer`, whose direct callers are in VBS setup; inferred harmless if VBS/hypervisor do not start.

## Not covered
Drivers, Secure Boot/test-signing, whether 26H2 `winload` leaves kernel text writable at transfer, and other modules in the load list are not covered. The static check does not establish bootability of builds never booted.

For the Windows install source and USB procedure, see [Replication guide](../REPLICATION_GUIDE.md#windows-usb).
