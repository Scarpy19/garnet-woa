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
- PHY fix acted: `Xhc PHY released from non-driving mode`.
- Harmless: `failed to connect driver - Not Found` (no UEFI driver, e.g. `2109:8817`, `0BDA:8153`, `25A4:9321`); `UsbBootIsUnitReady (No Media)` (after `05E3:0751`; INFERRED empty card reader); `Don't support multi-TT` (hub runs in single-TT mode).

## Late plug not detected (fixed in G107)

- Symptom (user, 2026-12-22): a hub or the passive C-to-A OTG adapter plugged once the UEFI menu is up is sometimes never detected; an unpowered hub does get power; only a reboot helps. OBSERVED failing: G99, G102, G103. Intermittent, so single passes (G89, G95, G98, G100, G101) clear no image: do not bisect by one boot each.
- Trigger (user): Windows restarted while the phone is charging. UNKNOWN: why the charging state matters after the restart.
- **Cause:** the HS PHY (`0x088E3000`) is left in non-driving mode.
  - OBSERVED (G103, failing boot): controller runs, port 0 stays `sc=000002A0` (powered, no connect); between polls 150 and 200 UTMI_CTRL0 (`+3C`) goes `01->09` (OPMODE=1) and CTRL2 (`+64`) `06->0E` (SUSPEND_N_SEL), and both stay. Good boot at connect: `01`/`06`, `sc=000206E1`.
  - OBSERVED (G105): clearing the override at poll 232 (CFG0 `+94` = `1010101`) gave a connect at poll 239, about 0.7 s later, then hub + 7 devices `OK` and PHY `01`/`06`/`00`. So the override hid the connect.
  - OBSERVED (static, ADSP image in private G99 dump `ramdump_trustcntl_d7bf91b8…`): function `0xA003AA78` (PHY at ADSP VA `0xE0EE3000`, called from `0x9FF75E34`) writes exactly these bits and returns without undoing them; no UEFI binary that addresses the PHY leaves `09`/`0E`. INFERRED: it is the writer, during charger detection (`rerun_apsd`, `charger_pd`), racing with the connect.
  - INFERRED: not a leftover register state from Windows, since G105 reads a clean PHY from poll 1 to 200. UNKNOWN: whether PMIC state kept over the restart makes the ADSP do it, so whether a clean ADSP stop in Windows would prevent it.
- **Fix (`Mu_Basecore/0021`):** `XhcReleaseHsPhy` in `XhcGetRootHubPortStatus`, gated by `PcdGarnetXhciPhyQuirks`: no device and OPMODE bit3 set for 20 polls (~2 s) → clear `+94` bits 1:0, `+3C` bits 4:3, `+64` bit3. OBSERVED PASS on G106 `b1ea556b…`: line printed, Windows booted from the disk behind the late-plugged hub. UNKNOWN: a charger plugged at the menu could lose a BC1.2 detection longer than 2 s (not tested).
- **SuperSpeed retries (`Mu_Basecore/0022`):** `UsbEnumer.c` reset SS-capable devices 3 more times looking for a speed this USB 2.0 port lacks (OBSERVED: `0781:5591`, `0BDA:8153`); skipped under the same PCD. OBSERVED PASS on G107 `cdaece77…`: OTG adapter + `0781:5591` and hub + 7 devices `OK`, no retry resets.
- OTG adapter regression (user 2026-12-15): resolved. G107: enumerates `OK`; G108: Windows runs from `0781:5591` on the adapter alone, no hub (OBSERVED, SSH, boot 2026-12-22 19:31:17). It failed under the same conditions as the hubs, so probably the same fault (INFERRED).
- Trace for a recurrence: private `usb-port-diag.g103.diff`, `phy-release.g105.diff` (applied to G102). `USBP <poll> p<port> sc=<PORTSC><<previous> c=<USBCMD> s=<USBSTS>`; `USBQ <GUSB2PHYCFG> <GSTS> <PWR_EVNT_IRQ_STAT> <UTMI_CTRL0> <CTRL2> <CFG0>`; `USBR` = PHY released. No `USBP` = controller never started; `USBP` stops = polling dead; PORTSC bit0 = 0 after the plug = no connect reaches the controller; bit0 = 1 without `reset port` = lost in software; USBSTS bit0/bit2 = halted/host error.
- UEFI Type-C path (static): `UsbConfigDxe` `f6f50a35…` polls every 100 ms (`0x4ff8` → `0xac60` → `HandlePortPartnerXtach` `0x7440`); the forced-host patch (`0xaf38`, `0xb0dc`–`0xb0e4`) reports attach once and never detach. The boot menu list is a snapshot: a late device needs the USB Storage entry.

## Open

- Hub Ethernet `0BDA:8153` can switch to `0BDA:8151` (virtual driver CD, no NIC) about 8 s after Windows starts (OBSERVED 2026-12-22 on G106; also logged 2026-12-09, before these fixes; stayed `8153` on G107 and G108). Cause UNKNOWN; `Eject` over SSH did not bring it back.
- FVMAIN free: 1088 B in G107, 576 B in the GPU line G108. A larger USB change needs space elsewhere.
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
