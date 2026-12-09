# P7 Driver Verifier boot hang

## Scope

P7 test configuration and its three boot-separated results. Kernel Driver Verifier configuration was `verifier /standard /faults /driver Ft3683Touch.sys` (flags `0x001209bf`; low-resource faults 600/10000 after eight minutes), plus five KMDF verifier values under `Services\Ft3683Touch\Parameters\Wdf`. Evidence log: `the per-boot image history:247-248`.

## Boot results

- **OBSERVED — Boot A:** G48 `d54d3751`, Ft3683Touch 1.0.16.2, both verifier configurations enabled: after UEFI `App Log Flush : 0 ms`, no Windows spinner; forced capture `dumps/ramdump_p7verifier_d54d3751_20261129_104159`. Validation was 50/50; `RST_STAT=0x42` (forced). Driver Verifier low-resource faults could not have started before its eight-minute delay.
- **OBSERVED — Boot B:** G8b `51b1854c`, which has no touch ACPI node and therefore cannot load Ft3683Touch, with the same registry settings: identical pre-spinner hang for over five minutes.
- **OBSERVED — recovery and Boot C:** User-approved PC-side offline recovery removed six kernel Driver Verifier values and five KMDF verifier values from the USB `SYSTEM` hive. Hive SHA-256 changed `81522958…` → `793d82cb…`; backups and `unverify.reg` are in `collect/2026-11-29-p7-verifier-offline/` (hive backups deleted 2026-11-30, user). G48 then booted Windows build 22631; BT worked; `verifier /querysettings` reported flags `0x0`; `ACPI\FTTS3683\0` was OK. `fsutil dirty query C:` remained Dirty (already dirty when offline-mounted); `chkntfs /x C:` excludes autochk.
- **INFERRED:** This platform hangs during kernel Driver Verifier initialization, independently of Ft3683Touch loading; it is not evidence of a Ft3683Touch defect. The responsible Driver Verifier component/flag (including DDI compliance `0x20000`, Special Pool, or `/faults`) is **UNKNOWN**. KMDF verifier alone was not tested.

## Findings

- **OBSERVED:** Low-DDR bounded PE scan (`dump_scan.py modules`, `0x80000000–0x82000000`) finds `winload_prod.pdb` PE at PA `0x81188000`. A PE's presence in retained RAM does not establish execution in this boot.
- **OBSERVED:** `whea_from_dump.py` finds an `ntkrnlmp.pdb` PE at `0x800000000`, image preferred VA `0xfffff800b6090000`, RSDS `7a245c55-b380-53fe-370f-d9643ad7fe5a`, age 1; then fails with `unmapped PA 0xf80` before page-table validation. The PE has **file-layout** sections: `.text` RVA `0x200000`, raw `0xd0000`; `.data` RVA `0xc00000`, raw `0x999000`. Thus treating physical `base+RVA` as live kernel data is invalid. `KiInitialProcess` candidate DTB at that invalid location is zero. No validated TTBR, loaded-module list, kernel stage, bugcheck data, or WHEA record was obtained.
- **OBSERVED:** High DDR byte search finds `Wdf01000.pdb` at `0x8015c530c`, within a PE-header size range beginning `0x80152a000`. `Ft3683Touch.sys` ASCII occurs at `0x80d3d1089`, `0x8198a4882`, `0x8b7191f3c`, `0x8b7191f88`, and `0x908c72639`; these strings are not evidence of an image load. No ASCII `Ft3683Touch.pdb` or `verifier.pdb` hit in the four full DDR files; this does not exclude modules without those strings or noncontiguous images. PE presence is not execution or evidence of current boot.
- **OBSERVED:** The purported UEFI log region contains a fastboot/Android-loader sequence: `Handling Cmd: boot` at `0xa7608fcf`, followed by `App Log Flush : 106 ms` at `0xa7609b27` and `Exit EBS [12829] UEFI End` at `0xa7609b70`. This is **not** the reported `0 ms` screen line, and belongs to the fastboot/Android-loader chain, not a demonstrated Windows EBS event. Other content in the region includes unrelated Windows package strings. No current-Windows-boot log tail or nonce was established.
- **UNKNOWN:** Per-CPU PC/LR/SP and captured TTBR: `load.cmm` lists no explicit TZ/hypervisor CPU-context region, and no validated context was decoded. No credible stack unwind or same-boot stack candidates obtained. No validated `KiBugCheckData`/BCP or WHEA result; zero bytes at invalid `base+RVA` are not a bugcheck result. No validated `Vf*`, `MmVerifierData`, registry-hive Verifier flags, or current `Ft3683Touch.sys` loaded state. No reliable current build/WinRE identification: residual package strings including 22620 do not identify the running OS.

## Verdict / next action

- **INFERRED, high confidence:** Do not enable kernel Driver Verifier on garnet for P7. Normal release testing remains possible without it.
- **UNKNOWN:** Is KMDF verifier alone safe, and which kernel Driver Verifier flag causes the platform hang. Test only with a user-approved, independently recoverable design and one configuration variable per boot.
