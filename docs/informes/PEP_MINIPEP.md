# PEP / miniPEP and BSRC provider

Current runtime state is owned by [STATUS.md](../STATUS.md); boot evidence is recorded in the per-boot image history. This reference records design and RE only.

## Provider ABI (OBSERVED)
- `qcspi8380.sys` discovers `{55BECA03-BA2C-4FBC-9EFC-EE8ECA56F0C7}` (`IoGetDeviceInterfaces` RVA `0x1d2d0`), opens its first link, then requests `{A0E1DD36-DFB9-4C0E-BBAA-78F0746BE181}`, v1/`0x28`, through KMDF index 177 (`0x1d620`/`0x1d7a8`). `qcsmmu7280.sys` consumes 55BE at RVA `0x115dc`; it is not its publisher. `qcgpi7280.sys` has neither GUID. Evidence: archived sources below; `drivers/minipep/minipep.h:18-29` owns the live C layout.
- `qcpep7280.sys` image base `0x140000000`: registration path `0x2517b0` calls `WdfDeviceCreateDeviceInterface` at `0x2538fc`; `0x47ad8` adds A0E1 (`0x47b04`, query config `0x47c50..0x47cc0`). The same WDFDEVICE publishes 55BE and answers A0E1. Its table is `{Size=0x28, Version=1, Context=NULL, Ref/Deref=0x46050, Cb=0x20e50}`.
- Callback `0x20e50` rejects IRQL>PASSIVE with `0xC0000022`; otherwise it calls `0x21ea58(stream,&DevList@0x1fcb18,dynamic=1,1,0,NULL)`. qcspi passes a filtered `AeoB` stream and consumes no output (`0x1d1bc..0x1d1d8`). The real parser's `dynamic=0` parse failure bugchecks `0x14E,"PEP","AcpiParsing",0,0`; do not feed an unvalidated stream to real qcpep. **UNVERIFIED:** the reported `0x20e50`→`0x21ea58` call graph and dynamic=0 failure were not replayed (2026-11-28 verification (docs/archive/2026-11-28-topic-merge.tar.xz)).
- Other qcpep QIs: `99F8BBDB-5B65-444B-ADBE-5B87EFEDD76C`, `09195DAE`, `A1A32CE8`, `902FE583`, `FF4F9890`, `ECBE47A8`; their ABIs remain UNKNOWN. qcsmmu `0x5b0f0`=55BE, `0x5b080`=A0E1, `0x5b130`=99F8 (RVA uses `.rdata` delta `0xe00`). **UNVERIFIED:** absence of qcsmmu publish xrefs (2026-11-28 verification (docs/archive/2026-11-28-topic-merge.tar.xz)).

## miniPEP rationale and boundary
- `qcspi` calls `PoFxRegisterComponentPerfStates` at `0x12098`, Flags=0, reads a 48-byte descriptor, and changes/queries state at `0x124f0`; provider discovery alone is insufficient. The local provider therefore supplies one 19.2 MHz PoFx state. Its source is `drivers/minipep/`; current outcome belongs in STATUS.
- `Device(PEP0)` is `GRNT0001`; `SP12` depends on `PEP0,QGP1` (`DSDT.usb5.dsl:325-368`). Restrict PEP notifications to `\_SB.SP12`; never register twice (no PEP unregister API). The local driver has no MMIO and need not parse BSRC content.
- `KepTouchClocks` enables `gcc_qupv3_wrap_1_m_ahb_clk`, `_s_ahb_clk`, `gcc_qupv3_wrap1_core_2x_clk`, `_core_clk`, `_s3_clk` pre-EBS; evidence `KernelErrataPatcherLib.c:33-39`, STATUS and recipe log:170. This corrects the earlier three-clock claim.
- Donor `qcfakepep` commit `3e5e052b2de21fa63e7303a6e34b65f7796cd008` is an ARM64 WDM reference only: it publishes 55BE/A0E1 but maps/writes SM8250 EPSS MMIO and has no PoFx. Do not port it unchanged; no license/SPDX was found.

## Donor PEP and rails (reference, not deployment)
- lisa/a52sxq PEP0: `QCOM0A17`/`PNP0D80`, `_DEP=IPCC`, 11 IRQs; X1E uses `QCOM0C17`. Donor SPI `SP14` is `QUP_1_SE_5`, MMIO `0xA94000/0x4000`, IRQ `0x186`, `_DEP={PEP0,QGP1,MMU0}`. No examined phone donor has a QUP/QGP/MMU PEP `DEVICE` config; X1E `I2C9` is format-only: `gcc_qupv3_wrap1_{core,core_2x,s0}`, wrap AHB, `ICBID_*` BUSARB, `0x0927C000/0x0682`, `0x05F5E100/0x02FAF080`, `0x1388/0x0BB8`.
- lisa TSC1 uses `LDO2_C` 1.8 V and `LDO7_C` 3.3 V; inferred garnet analogues are `touch_vddio` 1.8 V and `ldoe9`/`pm6150l_l9` 3.224 V. Their Windows state is UNKNOWN. Garnet RPMh names include `cx.lvl`, `mx.lvl`, `ldob*`, `ldoe*`, `ldog*`, `ldod1`, `smpb*`, `smpe8`; donor `PPP_RESOURCE_ID_*` names are not portable.
- Candidate MMU0 (`QCOM0A09`) would map `0x15000000/0x100000`; its IORT evidence is archived—see [archive index](../archive/INDEX.md#archive-index). It is unnecessary for the local provider and unsafe without ownership validation. Candidate QUP SIDs `0x43`/`0x56`, CB51/52 and `MmMapIoSpaceEx` are reference-only.

## Windows rail voting (qcpep; reference, not deployed)

- Donor WoA DSDT (OBSERVED): qcpep receives power policy in `PEP0` packages (`LPMX`/`LPXC`, DSTATE/FSTATE/PSTATE) — e.g. `downloads/x1e_dsdt_2026-11-27/yoga-dsdt.dsl:27885-27990` `PMICVREGVOTE("PPP_RESOURCE_ID_LDO9_B", 1, 0x002D2A80, 1, 0x07, 0)` (6-field; 8-field adds `"HLOS_DRV","REQUIRED"`), disable form all zero. `duo8350_DSDT.dsl:8819-8990` uses `LDO9_C`/`LDO6_C`; Renegade touch doc votes `PPP_RESOURCE_ID_LDO28_A, 2856000 mV` on D0 with `DELAY 10000` + `TLMMGPIO`, off on D3. Touch device `_DEP {PEP0,…}`. INFERRED garnet analogue: `PPP_RESOURCE_ID_LDO9_E`, `0x003131C0` (3,224,000 uV), enable 1, mode `0x07`, on D0, off D3.
- `qcpep7280.sys` contains the RPMh voting implementation: strings `PmicVregVote`, `PmicVregVoteData`, `AddPmicVregVoteResource`, `RpmhCommit`, `rpmh_lite_issue_command_set`, `PppRpmhInterface.c`, `SetupRpmhInterface`, `DispatchRpmhRequest`, client drivers `HLOS`/`DISPLAY`. No separate `qcrpmh*.sys`/`qcaop*.sys` in the examined pack. UEFI `RpmhCrDxe` exposes `GUID_DEVINTERFACE_RPMH_CR` `7e735ed4-d6b6-44a7-9c55-075e4e0c9a4e` / `6279008e-9a20-4ac7-87b9-0ef233f661a8` (`RpmhWrite`, `RpmhEnableVreg`, `RpmhSetVregVoltage`, `RpmhSetVregMode`) but that is UEFI-side CrDK, not a Windows PnP interface minipep can open. Direct RSC DRV TCS MMIO is possible but unsafe (Linux `rpmh-rsc.c` v3: TCS stride `0x2A0`, CMD stride `0x24`, `RSC_DRV_CONTROL=0x24`, `CMD_ENABLE=0x2C`, `CMD_ADDR=0x38`, `CMD_DATA=0x3C`, `TCS_AMC_MODE_ENABLE=BIT(16)`, `TRIGGER=BIT(24)`); it bypasses aggregation/sleep-wake caches and risks WHEA on protected MMIO.
- Recommendation (not applied): keep qcpep for touch — add touch device `_DEP {PEP0,…}` + `PEP0` package with the D0 `PMICVREGVOTE`/`DELAY`/`TLMMGPIO` item and D3 disable. UEFI pre-EBS votes are bootstrap only; resolved UEFI/AVDD ABI is in `docs/archive/informes/TOUCH_POWER.md`.

## Unknowns
- Exact PoFx perf-set semantics beyond the accepted single state; A0E1 variants other than v1; real resource-content need after the first transfer; `ldoe9` and TLMM mux state. Do not infer operational state from a loaded driver.


## Archived identifier ledger
Retained donor/RE identifiers: PEP IRQs `0x21a,0x21b,0x21c,0x21d,0x25,0x3e,0x3f,0x265,0x10d,0x113`; QRD QGP IRQs `0x00000137,0x00000138`; IPCC `0x105,0x106,0x107,0x2ea`; MMU candidate secondary range `0x151da000/0x00000020`; parser/lookup RVAs `0x1fd1b0,0x21150,0x21580,0x2175c0,0x21af30,0x21bb00,0x21ca38,0x21ee44,0x21ef30,0x23b78,0x243f8,0x24a358,0x25456c,0x76aa0,0x77790,0x781b0,0xbabf0`; consumer call-chain `0x1cc00,0x1db44,0x1d8b8,0xfe3c`, access `0x1f01ff`, context byte `0x1c1`, IOCTL `0x0032c004`, retry `0x80000005`, config read `0x1214c`. Donor source IDs: `8d5ca34c-ae83-4a2a-9dd1-a74ffead548b`, `a6fe1d5f…`, `qcom-qrd7325_DSDT.aml`, `yoga-dsdt.dsl`, `qcom06c2`, `qcom0a10`, `qcom0c09`; donor SP14 range `0x00a94000/0x00004000`. Archived `BSRC_CONSUMERS_RE.md`, `QCPEP7280_RE.md`, and `efi_evidence/acpi/IORT.dsl` are DEADREFs: see [archive index](../archive/INDEX.md#archive-index).

`0x00000186`, `0x00100000`, `0x05`, `0x07`, `0x114`, `0x115`, `0x178`, `0x33`, `0x3e750`, `0x3ee70`, `0x3f020`, `0x47c64`, `0x47c9c`, `0x5a2f0`, `0x3e750`, `qcom06c2`, `qcom0a10`, `qcom0c09`, `dsdt.dsl`, `bsrc_format.md`.

Additional donor package fields retained: `0x4f`, `0x61`, `0x63`, `0x64`, `0x69`.

Exact retained forms: `0x001b7740`, `QCOM06C2`, `QCOM0A10`, `QCOM0C09`. 
Sources merged (archived 2026-11-28): `MINIPEP_DESIGN.md`, `PEP_DONOR_DSDT.md`, `PEP_LISA_DEVICES.md`, `PEP_RAILS_MAP.md`, `PEP_VARIANTS_DIFF.md`, `QCFAKEPEP_REVIEW.md`, `QCPEP_BSRC_CALLBACK_RE.md`, `QCSMMU7280_RE.md`, `BSRC_PROVIDER_PROTOCOL.md`; drafts: `collect/2026-11-28-workdirs.tar.xz`.
Sources merged (to archive 2026-11-28): `_research_pep_rails.md` (Windows-rails/PEP voting section).
