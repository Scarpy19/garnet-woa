# Windows battery — owner (working)

Firmware path: [ADSP_LOAD_PLAN.md](ADSP_LOAD_PLAN.md). Evidence: `the per-boot image history`.

## 1. Status and configuration

- OBSERVED: works on 23H2 (G57, 2026-11-29; clean recipe G59 `27f02bc5…`) and on 25H2 with the kit packages (G107, 2026-12-22): `Win32_Battery` = `N16_5100mah`, charge and AC state shown, no interrupt storm.
- Needs an image whose UEFI has already started the ADSP. Install: [INSTALL.md](../INSTALL.md#6-install-the-drivers).

| ACPI node | INF | Service | `.sys` SHA-256 prefix | Role |
|---|---|---|---|---|
| `QCOM06C2` | `qcipcc8280.inf` 1.0.4195.6501 | `qcipcc` (Boot) | original `bce9d92d`; **must be the patched binary** | IPCC transport |
| `QCOM06E1` | `qcrpen.inf` | `QCRPEN` | `eb8daa7d` | reset/power/error notifier |
| `QCOM0684` | `qcglink7280.inf` 1.0.4195.6501 | `qcGLINK` | `42d59dc4` (signed, mutex-patched G7) | GLINK/SMEM transport |
| `QCOM068E` | `QcPmicGlink8280.inf` | `qcpmicglink` | `b6ca4a48` | `PMIC_RTR_ADSP_APPS@lpass` channel |
| `QCOM062A` (`BAT0`) | `qcbattminiclass8280.inf` | `qcbattminiclass` | `11c651ea` | battery miniclass |

**Hazard:** never install `qcsubsys8280.inf`, `qcpilext8280.inf` or `qcsubsys_ext_adsp8280.inf`. Their `SubsysUefiLoadedImageAction=2`, `ADSPRestartEnabled=1` and `FreeReservedMemory=1` would restart the UEFI-loaded ADSP. `QCOM061B`, `QCOM06E0`, `QCOM060D`, `QCOM0696` are intentionally absent from the DSDT.

## 2. ACPI nodes

Five plain devices under `\_SB`: **IPCC** `QCOM06C2` (`Memory32Fixed 0x0ED18000/0x1000`, one level/high/exclusive GSIV **261** = SPI 229+32), **RPEN** `QCOM06E1`, **GLNK** `QCOM0684`, **PMGK** `QCOM068E` (`_STA=0x0B`, empty `_CRS`), **BAT0** `QCOM062A` (`_STA=0x0F`, empty `_CRS`); `_DEP` chain IPCC→RPEN→GLNK→PMGK→BAT0. No `_SUB` alias, no donor `ABD`/UCSI methods.

DT values (OBSERVED `garnet.dts`): SMEM `0x80900000/0x200000`; ADSP GLINK remote PID 2, label `lpass`, mbox client 3/signal 0; SMP2P host 2, IPCC client 3, signal 2. Do not copy the X13s donor IRQs `0x105/0x106/0x107/0x384` or `0x17C0000C`.

## 3. GLINK registry profile

`HKLM\SYSTEM\CurrentControlSet\Services\qcGLINK\Parameters`, written by the kit INF: `Version=1`; `HWMutexReg_PA=0x01F40000`, `HWMutexReg_Size=0x20000`; `TZ_WONCE_PA=0x01FD4000`, `TZ_WONCE_Size=8`; `IPC_REGISTER_PA=0x0ED1800C`, `IPC_REGISTER_Size=4`; subkey `SMP2P_interrupts`, entry `\0` = `Host=2`, `Processor=3`, `irq=2` (ADSP); entry `\1` is WPSS ([Wi-Fi](WIFI_SMP2P_PROBE.md)).

- **Hazards:** a wrong MMIO value can cause a WHEA; the hardware mutex at `0x01F40000` polls with no timeout, so wrong signalling is a silent stall. IMEM `0x146AA000` and AOP `0x0C300000` are rejected substitutes. Do not use the donor `RPM_MSG_RAM_PA=0x00778000`.
- Each missing value gives `0xC0000034` at start (static RE, `0x140012550`).
- `TZ_WONCE_PA` CONFIRMED (G58, read-only): TCSR `0x01FD4000` holds an 8-byte pointer to the `SIII` header at `0x80AFF320`, which gives SMEM base and size.

## 4. qcipcc interrupt storm (fixed)

- Symptom: DPC watchdog `0x133` on the first G57 boot (dump archived, `dumps/ARCHIVED.md`).
- Cause (static RE): `qcipcc8280.sys` maps a hardcoded `0x400000/0xfd000`, ignores `_CRS`, and its ISR always claims the interrupt. On garnet the real level source was never acknowledged.
- Fix: map `0x0ED10000/0x9000`, so client 0 lands on `0x0ED18000`, and skip the out-of-page probe at `+0xfc000`. Bytes, hashes: [patch notes](../../drivers/qcipcc-patch/README.md).
- Evidence: later G57 boots and G59, `%Interrupt=0`, no storm.
- Interface used by qcGLINK: GUID `{21E230EE-F762-4E86-AF75-0AA920EF6422}`, size `0x50`, version 1. INFERRED: the TX doorbell goes through it with client 3 / signal 2, not through `IPC_REGISTER_PA`.

## 5. GLINK start race (code 31)

- OBSERVED once on 23H2, on the first boot after reinstalling qcipcc: qcGLINK opened `\Device\IPCC` before qcipcc had created it → `0xC0000034`, code 31. It does not retry (`0x14003a5c0` → `0x14000ff48` → `0x14001011c`). The next boots were fine. `_DEP` does not order AddDevice.
- If it happens: restart, or `pnputil /restart-device "ACPI\QCOM0684\0"`.
- Not chosen: `GarnetGlinkBootFix` startup task — used at first, retired 2026-12-10; two boots without it were fine.

## 6. Check and roll back

- Check: `Get-Service qcipcc,QCRPEN,qcGLINK,qcpmicglink,qcbattminiclass`; `Get-PnpDevice -Class Battery`; `Win32_Battery`; `powercfg /batteryreport /output C:\battery-report.html`. A loaded driver is not a working channel: `QCOMBATTMGR` and nonzero battery data are the proof.
- Roll back: `REMOVE_DRIVERS.cmd`. If Windows does not start, boot G48 `d54d3751…` (no ADSP) and remove them from there. Never use qcsubsys/qcpil as recovery.

## 7. Values Windows gives

- OBSERVED (25H2, boot 2026-12-26 02:25:05, on battery): `root\wmi` `BatteryStatus.DischargeRate` is always 0; `PowerOnline` and `RemainingCapacity` are right. Measure drain by capacity over minutes (`collect/gpu/power/2026-12-26-heat/heat.ps1`). The phone also feeds the USB SSD and the hub: the figure includes them.
- Static: the miniclass copies state, capacity, voltage and rate unchanged from opcode `0x01`. The ADSP does compute a rate for that opcode (OBSERVED in its code), positive while discharging; Windows expects a negative one, so the value may show up in `ChargeRate` instead of `DischargeRate` (INFERRED). Capacity probably moves in 1 % steps, about 189 mWh (INFERRED): short measurements by capacity prove little.
- Not run yet: `paired-probe.ps1` (read only, on battery) compares the raw rate with both Windows fields; `check_rate.py` judges it. Study: `collect/windows/2026-12-26-battery-values/adsp-pc/ADSP.md`, which supersedes the zero-rate explanation of `REPORT.md` beside it.
- Not chosen: fuel gauge over SPMI (protected read, WHEA risk). Sending `0x30` ourselves: needs a change in `qcpmicglink`, and is not needed if the probe passes.

## 8. Protocol notes and closed questions

- BattMngr over PMIC GLINK (static): 12-byte header `{owner,type,opcode}`, owner `0x800A`, request/response type 1, notification 2; status `0x01`, notification request `0x04`, notification `0x07`, info `0x09`, property get/set `0x30`/`0x31`, charge limit `0x48`. UNKNOWN: whether the platform accepts each one.
- Not chosen: reading charger register `+0x58` to interpret `fv=0x83` (G50) — the ADSP controls the charger as in Android.
- Not chosen: own ChargerEx gauge driver — the Qualcomm chain works.
