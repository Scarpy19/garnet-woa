# Garnet agent entry

Windows 11 ARM64 (25H2) runs from a USB SSD via RAM-loaded Mu-Silicium. Maintainer-only (private, untracked): `patches/`, `collect/`, `dumps/`, `sources/`, `docs/archive/`, `tools/local.env` values. Start with `docs/INDEX.md` → `docs/STATUS.md` → Knowledge (open plans and todos) → tail of per-boot log `patches/<recipe>/README.md` (maintainer; skip if absent). Closed topics/history: `docs/archive/INDEX.md`. Terminology: `GLOSSARY.md`; decisions: `docs/adr/`. Documentation edits: `docs/DOCS_PROCESS.md` (snapshot first; one fact, one owner). Public contributors: clone via `uefi/setup.sh`.

## Safety

- **UFS:** stock-like UEFI writes only; Android must remain intact. Never write Android partitions, GPT, RPMB, persistent NV/UEFI variables; never flash, change recovery/bootloader, or use EDL/Firehose/QFIL to write (`rawprogram`, `erase*`; read-only audited `qdl` only under **Captures**). Keep `PcdEmuVariableNvModeEnable=TRUE`; no Qualcomm VariableDxe. Firmware runs from RAM only. Details: `docs/informes/NOUFS_WRITE_RISK.md`.
- **Android:** read-only adb (`adb pull`, `logcat`, `dmesg` allowed); no mounts without approval, no writes or `adb push`; scripts via stdin to `adb -s "$GARNET_ADB_SERIAL" shell -T "su -c sh"`. Never read `/sys/bus/nvmem/devices/qfprom0/nvmem` (reboot risk).
- **Windows USB:** modify only from running Windows for approved work (includes iterative test-signed driver work in **Workflow**). No offline DISM or restore points. Current install is 25H2 on the USB SSD; the 23H2 USB stick is the fallback (never connect both; it may be modified, from its own running Windows). On the PC mount either one read-only. Never enable Driver Verifier (boot hang). Hibernation and automatic sleep stay off on 25H2; develop with the screen on. Other Windows versions may be tested on a separate disk when the user asks.
- **Publishing:** never Qualcomm binaries, firmware or INF text (`docs/adr/0003-reproducible-driver-kit.md`); never the test-signing PFX, its password or the maintainer SSH key; never MACs, IPs, serials, home paths, personal email, the per-boot log or `.opencode/`.
- **Downloads:** own new `0700` directory; never run installers; `python3 -I`.
- **Captures:** never reset, reboot or unplug while capturing or a dump is pending. Use only audited `sources/qdl/build/qdl` for read-only capture of full crashdumps or specific partitions; verify SHA256 `e0474abc2537f86347d7cd6369a57372368ae670a04b1c897bef39e3c39d24fe` before running (abort and tell user on mismatch). Dumps never upload; new `0700` directory under `collect/` or `dumps/` per capture (any name). Procedure: `docs/informes/INFORME_RECOLECCION_LOGS.md`.
- No second ARM64 device; QEMU user-mode only for offline harness checks.

## Workflow

- Docs and comments token-efficient English. Label OBSERVED / INFERRED / UNKNOWN; never mix boots; loaded driver ≠ function.
- Use the `ponytail` skill: the smallest change that fully solves the problem.
- Discriminating read-only probe before a blind fix; reading protected or unclocked MMIO from Windows is a WHEA crash.
- One variable per image or driver change; analyze each result before the next. Three boots without progress → static analysis. Three-second screen pauses only in approved DIAG images.
- For each image give exact `fastboot boot` command in a bash block and screen-line prefixes, expectations and meaning. Ask for the last visible line only when error/hang expected; otherwise do not ask to confirm boot—user reports failures. Transcribe lines before photos; photos → vision model. Tell user as soon as phone is no longer needed in current boot.
- Use raw, uncompacted shell output on first run for `iasl`, `git diff`, bisects, boot logs, dumps, and RE/forensic analysis; for large builds, keep diagnostics uncompacted or save full raw output to a log.
- Document only the option carried out (what, why, evidence); each option not taken gets one line with its reason. Undecided options live in Knowledge, not `docs/`. Full rule: `docs/DOCS_PROCESS.md` §2.
- Per-boot log: one short entry per image or driver change (hash, variable, result, evidence path); boot results replace `Boot: pending` in it. Detail in topic owner.
- Put user scripts in `tools/win/`; only short one-liners inline. Syntax-check PowerShell with host `pwsh` parser before transfer; multiline scripts via `scp` and `-File`, never stdin.
- Analyze, instrument, build and install test-signed drivers over SSH without asking (includes `bcdedit`, registry, services, Windows reboots when no capture/dump is pending, and net/BT/USB drivers). Capture only for a specific question. Record findings before deleting obsolete dumps/logs; may delete without asking once clearly no longer needed.

## Build and remote link

- Private work (`drivers/garnet-{gpu,wddm,umd}`, `patches/`, `collect/` notes, `.opencode/`, uncommitted Mesa and qdl changes) has its own local git: `bash patches/private-git.sh "message"` after each build or change. It never gets a remote.
- Develop UEFI in `sources/Mu-Silicium-v4.1/`; run `uefi/export.sh`, review its DIAG exclusions, and verify `git diff --staged` excludes dumps, patched Qualcomm binaries, and `tools/local.env` values before every public commit. Build/verify image: read `.opencode/skills/garnet-boot-image/SKILL.md*` (skill off on purpose, the file still applies). ACPI source: `sources/Mu-Silicium-v4.1/Silicium-ACPI/Platforms/Xiaomi/garnet/DSDT.usb5.dsl`; `iasl` never `-p`. Save sources and per-boot log in `patches/<recipe>/`; publish only `uefi/`.
- Drivers: local skill `garnet-driver-deploy`; toolchain `docs/informes/KMDF_TOOLCHAIN.md`. Never redistribute patched Qualcomm binaries. Installation and rollback scripts: `tools/win/`; test-signing ON.
- Device-specific values live in `tools/local.env` (safe to source in bash; contributors copy `tools/local.env.example`). SSH aliases: `garnet` = 25H2 over Wi-Fi; `garnet-23h2` (BT) and `garnet-esp` = the fallback stick. BT link (source `tools/local.env` first): `sudo python3 -I tools/pc/bt_nap.py --dial "$GARNET_BT_MAC" --dial-minutes 0`. Scripts read `tools/local.env` (Python via `tools/pc/localenv.py`); Windows scripts take values as parameters.