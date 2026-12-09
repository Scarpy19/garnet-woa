# amssstats shim WPSS START (G78) — DISCARDED 2026-12-08, archived

User decision: the G78 deferred-START route and the shim START (v2) are discarded. `GarnetAmssStats` (`\Device\AMSSStats`) stays installed on the phone because qcwlan7180 uses it; no further development.

Keep only if ever needed:
- **Cause leads** (UNKNOWN, never confirmed): loaded .sys was stale `9F82E075…` ≠ artifact `a99518fb…` / staged `ffa0fe4e…`; the 16-B status read (G75+ hook returns 96 B → EFI_BUFFER_TOO_SMALL, stale stack state); NTSTATUS was lost to DbgPrint (no debugger).
- **v2 design** (built `b20eb806…`, never deployed): persist registry diagnostics under the service `Parameters` key (`ShimVersion`, `SetStatus`, `GetStatus`, `GetAttrs`, `Phase`, `WpssStatus` 96 B) plus one 5 s retry in a system thread (`Retry*`, `Phase`=2).
- **Procedure**: G78 UEFI (deferred base) → deploy shim → reboot → read diagnostics → compare `State`/`StartAttempts`/`Counter`. Detail in snapshot `docs/archive/2026-12-08-docs-snapshot-g78-shim-discard.tar.xz` and recipe log.
