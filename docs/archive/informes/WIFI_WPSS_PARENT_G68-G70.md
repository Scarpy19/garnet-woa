# WIFI_WPSS_PARENT history (G67–G70) — archived 2026-12-08

Detail moved from `docs/informes/WIFI_WPSS_PARENT.md` (sections: Signature and 7280 trace follow-up; Storage and lifecycle follow-up; G68 build → G70 boot2). The owner doc keeps verdict, donor configuration, the G71 PIL_TZ gate, the TrEE audit and Test E. Read only when needed.

## Signature and 7280 trace follow-up

**OBSERVED:** CAT and embedded SYS PKCS#7 verify with OpenSSL `-noverify`; catalog INF and Authenticode SYS hashes match. Windows trust/chain unverified. CAB trailing PKCS#7 verifies, but content binding/trust unverified. SYS config reads at RVAs `0x38e0`, `0x3974`, `0x3a0c`, `0x3c18` call `0x9a830`.

**OBSERVED:** `lisa/Decompiled/DSDT.dsl:15064-79,15139-191`: QSM depends GLNK/IPC0/PILC/RPEN; WPSS additionally PEP0/SSDD/TFTP/PDSR, GSIV `0x26b`.

## Storage and lifecycle follow-up

**OBSERVED:** SYS formats `\Device\Harddisk%u\Partition0` and `\Device\Harddisk%u\Partition%u\` at `0x47168–178` / `0x47a60–70`; `ZwCreateFile`, `ZwWriteFile`, `ZwDeleteFile` imports exist. WPSS reachability, access and routing unknown; absence of UFS-related strings proves nothing.

**OBSERVED G67:** Get-Disk 0 USB SanDisk 57.3 GB GPT, 1 USB generic 0 GB RAW; no internal UFS/storage driver. Not a guarantee after changing drivers; raw USB disk still at risk.

**OBSERVED:** config reads `0x38dc–3a24` retain existing values on lookup failure; defaults unknown. Donor `UefiLoadedSubsysDetectionStatus=1` skips detection, not a proven safe-adoption switch.

**Lifecycle remains UNKNOWN:** already-loaded branch, reset/PIL, stop/unload and standby; user accepts WPSS stability risk. `DSDT.usb5.dsl:373–415` has RPEN/GLNK/IPCR, not donor PILC/TFTP/PDSR/SSDD/QSM; mandatory status unknown. G67 without parent node unbinds driver but cannot undo a shutdown in current boot.
## G68 build

User authorized controlled experiment. `Mu-garnet-g68.img` SHA256 `96b2a86fc3edc5536abadccc166e0f8f7091b1c2bb3075de9804ae854a3ebbbd`; G67 DSDT plus `WPSS` QCOM0AE2, dependencies GLNK/IPCR/RPEN, edge IRQ 619 (garnet Android fact and donor lisa). QCOM0A1E omitted; its necessity unknown. Exact compiled AML found once in FVMAIN at 5464048. KEP equals saved G66; `.g68.src`, `.g68.diff`, KEP source saved. (`Mu-garnet.img` restore-to-G59 rule since dropped; numbered images only.)

`drivers/qcsubsys7280-garnet/`: detection `0` checks UEFI, not proven safe; dynamic image config `0`, BinaryPath nonexistent, WPSSRestartEnabled `0`; TFTP/PIL/GLINK requirements retained. No donor resource files; no proof all PIL paths fail closed. WPP provider GUID not recovered.

## G68 AddDevice failure — OBSERVED
G68 clean, oem26 QCOM0AE2 Code 31, service stopped, no child/WLFW. Live `Device Parameters\Resources\BinaryPath` = `\??\C:\drivers\garnet-nonexistent-wpss\RWPS.bin`; class software WPSS values and IRQ 619 present. SetupAPI records problem status `0xc0000225`; Kernel-PnP event 411 at install says `0xc00000e5`, not the same status; exact failed call unproven.

Resource-path loader `0xbfe0–c188` / `0xc220` prepends `\DosDevices\` and opens GENERIC_READ. Caller `0x7d968` belongs to AMSS callback, not proof of WPSS resource loading.

G68 oem26 `.4402` supplied donor RWPS at existing `%13%\RWPS.bin`; Code31 `0xc0000225` persisted: resource-path hypothesis rejected as sole cause.

## AddDevice dispatch / one live iteration
OBSERVED SYS DriverEntry `0x10013c–150` registers WDF `EvtDriverDeviceAdd=0xc3490`. At `0xc3554–84` calls `WdfFdoInitAllocAndQueryProperty` with property `DevicePropertyDeviceDescription` (0), then `0xc3734–7f4` case-insensitively compares `UNICODE_STRING` against descriptor table `0x72200`; WPSS entry `0x72280` = **`Qualcomm Wireless Processor Subsystem Device`** → callback `0xbbe80`. No match hits literal `STATUS_NOT_FOUND 0xc0000225` at `0xc3868` / `0xc39a0`. A matched callback can also propagate errors; no proof which branch G68 used.

OBSERVED test: `.4403` oem27 changed only INF `%Device%` from `Qualcomm WPSS parent (Garnet experiment)` to exact table string; PnP registry/DeviceDesc changed; Code31/0xc0000225 persists. SetupAPI explicitly `service image path changed. Restart required`, then `Device not started`: **inconclusive whether AddDevice ran against new state**. No reboot; phone released. Unknown whether WDF query reads bus/PDO text or changed INF property. Need distinguish at a fresh approved boot or capture WDF/WPP trace; do not make further speculative registry edits. Prior resource loader `0x7c240` is AMSS callback, not WPSS callback; its behavior does not prove WPSS AddDevice needs RWPS.

## AddDevice 0xc0000225 trace

OBSERVED (SYS a53897d4):
- 0xc3490 AddDevice queries only DevicePropertyDeviceDescription (WdfFunctions+0x3f8, 0xc3554-84), WdfMemoryGetBuffer (+0x610, 0xc3684), RtlInitUnicodeString (IAT 0x140060378, 0xc36b0), then RtlCompareUnicodeString (IAT 0x140060298, 0xc3748, w2=1 case-insensitive) against table 0x72200 {UNICODE_STRING*, callback} stride 0x10. No '@'/';' strip, no HardwareID/second property. 0x72280 -> 0xbbe80. No match: literal 0xc0000225 at 0xc39a0 loaded at 0xc3868.
- 0xbbe80 shared by ADSP/SSDSP/CDSP/WPSS; status propagated 0xc37ec-0xc3874.
- WPSS branch 0xbdb00-0xbdb0c ([ctx+0x48] non-null) calls 0x84048. 0x84048 -> 0x827c8 (0x843e8): creates WDF collection ctx+0x6c8 (WdfFunctions+0x68, 0x82aa0), fills via 0xe8ce0 (0x82b34), returns 0xc0000225 at 0x82ca0 if WdfCollectionGetCount==0. Then 0x83ae0 (0x84510): returns 0xc0000225 at 0x83d88 if ctx+0x6c8 null.
- 0xe8ce0->0xe7930 enumerates subkeys (ZwEnumerateKey IAT 0x140060420), resolves each (0xe7758: RtlInitUnicodeString + WdfFunctions+0x728), calls 0x810b0(device, data, name).

INFERRED:
- Donor INF also uses %WPSS.DeviceDesc% and donor WPSS has no _STR, so a raw DeviceDesc would break donor too; the property is probably resolved. If raw, no INF change fixes it (Windows stores the @inf form); only DSDT _STR exact text bypasses it.
- After .4403 the remaining 0225 is most likely the empty interface collection: GUIDs in WPSS\Interfaces need live provider interfaces. GLINK-only still failed => GLINK provider absent too. INF/registry alone cannot fix; provider stacks and their ACPI/PD nodes must exist.



## AddDevice 0xc0000225 follow-up: key locations

OBSERVED (SYS a53897d4):
- 0xc3490 queries only DevicePropertyDeviceDescription; RtlCompareUnicodeString (IAT 0x140060298, 0xc3748), exact/case-insensitive, no '@inf,%x%;' strip. No match -> 0xc0000225 (0xc39a0, 0xc3868).
- 0xbbe80 -> 0x84048 (0xbdb0c). 0x84048 opens the DEVICE key: 0x84288 0x9bad0 -> 0xf378(w1=1) -> 0xe9228 -> 0xe7650; WdfDeviceOpenRegistryKey at 0xe76ec, KeyLocation=1 (REGKEY_DEVICE=hardware; DRIVER=2). 0x8436c 0xe9130 opens "Desktop" (0x1400fdd60) or "Mobile" (0xfdd70) under it.
- 0x827c8: ctx+0x6c8 = collection (0x82aa0); enumerates its subkeys (0xe8ce0 -> 0xe7930; ZwEnumerateKey IAT 0x140060420 at 0xe7ae0; WdfRegistryOpenKey 0xe7758, KEY_ALL_ACCESS 0xf003f at 0xe7860); 0x810b0 reads child values (DeviceObjectName 0x814f8, _UID 0x81b80). Count==0 -> 0xc0000225 at 0x82ca0. 0x83ae0 -> 0xc0000225 at 0x83d88 if ctx+0x6c8 null.
- 0xc0e28 reads WPSS values (UefiLoadedSubsysDetectionStatus, DynamicallyObtainedImageConfig, IgnoreWdogEnabled) via 0x9a830 from that hardware key (0xc1870), not the software key.
- IoGetDeviceInterfaces is not called in the 0xbbe80 graph (callers 0x7468/0xc8c8/0xe64a8); "Interfaces" is read at 0x9fda8/0xa0158, outside it.

INFERRED:
- Both INFs write WPSS\* to the software key ([.NT] HKR=software; .HW=hardware), so 0xc0e28 never sees them; UefiLoadedSubsysDetectionStatus defaults to 0 (check), failing when UEFI did not load WPSS.
- Desktop\0 should make the collection non-empty; emptiness cause unproven without WPP.

## Opus verification (2026-12-07, SYS a53897d4 + live WPP on G68/oem30)
OBSERVED, WPP: real control = cb[0] `{8601dcb7-ca1a-48b7-91b4-e113b7d2a655}` (WPP_GLOBAL_Control 0x1400769e0, INIT 0x1401002c8); `{a77e292c-…}` (cb[1]) gives no events. Capture: `logman create trace … -p {8601dcb7…} 0xffffffff 0xff -ets` + `pnputil /restart-device`; ETL `collect/2026-12-07-qcswpp/qcs3.etl` (record: size,0x90 | msgnum u16, 0x00aa | msgGUID | ts | sysinfo | args).
- Kernel-PnP: image loads, DriverEntry 0, AddDevice runs. Exit 1077 is irrelevant.
- AddDevice msg 0x1f→0x20 (0xc37cc): DeviceDesc **matched** → callback 0xbbe80. Desc/_STR hypothesis REFUTED (property resolves the `@inf…;` text).
- Failing chain: 0x9bad0 opens hardware key OK (msgs 64/65) → 0x11ab0 msg 19 (ctx 0x00010001) → msg 20 status 0xc0000225 → 0xbbe80 msgs 38/56 → AddDevice msg 35 0xc0000225.
- 0x11ab0 calls 0x1db18(dev,"TFTP",&key): device key (0x1d7c8 interface key {1d2ea81e-d2f1-401b-9394-cd16c01998eb} first, fallback 0x9bad0 hardware key, f94=1) → open `Mappings` — **absent → literal 0xc0000225 @0x1e1b0** → open `Mappings\TFTP` (absent → 0xc0000034) → read `Mappings\PathMappingKeyName` (absent → OK, returns TFTP key) → else open `Mappings\TFTP\<name>` (absent → 0xc0000034).
- Collection (0x82ca0/0x83d88), UEFI detection and Desktop sites were not reached; WPSS\* values in either key irrelevant to this failure.
INFERRED: donor WPSS ext INF has no Mappings (donor ADSP ext has `HKR,Mappings,"PathMappingKeyName",,"Default"`); retail probably gets it from the 1d2ea81e interface provider or another INF. Empty TFTP mapping should mean no RFS file served/written (unproven).
Fix (next test, hardware section [ParentHardware]):
`HKR,Mappings,"PathMappingKeyName",0x00000000,"Default"`
`HKR,Mappings\TFTP\Default,,0x00000010`
Expect next failure point to surface; re-run same WPP capture.

## Live loop .4407 (2026-12-07, G68)
OBSERVED: oem31 = .4406 + `[ParentHardware]` `HKR,Mappings,"PathMappingKeyName",,"Default"` + `HKR,Mappings\TFTP\Default,,0x10` → QCOM0AE2 **OK/started**, qcsubsys RUNNING (install-time 411 then OK after restart). No child device; QRTR node 13 still svc 0xf/0x33/0x42 only (no WLFW 0x45).
WPP (`it_4407.etl`): 0x84048→0x827c8→0x810b0 reads Desktop\0 `DeviceObjectName`="QWLN", builds `"%s.%s"` = `QWLN._ADR` (0x81664; `_STA` at 0x817c8 next), 0x906e0 sends IOCTL_ACPI_EVAL_METHOD_EX 0x32c018 ('AeiA') to the attached ACPI PDO → 0xc0000034 (msgs 432/435) → child skipped (msg 46) → collection empty → 0x827c8 0xc0000225 (msg 55) but 0x84048 zeroes it (msg 91, non-fatal) → device starts childless.
Next blocker = DSDT: `Device (QWLN)` under `\_SB.WPSS` with at least `_ADR` Zero, `_STA`. SC7280 reference: Galaxy Book2 Go DSDT (`downloads/adsp_acpi_reqs_20261129/dsdt/misc_samsung-galaxybook2-go_DSDT.dsl`): `_DEP` PEP0/MMU0/IPC0, `_PRR` WRST PowerResource, `_CRS` Memory 0x17A10040 (+0x80C00000 len 0xC00000 = WLAN FW mem) + ~32 edge IRQs (CE). Garnet values (CE IRQs, WLAN mem, _DEP names) must come from garnet Android DT; QCOM0A28 child (WLAN miniport) then needs its own driver.

## G69 QWLN + WLAN miniport staging (2026-12-08)
qcwlan7280.sys (09dd99c2) RE, PrepareHardware 0x140388a88: loops WdfCmResourceList (WdfFunctions+0x980/0x988); Memory: first 2 kept (mem0 = MSI target, logged `msi_low/high`, IOMMU-mapped 1 page; mem1 = FW region, mapped len); 3rd memory = error trace only; Interrupt: ≤32 (≥0x20 abort), idx <11 CE path, ≥11 DP-group path (if cfg flag 0x96e0). Fails unless ≥1 memory and ≥1 interrupt. Child HW ID = `<SS>\VEN_%s&DEV_%s[&SUBSYS_..&REV_..]` from Desktop\0 `_HID`; donor INF binds `WPSS\VEN_QCOM&DEV_0A28`.
G69 QWLN `_CRS` provenance: mem1 0x82A00000/0x300000 = garnet DT `wlan_fw_region` (icnss msa-fixed-region) OBSERVED; IRQs = garnet icnss CE0..CE11 SPIs (DT; Android irq_map edge) OBSERVED; mem0 0x17210040 = INFERRED (SC7280 donor 0x17A10040 = GICD 0x17A00000+0x10040; garnet GICD 0x17200000), garnet icnss DT has no msi_addr (only `membase` 0x22800000/0x800000, not given). Donor has 32 IRQs (SPI 768–799, CE+DP via MSI doorbell); garnet DT lists CE only → DP groups absent/misassigned (idx 11 = CE11). No `_DEP` (no MMU0/IPC0 on garnet); WRST stub methods.
Open: doorbell address and IRQ semantics (WPSS FW may use QMI-provided MSI data); donor BDF (bdwlan.e0x) ≠ garnet `bdwlan.1xx` (private Android dump); miniport may request WPSS reload/PIL (wpss.mbn deliberately not staged).

## G69 live (2026-12-08)
OBSERVED: loaded DSDT (HKLM\HARDWARE\ACPI\DSDT) SHA = G69 AML; QWLN present. QCOM0AE2 OK, no child, qcwlan not loaded. Restart refused ("pending reboot"): running qcsubsys rejects stop/remove (0xa5400 msg 209 0xc00000bb), so AddDevice's Desktop\0 child pass only runs at boot; live WPP around restart shows only state-machine msgs. PDO creation chain: 0x84048 → 0x83ae0 (only if 0x827c8 collection non-empty) → 0x88dc0 → 0x87c40 (builds `\VEN_&DEV_&SUBSYS_&REV_` IDs). Boot autologger armed for the next G69 boot to see QWLN._ADR/_STA results and 0x83ae0/0x88dc0 status.

## G69 boot trace (2026-12-08)
OBSERVED (`collect/2026-12-08-qcsubsys-boot/qcsubsys-boot.etl`): 0x810b0 → 0x906e0 `QWLN._ADR` and `_STA` OK (msg 435 status 0), child kept (msg 46/55 status 0), 0x835d8/0x83ae0 → 0x88dc0 builds child description (0x86998 VEN "QCOM", DEV "0A28"; 0x87820/0x87c40/0x88a28 status 0); AddDevice OK. No PDO: WdfChildListAddOrUpdateChildDescriptionAsPresent (0x8a64c in 0x8a420 ← 0x89e20 ← SM handler 0xcda20) and WdfFdoGetDefaultChildList (0x8514c in 0x84e60 ← SM handler 0xcdd70) are only reachable from state-machine tables (.data 0x14006ecd0/0x140071650/0x140073a80/0x1400749b0; events 0x1d/0x04); no WPP from them. 0x9fda8 registers arrival waits for each `WPSS\Interfaces` GUID: TFTP {107A41BF}, PIL {E2EB84C1}, GLINK {F9D15453}; only GLINK arrives (0xa1b20 msg 95).
INFERRED: SM waits for all listed interfaces before the "subsystem up → children present" event. Test .4408: Interfaces = GLINK only (needs boot; running qcsubsys refuses stop → restart impossible).

## .4408 result: child + miniport up, WLFW absent (2026-12-08)
OBSERVED: GLINK-only `WPSS\Interfaces` → child `WPSS\VEN_QCOM&DEV_0A28` (HW IDs `WPSS\VEN_QCOM&DEV_0A28;WPSS\QCOM0A28`) enumerated at boot, qcwlan oem32 RUNNING; confirms qcsubsys waited for TFTP/PIL interface arrival. qcwlan logs as plain text via TraceLogging/ETW `{bb6f5b93-635c-47be-816f-e895e77064a8}` (others in binary: 57e95397, 9edeb0ab, 5412704e; `collect/2026-12-08-qcsubsys-boot2/wl1.etl`). Sequence: ACPI SAR/Geo/6G methods missing (non-fatal); `SmmuInterfaceRegister` 0xc0000001 ("Failed to initialize SMMU"; no Qualcomm SMMU driver); SMP2P via QCOM0684 OK; PrepareHardware OK (`msa 0x82A00000/0x300000`, `msi_low 0x17210040`); D0Entry → `wlan_service_request_cnss: Failed to get service instance rc -2` → `WlanInitQMI fail 0xc0000001`; after child restart Code 10 / 0xC000009E; on restart `WdiInitializeCntl 0xc0000001` right after SMMU register. Missing cal files `wlfw_cal_0x.bin`, DPP/MAC file (non-fatal so far).
INFERRED next blocker: WPSS publishes servreg notifier (0x42 inst 111 = `msm/wpss/root_pd` per donor `wpssr.jsn`) but not WLFW; donor stack has PDSR (`ACPI\QCOM06DF`, PD service registry / locator, JSON `wpssr.jsn` + `wpss.qdb` via qcwlan_ext_wpss7280) that garnet lacks — analogous to Linux pd-mapper needed by WPSS user PDs. Needs DSDT `PDSR` node + PDSR base driver (not in repo) → stop condition. Secondary: Qualcomm SMMU driver interface.

## G70 PDSR (2026-12-08)
OBSERVED (user, G69 .4408 boot): Wi-Fi adapter briefly shown in Network Connections as "Disabled", then vanished — consistent with miniport creating the NIC then failing QMI/WLFW init.
qcpdsr (7280 CLS, `downloads/pdsr_20261208/`): binds `ACPI\QCOM06DF`; strings `\Device\IPC` (IPC router), `\Device\PDSR`, `JSON`/`Path`, `PDToSubsysDeviceMapping\<pd>\SubsysDevice`; donor ext puts `HKR,json\wpssr,"path",%13%\wpssr.jsn` (wpssr.jsn: `msm/wpss/root_pd`, qmi_instance_id 111, service `tms/servreg`). G70 adds `\_SB.PDSR` (_DEP GLNK, IPCR; donor also PEP0/IPC0). Package oem34 added on G69.
SMMU: qcwlan supports QCOM SMMU interface (qcsmmu7280 binds `ACPI\QCOM0A09`, needs `SMMC.bin` + SMMU500 params → would own apps-SMMU, high risk) or "MSFT IOSMMU"; reg value `enableSMMU` exists ("SMMU disabled by Registry"). First start continued past the SMMU failure to SMP2P/PrepareHardware (INFERRED non-fatal); fatality on restart path unproven. Not acted on.

## G70 boot2 parent WPP / adoption gap (2026-12-08)
OBSERVED: `collect/2026-12-08-g70-boot2/qcsubsys-boot.etl`, WPP message GUID `c1d4df4a-f149-35e2-5355-a166e5024b89`: msg64 = emitted event (ctx DWORD, event DWORD, QWORD); msg65 = compound state. Names/values verified against SYS a53897d4 enum pairs.
- ETL offset 0x6e30: event 0x57 IMAGE_NOTLOADED_IN_UEFI; 0x7b88/0x8168: 0x36 MAIN_FW_PATH_NOT_AVAILABLE; 0x8638: CHILDREN_ENUMERATED. Compound state reaches COMP_OPERATING, not proof firmware was adopted.
- RE: `UefiLoadedSubsysDetectionStatus` -> ctx+0xf7c (0xc1b38–58). Value1 clears ctx+0xf70 at 0xda964 (msg685): bypass detection as **not loaded**. 0xda354 emits 0x57 when f70==0. Separate `SubsysUefiLoadedImageAction` (ctx+0xf74): f70==1/action1 emits LOADED_IN_UEFI, action2 LOADED_IN_UEFI_NEED_RESTART (0xda2c8–e8).
- 0x9ea0–0x9f20: msgs515/518/520 -> PD_NOT_EXISTING (0x18). ctx+0x460==0 at 0xd4de0 bypasses 0x9f0e0(dev,11) notifier worker: this parent path did **not** register/ACK notifier111. PDSR running does not imply registration; no proof registration gates WLFW.
INFERRED: parent enumerates children without adopting firmware. Android provider-before-PIL ordering (`WIFI_ANDROID_SEQUENCE.md`) supports startup-order race; SSR requirement unproven.
NEXT: do not enable WPSSRestartEnabled/action2. Audit TFTP + PIL_TZ and real firmware path before proposing parent-driven restart; GLINK-only/no-PIL stack has no proven safe reload. Detection=0 alone is not adoption proof. Stop for approval before added nodes/drivers, TZ/PIL, reboot or SSR. No live changes.

## G70 boot2
OBSERVED `collect/2026-12-08-g70-boot2/qcsubsys-boot.etl` sha256 `04d05719…` (61440 B = 15×4096 cap; 01:54:05–26): 915 qcsubsys WPP events undecodable (no TMF; PDB `Z:\b\WP\subsys\rel\10.8\ARM64\Release\qcsubsys7280.pdb`). qcwlan `{bb6f5b93}` text, in order, only: `MP: Registry: disable6GCountryBitmap. Use default value, Registry Length=0, Require=32`; `MP: Registry: RoleEdcaParam. Use default value, Registry Length=0, Require=32`; `MP: ParseDisallowedAuthCipherAlgorithmsPattern successfully`. ETL ends 4 ms later: no qcwlan SMMU/servreg/WLFW text, stop point not visible here (`.4408` wl1 sequence owns it). Device now Code 10 `0xC000009E`, qcwlan stopped.
OBSERVED QRTR now (`qrtr_lookup.ps1 -Scan`, v1): node 13 = 0xf/128, 0x33/3, 0x42/111; node 1 = 0x40/1; no 0x45 WLFW. INFERRED 0x42/111 = `tms/servreg` locator of `msm/wpss/root_pd` (wpssr.jsn) → locator up, WLFW service absent.
qcpdsr: `WppRecorder_TraceGuid` `{8626d8e5-081f-48d7-a01a-040ef269652b}` = GUID at 0x1aff8 of installed `qcpdsr.sys` (`c0f4b70a…`; repo build `7f3ba039…`). 60 s live logman session on it, no device restart: 0 events (`collect/2026-12-08-g70-boot2/pdsr1.etl`). WPP providers are absent from `logman query providers` generally (qcsubsys `8601dcb7` too), so that is not evidence. UNKNOWN whether WPSS ever queries the locator: no query observed; idle window cannot prove absence.
