# Garnet agent entry

Start: `docs/STATUS.md` → Knowledge entry note → active plan's Continue only; maintainer: `python3 patches/result.py state` shows versions, last results, stale claims. Then only what the task needs: owner doc from `docs/INDEX.md` and the matching per-boot entry in `patches/recipe-20261126/README.md` (grep it, never read it whole). Closed topics: `docs/archive/INDEX.md`; terms: `GLOSSARY.md`; decisions: `docs/adr/`. Before restructuring docs: `docs/DOCS_PROCESS.md`.
Maintainer-only, untracked (skip if absent): `patches/`, `collect/`, `dumps/`, `sources/`, `docs/archive/`, `tools/local.env` values. Public contributors: clone via `uefi/setup.sh`.

## Safety

Root invariant: the phone must always be able to return to Android; every rule below protects stock UFS/Android and the ability to boot back into it.

- **UFS:** firmware runs from RAM only, with stock-like UEFI writes only; Android must remain intact. Never write Android partitions, GPT, RPMB, persistent NV/UEFI variables; never flash, change recovery/bootloader, or write with EDL/Firehose/QFIL (`rawprogram`, `erase*`). Keep `PcdEmuVariableNvModeEnable=TRUE`; no Qualcomm VariableDxe. Details: `docs/informes/NOUFS_WRITE_RISK.md`.
- **Android:** read-only adb (`adb pull`, `logcat`, `dmesg`); no writes or `adb push`; mounts need approval. Scripts via stdin to `adb -s "$GARNET_ADB_SERIAL" shell -T "su -c sh"`. Never read `/sys/bus/nvmem/devices/qfprom0/nvmem` (reboot risk).
- **Windows USB:** modify only from running Windows, for approved work (includes the driver work in **Workflow**); on the PC mount read-only. No offline DISM, restore points or Driver Verifier (boot hang). Hibernation and automatic sleep stay off; develop with the screen on. Never connect the SSD and the 23H2 fallback stick together; before using the stick read `docs/informes/WIN_CLEANUP.md`. Other Windows versions: separate disk, when the user asks.
- **Publishing:** never Qualcomm binaries, firmware or INF text (`docs/adr/0003-reproducible-driver-kit.md`); never the test-signing PFX, its password or the maintainer SSH key; never MACs, IPs, serials, home paths, personal email, the per-boot log or `.opencode/`.
- **Downloads:** own new `0700` directory; review origin and hash and approve each installer before running it; `python3 -I`.
- **Captures:** never reset, reboot or unplug while capturing or a dump is pending. Read-only, only with the audited `sources/qdl/build/qdl`; before every capture read `docs/informes/INFORME_RECOLECCION_LOGS.md` (SHA256 check, directory, command). Dumps never upload.
- No second ARM64 device; QEMU user-mode only for offline harness checks.

## Workflow

- **Record once.** Each attempt: one per-boot entry (change, hash, boot, result, failure reason or UNKNOWN, evidence), WDDM through `patches/result.py`. Other files only on their trigger: `docs/DOCS_PROCESS.md` §1. ROADMAP in Spanish, only when requested. Guides require reproducible success. No NEXT files.
- New private evidence: `collect/<component>/<topic>/<date>-<experiment>/` (0700; omit topic if redundant); old prefixes: `collect/paths.tsv`. Keep original captures and pinned build/dependency trees in place. PC tools in `tools/pc/`, private maintenance in `patches/`. Never write to the sibling GarnetLinux tree.
- WDDM builds: `patches/BUILDS.md`; DriverVer `0.0.<build>.0` rises per build; fresh package and evidence path. Build success alone never qualifies as stable.
- Label OBSERVED / INFERRED / UNKNOWN; never mix boots; loaded driver ≠ function.
- Use the `ponytail` skill: the smallest change that fully solves the problem.
- Discriminating read-only probe before a blind fix; reading protected or unclocked MMIO from Windows is a WHEA crash.
- **Every failure must be traceable to its change.** Default: one variable per image or driver change, each result analyzed before the next. Group only to save boots, each change with its own evidence and sign of failure; log the group; unclear failure → split it. Three boots without progress → static analysis.
- Asking for a boot: exact `fastboot boot` command in a bash block; say as soon as the phone is no longer needed. The user reports failures: do not ask to confirm the boot.
- **Every phone test answers one question the PC cannot.** First define PASS and FAIL signs and tell the user the question, the duration and whether they may touch the phone. Announce and start it yourself, do not ask first (user, 2026-12-25). Shortest run that can answer; stop when it does. Intermittent failure: about 10 times what it took to fail; if unknown, pick a time and say what it leaves unproven. Every new build: minimum checks that nothing broke; full stability run always before calling a build stable (user, 2026-12-24).
- **Do not chase a root cause unless it blocks** the next step, makes the phone unusable, or risks data or a safety rule. Otherwise write evidence, workaround and cause UNKNOWN, and go on (user, 2026-12-24).
- Use targeted tests and affected regressions by default to save phone time. Run a full suite only for a required stability gate or a specific risk narrower tests cannot cover; explain why first (user, 2026-12-27). WDDM: `patches/phone_tests.py plan` picks the tests; `go.sh` refuses a full run without a reason and a risky miniport change (GPU registers, power, reset, job queue, GPU memory, new build flag) without an independent review.
- User scripts live in `tools/win/`; only short one-liners inline. Syntax-check PowerShell with the host `pwsh` parser before transfer; multiline scripts via `scp` and `-File`, never stdin.
- Without asking: analyze, instrument, build and install test-signed drivers over SSH (includes `bcdedit`, registry, services, Windows reboots when no capture/dump is pending, and net/BT/USB drivers). Capture only for a specific question. Preserve findings. Ask before deleting or trimming images, dumps, captures, recovery packages or unknown material.

## Build and remote link

- Private work has its own local git, never a remote: `bash patches/private-git.sh "message"` after each build or change (scope: its header).
- UEFI/ACPI image work: first read `.opencode/skills/garnet-boot-image/SKILL.md*` (skill off on purpose, the file applies); contributors: `uefi/README.md`.
- Public commits: from the UEFI tree only `uefi/`, via `uefi/export.sh`; verify `git diff --staged` excludes dumps, patched Qualcomm binaries and `tools/local.env` values. Commit locally when a topic closes; push only with user approval.
- Drivers: load the local skill `garnet-driver-deploy` before building, testing or installing one; toolchain `docs/informes/KMDF_TOOLCHAIN.md`. Installation and rollback scripts: `tools/win/`; test-signing ON.
- `ssh garnet` = 25H2 over Wi-Fi. Device values: `tools/local.env` (safe to source in bash; contributors copy `tools/local.env.example`; Python via `tools/pc/localenv.py`); Windows scripts take values as parameters.
