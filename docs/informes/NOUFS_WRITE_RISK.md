# NOUFS write-risk audit (static, read-only)

Scope: would re-adding `UFSDxe`/`SdccDxe` make this firmware write UFS blocks to the external USB
Windows disk during normal boot? No device/build/file changes except this report. Image
The former `Mu-garnet.img` SHA-256 `f1abbdbb38e5…` was the G5-era image and is now deleted
(recipe G5, `the G5 recipe history`); it is not the current image hash.
**This is the safety rationale behind the
permanent NOUFS rule in AGENTS.md — do not re-add these drivers without redoing this analysis.**

## Recipe
`git diff` shows only deletion of `SdccDxe.inf`/`UFSDxe.inf` from `APRIORI.inc`/`DXE.inc`.
`PcdEmuVariableNvModeEnable=TRUE` → only `VariableRuntimeDxe` dispatched (RAM-backed NV vars, FTW
not registered); Qualcomm `VariableDxe.efi` is **not** included. `MsBootPolicy.c` still calls
`SetVariable` to delete unused Boot#### — RAM write only, not UFS.

## "App Log Flush" — live but currently starved
`EnvDxe.efi` (dispatched first) implements an **enabled** (`EnableLogFsSyncInRetail=0x1` in
`uefiplat.cfg`) EBS log flush to `LOGFS:\` (internal UFS, per cfg comment + `SecParti.cfg` GPT
layout). With NOUFS there is no UFS BlockIo ⇒ no LOGFS FAT volume ⇒ flush cannot reach UFS.
Observed `App Log Flush: 0 ms` on current boots is consistent with a no-op/failed flush.
`ULogDxe.efi` (also dispatched) has the same `LOGFS:\`/file-write code path.

## UFS driver that would be used if re-added
`UFSDxe.inf` points to `UFSDxe.patched.efi` (sha256 `2d80f0c6…`, vs stock `d327c904…`): exactly 8
bytes differ at one UFS config-request branch (parameter `0xd0`); it does **not** touch
`WriteBlocks`/UNMAP/purge/RPMB/GPT or the EBS `ufs_set_device_mode` callback
(`gEfiEventExitBootServicesGuid`, registered at `0x3c54`). `SdccDxe.efi` adds no UFS write by
itself (SD/MMC only); **`UFSDxe` is the determining driver.**

## VERDICT: UNSAFE to re-enable `UFSDxe` under the no-write rule
An enabled, reachable write path to `LOGFS:\` on UFS exists; only the absent UFS BlockIo provider
prevents it. Re-adding `UFSDxe.inf` supplies that provider and re-enables UFS WRITE/UNMAP/purge/
RPMB/GPT and the EBS device-mode callback.

To make a stock-like config safe, if UFS must ever be enumerated:
1. Keep `UFSDxe.inf` out of `DXE.inc`/`APRIORI.inc` (current NOUFS state) — do not assume the
   8-byte patch makes it read-only.
2. First set `EnableLogFsSyncInRetail=0x0` in `uefiplat.cfg` and disable the EnvDxe/ULogDxe/TzDxe/
   SPSSDxe EBS log-file writes.
3. Additionally stub `UFSDxe` `WriteBlocks`/`FlushBlocks`→`EFI_WRITE_PROTECTED`, disable UNMAP/
   purge/RPMB/GPT writers and the EBS device-mode callback; verify `EnhancedFatDxe` never mounts a
   UFS-backed FAT volume.
4. Keep `PcdEmuVariableNvModeEnable=TRUE`, do not add Qualcomm `VariableDxe.efi` (persistent
   UFS/RPMB NV-var sink otherwise).
5. No runtime UFS WriteBlocks trace exists (deliberately not captured — writes/captures out of
   scope); risk is established from code/strings/config, not a fresh trace.
