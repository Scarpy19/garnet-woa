# USB host in UEFI

Owner of xHCI host facts. Clean G80/G82 (rollback) use the Qualcomm (stock binary) XhciDxe `708007cf…` (OBSERVED, G85 build verify); the open-source Mu `MdeModulePkg` XhciDxe + DMA bounce + xHCI MMIO-window fix apply from G89 (G83–G88 were Mu-transition experiments, table below). Evidence: per-boot log G83–G89 (`the per-boot image history`), saved diffs in `the private UEFI source history`.

## Problem (OBSERVED, external user report)

- Sitecom ACN-5003 hub, Terminus FE1.1s (`1a40:0101`), on the Qcom (stock binary) XhciDxe `708007cf…` used by clean G80/G82: `XhcControlTransfer: error - Device Error, transfer - 100`, `failed to set device address`.
- Our hub `214b:7250` worked on the same firmware.

## Qcom prebuilt XhciDxe

- `Binaries/garnet/QcomPkg/Drivers/XhciDxe/XhciDxe.efi`; FILE_GUID `B7F50E91-A759-412C-ADE4-DCD03E7F7C28`; sha256 `708007cf9dd17307…` (OBSERVED in clean G80/G82, G85 build verify).
- RE: Address Device is issued without Disable Slot and with a single attempt (INFERRED from the binary).
- Links `UncachedMemoryAllocationLib` (`UncachedMemoryAllocationLib.c` string, OBSERVED).

## Decision

- From G89 (after the G83–G88 Mu-transition experiments): replace the Qcom prebuilt with Mu `MdeModulePkg/Bus/Pci/XhciDxe` built from source, same FILE_GUID so it loads in its place.
- Compatible with Qcom `XhciPciEmulationDxe` (RE): PciIo widths 8/16/32, identity Map, Attributes `0x700`.
- Series: `uefi/patches/Mu_Basecore/0005-xhci-mu.patch` (source switch, bounce, diagnostics), `0006-usb-ok-line.patch`, `uefi/xhci-emul.json` (emulation window).

## Image chain (one line each; detail per-boot log)

| Image | Hash | Change | Result |
|---|---|---|---|
| G80/G82 (clean) | see `STATUS.md` | Qualcomm (stock binary) XhciDxe `708007cf…` (no Mu) | baseline / rollback |
| G83 | `0092160d…` | Qcom XhciDxe → Mu source + Address Device debug | INVALID: G81 GPU/MDSS DIAG still in the live tree; DALLOG HWIO map fail CKCLBO_O → Clock_InitBases ASSERT crashdump before USB |
| G84 | `70cf29b1…` | clean G82 + `xhci-mu.g84.diff` (Mu XhciDxe `8bcabb78…`) | FAIL: `XhcReadExtCapReg … Invalid Parameter at 36`; with either hub 4× `UsbBuildDescTable: failed to get device descriptor - Invalid Parameter`; no Address Device failure (address assigned); Windows does not boot |
| G86 | `c9d45052…` | G84 + `xhci-reject.g86.diff` (merged MaxPkt/speed guards + reject print) | `XhcControlTransfer reject: Dev 1 Spd 2 MaxPkt 0 Req 06 Val 0100 Len 18`; HS speed correct; 8-byte GET_DESCRIPTOR returns success but bMaxPacketSize0 reads 0 |
| G87 | `0e787e62…` | G86 + `xhci-bounce.g87.diff` (MemPool bounce for all URB data) | OK: both hubs enumerate; Windows boots from SanDisk on a powered hub; kbd/mouse OK; Wi-Fi reachable |
| G88 | `c50e3cec…` | G87 + `usb-ok-line.g88.diff` | OK: USB OK line per configured device; rest as G87; FVMAIN 576 B free |
| G89 | `f9bacaf9…` | G88 (Mu XhciDxe from source + DMA bounce) + XhciPciEmulationDxe window patch | OK: ExtCap error gone; USB OK lines; Windows/kbd/mouse/Wi-Fi OK; user check: 93 devices, 0 problem, 0 System Level1–3 events |

Root cause fixed by G87: non-coherent data-stage DMA into the caller buffer; DSDT USB0 `_CCA=0` (`DSDT.usb5.dsl:120`). Rings live in MemPool and worked.

G89 patch (`uefi/xhci-emul.json`): at `0x1720`, `orr w8,w26,#3` → `mov w8,#0xd800`; the MMIO window Length was last ext cap | 3, now `0xD800` (dwc3 register size). It fixes the name read of the last Supported Protocol cap at +0x24 (`XhcReadExtCapReg … at 36`). Emulation sha256 `e3d1b9bb…` → `51501316…`.

## Verification (G89)

- OBSERVED (G89): boots Windows 11 from SanDisk on a powered hub; keyboard, mouse and Wi-Fi OK; USB OK lines; 0 problem devices (93 present), 0 System Level1–3 events (SSH check, boot 01:29:58). G87 log: both hubs (ours + Sitecom FE1.1s) enumerate.
- External Sitecom `1a40:0101`: the G87 log says both hubs (ours + Sitecom FE1.1s) enumerate; G89 was verified on a different hub than G87/G82 (user).

## Screen lines

- Pre-G89 window bug: `XhcReadExtCapReg: Pci Io Read error - Invalid Parameter at 36`.
- Qcom prebuilt Address Device failure: `XhcControlTransfer: error - Device Error, transfer - 100`; `failed to set device address`.
- Mu reject guard: `XhcControlTransfer reject: Dev %d Spd %d MaxPkt %d Req %02x Val %04x Len %d`.
- Mu Address Device failure: `Slot %d address not assigned successfully. Status = %r CC=%d PORTSC=0x%08x Speed=%d Route=0x%08x`.
- USB OK line: `USB: %04x:%04x class %02x speed %d addr %d tier %d port %d OK`.

## Open

- Low priority (user 2026-12-15). Regression (OBSERVED, user 2026-12-15): USB-C to USB OTG-style adapter worked on an earlier image, not detected on the current image. Last working image, exact failing image and screen lines UNKNOWN; candidate cause = Mu XhciDxe switch (G89) or PR #1/follow-up changes (INFERRED). Static study 2026-12-22: `collect/2026-12-22-offline-research/otg/REPORT.md` (read its addendum first).
  - Setup (user): passive single-port C-to-A adapter, only the Windows SanDisk `0781:5591`. So the phone must source VBUS and a SuperSpeed-capable stick sits on the root port.
  - OBSERVED in code: `UsbEnumer.c` re-enumerates any SS-capable non-hub device running below SuperSpeed until retries run out (3 extra resets, here on the root port). The port is USB 2.0 only, so it can never gain speed. INFERRED suspect: a failed retry drops a working stick; not proven.
  - Next: one G98 boot, swap to adapter + stick at the menu, wait 10 s, count `XhcSetRootHubPortFeature: reset port`. None = no connect (VBUS/role); 1–3 then error or nothing = lost in the SS retries; 4 and `USB: 0781:5591 … OK` = USB fine, check boot menu. `Device is gone. Don't reset the port` = connection lost before a retry. G82/G89 only if ambiguous.
  - Candidate fix (not applied): skip the SS retry on garnet, gated by a FeaturePcd.
- FVMAIN free: 576 B in live-tree G97 rebuild (1088 B in tested G97 from `sources/pr1-test`; same XhciDxe `.text`, path strings differ — INFERRED). A larger USB change needs space elsewhere.
- Astra MINORs left: SET_ADDRESS(0) fallback not bound to current enumeration route (reachable only after interrupted enumeration); no aggregate retry deadline. (Pending-route sentinel + port 14/15 alias fixed in G98.) Static, no effect seen on garnet: `XhcGetRootHubPortStatus` does not reject a `MAX_UINT32` PORTSC read.

## PR #1 (external contributor, 2026-12-13)

Patches (`uefi/patches/Mu_Basecore/`, one line each):
- `0007-xhci-hub-slot-retry`: slot init retries 1 → 3 with 100 ms settle, retry on any non-fatal status, screen lines for SET_ADDRESS failures (`XhcPollPortStatusChange: slot init failed (...)`, `XhcControlTransfer: SET_ADDRESS(n) ...`, `TTHub/TTPort/ParentPort` on the `Slot %d address not assigned` line; `CC=` 4 = USB Transaction Error, 17/19/… = wrong context).
- `0008-xhci-keep-pending-slot`: keep an initialised, not yet addressed slot across stray port-change events (`XhcPollPortStatusChange` previously disabled any slot on every change event, re-creating it only if C_RESET was set in the same poll); remember last reset port; re-init slot from SET_ADDRESS if missing.
- `0009-xhci-root-reset-fallback-dwc3-quirks`: create slot for the device on the last reset root port without relying on an observed Port Reset Change bit; apply DWC3 host quirks (SM7435 `dis_u2_susphy`/`dis_u3_susphy`/`disable-clk-gating`).
- `0010-xhci-root-reset-retry`: retry root reset.
- `0011-xhci-hsphy-tune`: SM7435 HS PHY tune (stock `qcom,param-override-seq`) via MMIO `0x088E3000`; root-reset fallback takes speed from PORTSC; `XhciDxe.inf` gains `IoLib`.

Evidence:
- G89 still failed on his Sitecom ACN-5003 (self-powered, direct to phone port) — OBSERVED (external user).
- ESP32 (`303A:1001`, FS) enumerates as addr 1 — OBSERVED (external user).
- With 0007: every attempt `SET_ADDRESS(1) but no pending slot`, no `CC=` line → Address Device never failed — OBSERVED (external user).
- With 0009/0010: root reset reaches HS `PORTSC 0x00200E03`, then port drops — OBSERVED (external user).
- Full set 0007–0011 makes the hub work — OBSERVED (external user). Decisive patch UNKNOWN; leading hypothesis HS PHY tune (0011) — INFERRED.

## Follow-ups 0012–0018 (G96/G97, 2026-12-14)

- `0012-garnet-phy-gate` (Mu_Basecore + Mu-Silicium): DWC3 quirks + HS PHY tune only when FeaturePcd `PcdGarnetXhciPhyQuirks` (DEC FALSE, `garnet.dsc` TRUE); line `Xhc PHY 6c/70/74 <before> -> <after>`.
- `0013-root-reset-safety`: root reset retry rereads PORTSC, RW mask, bounded waits, errors propagated.
- `0014-pending-state-safety`: fallbacks only for standard SET_ADDRESS; pending/root-reset state invalidated.
- `0015-xhci-ack-fallback-reset`: acknowledge fallback-generated PRC before slot init.
- `0016-xhci-parent-lifetime`: invalidate descendant pending routes; guard missing parent.
- `0017-xhci-reset-speed-checks`: reject MMIO sentinel, verify PR clear, PSI speed decode, HC reset clears flags.
- `0018-xhci-fatal-retry`: no slot-init retry on fatal status.

Results:
- G96 `58f4ba5e…` / G97 `568d0961…` maintainer hub `214b:7250` + SanDisk → Windows OK — OBSERVED (2026-12-14).
- `Xhc PHY 6c/70/74 83838383/CBCBCBCB/1E1E1E1E -> 67676767/CBCBCBCB/14141414` — OBSERVED: UEFI did not apply stock HS tune before (+6C, +74 changed).
- DWC3 `C200=0x00002400`, `C2C0=0x0B080402`, `C110=0x00101005` already in target state — OBSERVED: DWC3 quirks are no-ops on garnet.
- G97 on external ACN-5003: works — OBSERVED (external user, reported by maintainer). Decisive change: HS PHY tune — INFERRED (only effective register change).
- SanDisk behind hub: 4 slot cycles (`disable slot … chg 0x0010`) = EDK2 UsbBus SuperSpeed retries, present in G89 too — INFERRED (static, UsbEnumer.c:866–875).

## Follow-ups 0019–0020 (G98, 2026-12-14)

- `0019-xhci-pending-portsc`: pending-route PORTSC check rejects `MAX_UINT32` sentinel and active PR.
- `0020-xhci-hub-port-14`: fix hub port 14/15 route alias.
- G98 `92be019d…` (G97 + 0019 + 0020; FVMAIN free 576 B) maintainer hub `214b:7250` + SanDisk → Windows OK — OBSERVED (2026-12-14). Not yet tested on ACN-5003.
