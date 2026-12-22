# Windows versions and UEFI boot patcher

The UEFI patcher uses KEP (`KernelErrataPatcherLib`). Evidence: static offline research in `collect/2026-12-22-offline-research/winload/REPORT.md`; **OBSERVED** means in that report, not a boot result unless stated.

| Windows version/build | Status |
|---|---|
| 23H2 `22631.2715` | In use; **OBSERVED** booting. |
| 24H2 | Briefly tried; **UNKNOWN** whether it works (not fully tested). |
| 26H2 `26300.9974` (core files `26100.9974`) | **OBSERVED** recognised by static check; never booted. |
| 26H1 `28000.2804` | **OBSERVED** loader not matched (no semester match or shellcode); avoid. |
| Windows 10 | Hangs at “Getting ready”. |

## 26H2 caveat
- **OBSERVED (static analysis):** injected GIC routine clobbers x20–x22 without saving them. `HalpInterruptSendIpi` keeps “interrupts were enabled” in w20 across the call; routine returns x20=8, so `msr daifclr, #2` always runs. A broadcast IPI with interrupts masked returns with them unmasked. Runtime effect **UNKNOWN**; possible rare hangs/re-entrancy, only broadcast IPIs (IRM bit set) reach it.
- Fix built in image G101 (`9346da4e…`): use x11/w12/x13 instead of x20/w21/x22 in both variants, same size. **OBSERVED (disassembly, 22621.2283 and 26100.9974):** the patched function returns right after the call without reading x11–x13, so they are free; exact 22631.2715 kernel not checked. OBSERVED (G101 boot 2026-12-22, 23H2): no regression, 8 CPUs, WHEA 0; effect on 26H2 not tested. In `uefi/` as `Mu-Silicium/0021`.
- Keep VBS and the hypervisor off. Static analysis finds the injected shellcode overwrites the first 0x80 bytes of `.text`, `_tlgWriteTransfer_BlLogEtwWriteTransfer`, whose direct callers are in VBS setup; inferred harmless if VBS/hypervisor do not start.

## Not covered
Drivers, Secure Boot/test-signing, whether 26H2 `winload` leaves kernel text writable at transfer, and other modules in the load list are not covered. The static check does not establish bootability.

For the Windows install source and USB procedure, see [Replication guide](../REPLICATION_GUIDE.md#windows-usb).
