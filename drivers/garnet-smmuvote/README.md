# garnet-smmuvote

Diagnostic KMDF-less WDM driver for the GPU SMMU on garnet (Windows = Gunyah VM 3). Not for normal use; each mode is a one-shot experiment run by `tools/win/smmuvote_test.ps1` (signs, creates service, one IOCTL, prints reply, deletes service). Results and rules: `docs/informes/GPU_BRINGUP.md` (item 1a).

Every mode: read GPU_CC HLOS1 GPU SMMU vote `0x3d97000`, abort unless `80000000`; set bit0, poll CLK_OFF→0; run the mode only if the clock is on; always restore the vote.

| Build (`CFLAGS_EXTRA=… OUT=… sh build.sh`) | Mode | `-ReplyBytes` |
|---|---|---|
| default | vote set/release only | 32 |
| `/DCB_FIRST=a /DCB_LAST=b` | double-read 15 regs of CBs a..b | 32 + 60·(b−a+1) |
| `/DW1` | CB3 TTBR0/MAIR0/TCR write, readback, restore | 96 |
| `/DW2` | GR0 S2CR0, GR1 CBAR3, GR0 SMR0 (SID 5) write, restore SMR0/S2CR0; CBAR3 left type 1 (W2b crashed restoring CBAR3=0; fixed after, untested) | 96 |
| `/DW3` | CBAR3 type 1, CB3 LPAE enable + ATS (no-op: no ATOS) + restore | 96 |
