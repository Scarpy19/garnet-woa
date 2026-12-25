# USB host in UEFI

Owner of xHCI host facts. Since G89 the images use the open-source Mu `MdeModulePkg` XhciDxe plus project patches; G80/G82 (images deleted) keep the Qualcomm stock binary. Evidence: per-boot log (`the per-boot image history`), diffs in `the private UEFI source history`.

## Host driver

- Symptom (external user): Sitecom ACN-5003 hub, Terminus FE1.1s (`1a40:0101`), fails on the Qualcomm XhciDxe `708007cf9dd17307…`: `XhcControlTransfer: error - Device Error, transfer - 100`, `failed to set device address`. Our hub `214b:7250` worked. INFERRED from the binary: a single Address Device attempt.
- Fix: Mu XhciDxe from source with the same FILE_GUID `B7F50E91-A759-412C-ADE4-DCD03E7F7C28`, so it loads in its place. Compatible with Qualcomm `XhciPciEmulationDxe` (RE).
- Two problems solved on the way:
  - Data-stage DMA into the caller's buffer is not coherent (DSDT USB0 `_CCA=0`): `bMaxPacketSize0` read 0 (G86). Fixed with a bounce buffer for all URB data (G87).
  - The emulated MMIO window was too short: `XhcReadExtCapReg: Pci Io Read error - Invalid Parameter at 36`. Fixed in G89 (`uefi/xhci-emul.json`): at `0x1720`, `orr w8,w26,#3` → `mov w8,#0xd800`; emulation `e3d1b9bb…` → `51501316…`.

| Image | Change | Result |
|---|---|---|
| G83 `0092160d…` | Mu XhciDxe | invalid test: GPU DIAG still in the tree, stopped before USB |
| G84 `70cf29b1…` | clean G82 + Mu XhciDxe | FAIL: device descriptors unreadable |
| G86 `c9d45052…` | + reject print | showed MaxPkt 0 |
| G87 `0e787e62…` | + DMA bounce | OK, both hubs, Windows boots |
| G88 `c50e3cec…` | + `USB: … OK` line | OK |
| G89 `f9bacaf9…` | + MMIO window | OK: 93 devices, 0 problem |
| G96 `58f4ba5e…`, G97 `568d0961…` | + PR #1 and 0012–0018 | OK; G97 also on the external ACN-5003 (external user) |
| G98 `92be019d…` | + 0019–0020 | OK on our hub; not tested on ACN-5003 |
| G106 `b1ea556b…`, G107 `cdaece77…` | + HS PHY release, no SuperSpeed retries | OK (below) |

## Patches (`uefi/patches/Mu_Basecore/`)

- `0005-xhci-mu` source switch, bounce, diagnostics; `0006-usb-ok-line`.
- PR #1 (external contributor): `0007` slot-init retry and failure lines; `0008` keep a pending slot across port-change events; `0009`/`0010` root-reset fallback and retry, DWC3 quirks; `0011` SM7435 HS PHY tune (stock `qcom,param-override-seq`, MMIO `0x088E3000`).
- Follow-ups: `0012` gates PHY/DWC3 changes behind `PcdGarnetXhciPhyQuirks`; `0013`–`0018` make reset, pending-slot and retry handling safe; `0019` rejects a `MAX_UINT32` or in-reset PORTSC; `0020` fixes the hub port 14/15 route alias.
- `0021` HS PHY release; `0022` no SuperSpeed retries.

What fixed the external hub: the full PR set, OBSERVED (external user). The decisive part is INFERRED to be the PHY tune, the only effective register change: `Xhc PHY 6c/70/74 83838383/CBCBCBCB/1E1E1E1E -> 67676767/CBCBCBCB/14141414`. The DWC3 registers already held their target values.

## Screen lines

- `USB: %04x:%04x class %02x speed %d addr %d tier %d port %d OK` = device configured.
- `Xhc PHY released from non-driving mode` = the late-plug fix acted.
- `XhcControlTransfer reject: Dev %d Spd %d MaxPkt %d Req %02x Val %04x Len %d` = Mu reject guard.
- `Slot %d address not assigned successfully. Status = %r CC=%d PORTSC=0x%08x …` = Address Device failure; `CC=` 4 = USB Transaction Error, 17/19 = wrong context.
- Harmless: `failed to connect driver - Not Found` (no UEFI driver, e.g. `2109:8817`, `0BDA:8153`, `25A4:9321`); `UsbBootIsUnitReady (No Media)`; `Don't support multi-TT`.

## Late plug not detected (fixed in G107)

- Symptom (user, 2026-12-22): a hub or the passive C-to-A OTG adapter plugged once the UEFI menu is up is sometimes never detected; an unpowered hub does get power; only a reboot helps. OBSERVED failing: G99, G102, G103. **Intermittent: a single pass clears no image, do not bisect by one boot each.**
- Trigger (user): Windows restarted while the phone is charging. UNKNOWN why that matters.
- **Cause:** the HS PHY (`0x088E3000`) is left in non-driving mode.
  - OBSERVED (G103, failing boot): port 0 stays `sc=000002A0`; UTMI_CTRL0 (`+3C`) goes `01->09` and CTRL2 (`+64`) `06->0E`, and both stay. Good boot: `01`/`06`, `sc=000206E1`.
  - OBSERVED (G105): clearing the override gave a connect about 0.7 s later, then hub + 7 devices `OK`.
  - OBSERVED (static, ADSP image in a private G99 dump): function `0xA003AA78` writes exactly these bits and does not undo them; no UEFI binary does. INFERRED: it is the writer, during charger detection, racing with the connect. UNKNOWN: whether a clean ADSP stop in Windows would prevent it.
- **Fix (`0021`):** `XhcReleaseHsPhy`: no device and OPMODE bit3 set for 20 polls (~2 s) → clear `+94` bits 1:0, `+3C` bits 4:3, `+64` bit3. OBSERVED PASS on G106. UNKNOWN: a charger plugged at the menu could lose a BC1.2 detection longer than 2 s.
- **SuperSpeed retries (`0022`):** SS-capable devices were reset 3 more times looking for a speed this USB 2.0 port lacks; now skipped. OBSERVED PASS on G107: adapter + `0781:5591` and hub + 7 devices `OK`.
- OTG adapter regression (user 2026-12-15): resolved. G108: Windows runs from `0781:5591` on the adapter alone (OBSERVED, SSH, boot 2026-12-22 19:31:17). INFERRED: same fault as the hubs.
- The boot menu list is a snapshot: a late device needs the USB Storage entry.
- Trace for a recurrence: private `usb-port-diag.g103.diff`, `phy-release.g105.diff`. `USBP <poll> p<port> sc=<PORTSC><<previous> c=<USBCMD> s=<USBSTS>`; `USBQ <GUSB2PHYCFG> <GSTS> <PWR_EVNT_IRQ_STAT> <UTMI_CTRL0> <CTRL2> <CFG0>`; `USBR` = PHY released. No `USBP` = controller never started; PORTSC bit0 = 0 after the plug = no connect reaches the controller; bit0 = 1 without `reset port` = lost in software.

## Open

- USB-C hub with 3 ports (USB-C, HDMI, USB-A) does not work: transaction error (OBSERVED, user, reported 2026-12-24). Model, VID:PID and image not recorded; cause UNKNOWN. Not investigated (user: note only).
- Hub Ethernet `0BDA:8153` can switch to `0BDA:8151` (virtual driver CD, no NIC) about 8 s after Windows starts (OBSERVED 2026-12-22 on G106; also 2026-12-09). Cause UNKNOWN; `Eject` over SSH did not bring it back.
- FVMAIN free: 1088 B in G107, 576 B in G108. A larger USB change needs space elsewhere.
- MINORs, static, no effect seen: SET_ADDRESS(0) fallback not bound to the current route; no aggregate retry deadline; `XhcGetRootHubPortStatus` does not reject a `MAX_UINT32` PORTSC.
