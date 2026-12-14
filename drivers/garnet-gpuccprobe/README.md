# garnet-gpuccprobe

Read-only Windows probe (stage D of the GPU SMMU plan: gates, SMMU ID0/1/2/7, then sCR0).
Fixed allowlist, `MmMapIoSpaceEx` PAGE_READONLY on GCC page `0x181000` and
GPU_CC page `0x3d99000` (+ SMMU page `0x3da0000` last); each register read twice, stop on mismatch,
`ffffffff` or failed screen. Order: GCC_GPU_CFG_AHB `+0x004` (branch ON) →
CX GDSCR `+0x108` (PWR_ON, not collapsed) → CX HW_STATUS `+0x53c` (bit31) →
CX_GMU_CBCR `+0x13c` (branch ON) → GPU_CC_AHB `+0x11c`, HUB_CX_INT `+0x148`
→ GCC_GPU_MEMNOC_GFX `+0x010`, SNOC_DVM_GFX `+0x018` (recorded, no screen)
→ GPU SMMU sIDR0 `0x3da0020` (own page, mapped only after all gates pass;
screen S1TS+SMS, NUMSMRG≥6) → sIDR1 `+0x24`, sIDR2 `+0x28`, sIDR7 `+0x3c` (must equal stage-C values) → sCR0 `+0x0`.
Reply: 13 values + `stop` index + `reason` (0 ok, 1 map, 2 unstable, 3 ones,
4 screen). No writes, no user-supplied address. Pattern: `drivers/garnet-smemprobe`.

Build: `./build.sh` (see `docs/informes/KMDF_TOOLCHAIN.md`). Run (elevated,
on device): copies signed at install time by the script with the
`CN=GARNET TEST SIGNING 2020` cert by thumbprint; demand-start kernel
service, removed in `finally`. Do not leave installed.
