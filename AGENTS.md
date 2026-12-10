# Garnet agent entry

Windows 11 23H2 ARM64 runs from external USB via RAM-loaded Mu-Silicium. Start with `docs/INDEX.md` → `docs/STATUS.md` → tail of `patches/recipe-20261126/README.md` (maintainer-only, untracked per-boot log). `patches/`, `collect/`, `dumps/`, `sources/` and `tools/local.env` values are maintainer-only. Closed topics/history: `docs/archive/INDEX.md` (maintainer-only, untracked). Terminology: `GLOSSARY.md`; decisions: `docs/adr/`. Documentation edits: `docs/DOCS_PROCESS.md` (snapshot first; one fact, one owner). Public contributors: clone via `uefi/setup.sh` and create their own `tools/local.env`.

## Safety

- **UFS:** stock-like UEFI writes only; Android must remain intact. Never write Android partitions, GPT, RPMB, persistent NV/UEFI variables; never flash, use EDL/Firehose/QFIL, `rawprogram`, `erase*`, or change recovery/bootloader. Keep `PcdEmuVariableNvModeEnable=TRUE`; no Qualcomm VariableDxe. Firmware runs from RAM only. Details: `docs/informes/NOUFS_WRITE_RISK.md`.
- **Android:** read-only adb; no mounts without approval, no writes or `adb push`; scripts via stdin to `adb -s "$GARNET_ADB_SERIAL" shell -T "su -c sh"`. Never read `/sys/bus/nvmem/devices/qfprom0/nvmem` (reboot risk).
- **Windows USB:** modify only from running Windows for approved work. No offline DISM or restore points; 23H2 fixed.
- **Captures:** never reset, reboot or unplug while capturing or a dump is pending. Use only maintainer-audited `sources/qdl/build/qdl` (maintainer-only), SHA256 `e0474abc2537f86347d7cd6369a57372368ae670a04b1c897bef39e3c39d24fe`. `collect/`, `dumps/` and `sources/` are maintainer-only; dumps never upload; new `0700` directory per capture. Procedure: `docs/informes/INFORME_RECOLECCION_LOGS.md`.
- No second ARM64 device; QEMU user-mode only for offline harness checks.

## Workflow

- User language Spanish; docs and comments token-efficient English. Label OBSERVED / INFERRED / UNKNOWN; never mix boots; loaded driver ≠ function.
- One variable per image or driver change; analyze each result before the next. Three boots without progress → static analysis. Three-second screen pauses only in approved DIAG images.
- For each image give exact `fastboot boot` command in a bash block and screen-line prefixes, expectations and meaning. Ask for the last visible line only when error/hang expected; no report means boot fine. Transcribe lines before photos; photos → vision model. Tell user as soon as phone is no longer needed in current boot.
- Per-boot log: one short line per change with hash, variable and result; detail in topic owner.
- Put user scripts in `tools/win/`; only short one-liners inline. Syntax-check PowerShell with host `pwsh` parser before transfer; multiline scripts via `scp` and `-File`, never stdin.
- Analyze, instrument, build and install test-signed drivers over SSH without asking. Capture only for a specific question. Record findings before deleting obsolete dumps/logs; ask if value uncertain. Secrets via private secret card.

## Build and remote link

- Develop UEFI in maintainer-only `sources/Mu-Silicium-v4.1/`; run `uefi/export.sh` and review its DIAG exclusions before every public commit. Build with `uefi/build.sh` (wraps `build_uefi.py -d garnet -r DEBUG -m 0`, `CLANGPDB_AARCH64_PREFIX=aarch64-linux-gnu-`; maintainer venv `.venv-build/`). Copy output to numbered image; verify DSDT AML in `Build/.../FV/FVMAIN.Fv`. ACPI source: `Silicium-ACPI/Platforms/Xiaomi/garnet/DSDT.usb5.dsl`; use `iasl DSDT.usb5.dsl`, never `-p`. Save `.gNN` sources and per-boot log privately in maintainer-only, untracked `patches/recipe-20261126/`; publish only `uefi/`.
- Drivers: `drivers/<name>/build.sh`; toolchain `docs/informes/KMDF_TOOLCHAIN.md`. Never redistribute patched Qualcomm binaries. Installation and rollback scripts: `tools/win/`; test-signing ON.
- Maintainer-only private configuration: `tools/local.env` and device-specific values (untracked); public contributors create their own from `tools/local.env.example`. SSH aliases: `garnet`, `garnet-wifi`, `garnet-esp`. BT link: `sudo python3 -I tools/pc/bt_nap.py --dial "$GARNET_BT_MAC" --dial-minutes 0`. Scripts read `tools/local.env` (Python via `tools/pc/localenv.py`); Windows scripts take values as parameters.
