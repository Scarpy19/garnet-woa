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
  - OBSERVED (G107, 2026-12-22): adapter + `0781:5591` plugged at the menu enumerates `OK`; one plug tested. Which of the two USB fixes restored it is UNKNOWN.
  - Fix (G107, PASS 2026-12-22): skip the SS retry on garnet, gated by a FeaturePcd.
- **Late plug not detected (OBSERVED, user 2026-12-22, seen up to G102; cause confirmed on G105, clean fix PASS on G106):** hub plugged once the UEFI menu is up is never detected, powered or not; an unpowered hub does get power; only a reboot helps. Plugged before the menu it works. May be the same fault as the C-to-A adapter above (INFERRED: both are plugged after the host controller started).
  - OBSERVED contrast: G59 (Qualcomm XhciDxe) booted Windows from a hub swapped in at the menu; G84 (Mu XhciDxe) hub plugged at the menu was seen and reset, failing later at the descriptor. So the switch to Mu alone does not explain it; suspects are the later changes (G86-G89, 0007-0020). Cause UNKNOWN.
  - Static 2026-12-22 (GPT x2 + orchestrator), no cause proven. Root hub is polled every 100 ms, also at the menu; no permanent block found. The menu list is a snapshot taken before drawing, so a late device needs the USB Storage entry. `UsbConfigDxe` (`f6f50a35…`) polls Type-C every 100 ms (`0x4ff8` -> `0xac60` -> `HandlePortPartnerXtach` `0x7440`, which can start/stop the controller). The forced-host patch (`0xaf38` = role 2, `0xb0dc`-`0xb0e4`) makes it report attach once and never detach on that path (OBSERVED in code), so a cable swap should not stop the controller through it (INFERRED). Same binary in G59, G84 and G102.
  - OBSERVED (user 2026-12-22), late plug of 2 hubs and the OTG adapter: G102 = no screen line for any; G89 = `USB: … OK` with all three. The adapter failed under the same conditions as the hubs. No `reset port` line on G102 (it prints on every root reset) = the bus driver never reached a root reset (INFERRED); the SS-retry suspect above does not explain that.
  - Two change sets sit between G89 and G102: USB 0007-0020 (G96-G98) and the GPU/DIAG line (G90-G95), plus GIC and memory map (G101/G100). G89 passing does not single out 0007-0020.
  - OBSERVED (user 2026-12-22): late plug works on G98 and on G95, so neither change set breaks it alone. Left: their combination (G99), GIC registers (G101), memory map (G100), G102 only, or an intermittent fault (G102 late-plug lines read on one boot only).
  - **Intermittent (OBSERVED, user 2026-12-22):** G99 failed on an earlier occasion, now passed twice; G101 and G100 pass. So the image comparison above does not localize anything: a single pass on G89, G95, G98, G100 or G101 does not clear that image, and "regression after G89" is unproven. Known failing: G99, G102. Failure rate and trigger UNKNOWN.
  - OBSERVED (user): when it failed, fastboot had been reached by restarting from Windows. Whether the passing boots came the same way is UNKNOWN, so no trigger is established.
  - DIAG image G103 `7f64505d…` (user 2026-12-22; G102 + read-only trace in `XhcGetRootHubPortStatus`, private `usb-port-diag.g103.diff`; booted 3 times). Prints on any PORTSC change, and about every 5 s while port 0 has no enabled device:
    - `USBP <poll> p<port> sc=<PORTSC><<previous> c=<USBCMD> s=<USBSTS>`. PORTSC: bit0 connected, bit1 enabled, bit4 reset, bits 8:5 link state, bit9 power, bits 13:10 speed (3 = HS), bit17 connect change. USBCMD bit0 = running. USBSTS bit0 = halted, bit2 = host error.
    - `USBQ <GUSB2PHYCFG> <GSTS> <PWR_EVNT_IRQ_STAT> <UTMI_CTRL0> <CTRL5> <COMMON0> <CTRL1> <CTRL2>` (last five = HS PHY `0x088E3000` +3C/50/54/60/64, low byte).
    - Reading a failure: no `Xhc PHY` and no `USBP` ever = host controller never started; `USBP` stopped = polling dead; heartbeat with bit0 = 0 after plugging = no connect reaches the controller (PHY/role/electrical, compare `USBQ` with a good boot); bit0 = 1 but no `reset port` line = lost in software; `s` bit0/bit2 or `c` bit0 = 0 = controller stopped.
    - Prints change timing, so a run without failure proves nothing.
  - **Cause (G103, 2026-12-22):** the ADSP leaves the HS PHY in non-driving mode.
    - OBSERVED: late plug passed on two boots and failed on the third. In the failure the controller runs and port 0 never leaves `sc=000002A0` (powered, no connect), while UTMI_CTRL0 goes `01->09` (OPMODE=1, non-driving) and CTRL2 `06->0E` (SUSPEND_N_SEL) and both stay. In the good boot they are `01`/`06` when the connect arrives (`sc=000206E1`).
    - OBSERVED (static, ADSP image in the G99 dump `ramdump_trustcntl_d7bf91b8…`): function `0xA003AA78` (PHY at ADSP VA `0xE0EE3000`) re-initialises the PHY, leaves `+64 |= 0C`, sets `+3C` OPMODE to its argument, sets `+94` bit0 and returns without undoing it. It is called from `0x9FF75E34`. No UEFI binary that addresses the PHY leaves `09`/`0E`.
    - INFERRED: that function is the writer (exact register match) and runs for charger detection on attach (`rerun_apsd` strings, `charger_pd`); non-driving mode is what hides the connect. INFERRED: intermittent because it races with the connect. UNKNOWN: what makes the ADSP run it on some plugs only, and any link with restarting from Windows.
  - **Confirmed (OBSERVED, G105 boot 2026-12-22):** no device up to poll 232, then `USBR 232 1010101` (CFG0 bit0 = override set, as the ADSP function does); at poll 239, about 0.7 s later, `sc=000206E1`, root reset, hub and 7 more devices `OK`, PHY back to `01`/`06`/`00`. So the override was what hid the connect.
  - Trigger (user, 2026-12-22): happens when Windows is restarted while the phone is charging. Fits the ADSP charger detection above (INFERRED); why the charging state carries over the restart is UNKNOWN.
  - Fix: `XhcReleaseHsPhy` in `XhcGetRootHubPortStatus`, gated by `PcdGarnetXhciPhyQuirks`, same writes and 20-poll delay as G105, prints `Xhc PHY released from non-driving mode`. Image G106 `b1ea556b…`, exported as `Mu_Basecore/0021`; PASS 2026-12-22 (OBSERVED: line printed, then Windows booted from the disk behind the hub). INFERRED side effect: plugging a charger at the menu could end a BC1.2 detection that lasts over 2 s.
  - Not left over by Windows (OBSERVED, G105): PHY reads `01`/`06`/`00` from poll 1 to 200 and is overridden later, with Windows gone. UNKNOWN whether PMIC state kept over the restart makes the ADSP do it.
  - Hub Ethernet `0BDA:8153` can switch to `0BDA:8151` (virtual driver CD, no NIC) about 8 s after Windows starts (OBSERVED 2026-12-22; also logged 2026-12-09, before this fix). Cause UNKNOWN; `Eject` over SSH did not bring it back.
  - SS retries: the G105 log shows 3 extra resets (`disable slot`) each for `0781:5591` and `0BDA:8153`, both reached at high speed. G107 `cdaece77…` = G106 + no SS retry on garnet (fix above), exported as `Mu_Basecore/0022`; PASS 2026-12-22 (OBSERVED: hub + 7 devices `OK` with no retry resets; C-to-A OTG adapter plugged at the menu also `OK`).
  - Harmless lines in the same log: `failed to connect driver - Not Found` (no UEFI driver for `2109:8817` billboard, `0BDA:8153` Ethernet, `25A4:9321`), `UsbBootIsUnitReady (No Media)` (after `05E3:0751`; INFERRED empty card reader), `Don't support multi-TT` (hub runs in single-TT mode).
  - Test image G105 `a0de9d45…`: if port 0 has no device and OPMODE bit3 stays set for 20 polls (~2 s), print `USBR <poll> <CFG0>` and clear `+94` bits 1:0, `+3C` bits 4:3, `+64` bit3. `USBQ` is now `<GUSB2PHYCFG> <GSTS> <PWR_EVNT> <UTMI_CTRL0> <CTRL2> <CFG0>`. PASS = `USBR` followed by a connect and `USB: … OK`. `USBR` without connect = the override is not the (only) block. No `USBR` = fault did not occur, proves nothing.
  - On a failure, before restarting: note how fastboot was reached, replug once, flip the USB-C plug, try the USB Storage entry, check volume keys. No single-boot bisecting.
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
