# Garnet agent entry

Start with `docs/STATUS.md` → Knowledge entry note → active plan's Continue only. Then consult `docs/INDEX.md` for task-specific owners and check the matching per-boot entry in `patches/recipe-20261126/README.md` before acting. Closed topics: `docs/archive/INDEX.md`. Terminology: `GLOSSARY.md`; decisions: `docs/adr/`. Before editing docs or the log: `docs/DOCS_PROCESS.md` (snapshot first; one fact, one owner).
Maintainer-only, untracked (skip if absent): `patches/`, `collect/`, `dumps/`, `sources/`, `docs/archive/`, `tools/local.env` values. Public contributors: clone via `uefi/setup.sh`.

## Safety

- **UFS:** firmware runs from RAM only, with stock-like UEFI writes only; Android must remain intact. Never write Android partitions, GPT, RPMB, persistent NV/UEFI variables; never flash, change recovery/bootloader, or write with EDL/Firehose/QFIL (`rawprogram`, `erase*`). Keep `PcdEmuVariableNvModeEnable=TRUE`; no Qualcomm VariableDxe. Details: `docs/informes/NOUFS_WRITE_RISK.md`.
- **Android:** read-only adb (`adb pull`, `logcat`, `dmesg`); no writes or `adb push`; mounts need approval. Scripts via stdin to `adb -s "$GARNET_ADB_SERIAL" shell -T "su -c sh"`. Never read `/sys/bus/nvmem/devices/qfprom0/nvmem` (reboot risk).
- **Windows USB:** modify only from running Windows, for approved work (includes the driver work in **Workflow**); on the PC mount read-only. No offline DISM, restore points or Driver Verifier (boot hang). Hibernation and automatic sleep stay off; develop with the screen on. Never connect the SSD and the 23H2 fallback stick together; before using the stick read `docs/informes/WIN_CLEANUP.md`. Other Windows versions: separate disk, when the user asks.
- **Publishing:** never Qualcomm binaries, firmware or INF text (`docs/adr/0003-reproducible-driver-kit.md`); never the test-signing PFX, its password or the maintainer SSH key; never MACs, IPs, serials, home paths, personal email, the per-boot log or `.opencode/`.
- **Downloads:** own new `0700` directory; never run installers; `python3 -I`.
- **Captures:** never reset, reboot or unplug while capturing or a dump is pending. Read-only, only with the audited `sources/qdl/build/qdl`; before every capture read `docs/informes/INFORME_RECOLECCION_LOGS.md` (SHA256 check, directory, command). Dumps never upload.
- No second ARM64 device; QEMU user-mode only for offline harness checks.

## Workflow

- During experiments: one per-boot line per attempt (change, hash, boot, result, failure reason or UNKNOWN, evidence). On pause/close update the technical owner, STATUS and Knowledge Continue + pending work; public commit for public changes only. ROADMAP in Spanish only when requested. Guides require reproducible success. No separate NEXT files.
- New private evidence: `collect/<component>/<topic>/<date>-<experiment>/` (0700; omit topic if redundant); historical prefix map `collect/paths.tsv`. Keep original captures and pinned build/dependency trees in place. PC tools in `tools/pc/`, private maintenance in `patches/`. Never write to the sibling GarnetLinux tree.
- WDDM: increment DriverVer `0.0.<build>.0` per build. Follow `patches/BUILDS.md`; use a fresh package and evidence path. Build success alone never qualifies as stable.
- Docs and comments in token-efficient English. Label OBSERVED / INFERRED / UNKNOWN; never mix boots; loaded driver ≠ function.
- Use the `ponytail` skill: the smallest change that fully solves the problem.
- Discriminating read-only probe before a blind fix; reading protected or unclocked MMIO from Windows is a WHEA crash.
- **Every failure must be traceable to its change.** Default: one variable per image or driver change, each result analyzed before the next. Group changes when it saves boots and they stay tellable apart: each has its own evidence and its own sign of failure (log line, bugcheck, switch); log what was grouped. Unclear failure → split the group. Three boots without progress → static analysis.
- Asking for a boot: exact `fastboot boot` command in a bash block; tell the user as soon as the phone is no longer needed. The user reports failures: do not ask to confirm the boot.
- **Every phone test answers one question.** Before it, define the PASS and FAIL signs and tell the user the question, the duration and whether they may touch the phone. Nothing the PC can check. No fixed maximum: the shortest run that can answer, stopped as soon as it does, no filler rounds. Intermittent failure: about 10 times what it took to fail; if that is unknown, pick a time and say what it leaves unproven. Every new build: the minimum checks that nothing broke; full stability run: always before calling a build stable. Why: 12 min were planned for a failure that took 10 s (user, 2026-12-24).
- **Do not chase a root cause unless it blocks.** Blocks = it stops the next step, makes the phone unusable, or risks data or a safety rule. Otherwise write down the evidence, the workaround and cause UNKNOWN, go on, and come back only if it returns and blocks (user, 2026-12-24).
- User scripts live in `tools/win/`; only short one-liners inline. Syntax-check PowerShell with the host `pwsh` parser before transfer; multiline scripts via `scp` and `-File`, never stdin.
- Analyze, instrument, build and install test-signed drivers over SSH without asking (includes `bcdedit`, registry, services, Windows reboots when no capture/dump is pending, and net/BT/USB drivers). Capture only for a specific question. Preserve findings. Ask before deleting or trimming images, dumps, captures, recovery packages or unknown material.

## Build and remote link

- Private work (`drivers/garnet-{gpu,wddm,umd}`, `patches/`, `collect/` notes, `.opencode/`, uncommitted Mesa and qdl changes) has its own local git: `bash patches/private-git.sh "message"` after each build or change. It never gets a remote.
- UEFI/ACPI image work: first read `.opencode/skills/garnet-boot-image/SKILL.md*` (skill off on purpose, the file applies); contributors: `uefi/README.md`.
- Public commits: from the UEFI tree only `uefi/`, via `uefi/export.sh`; verify `git diff --staged` excludes dumps, patched Qualcomm binaries and `tools/local.env` values.
- Drivers: local skill `garnet-driver-deploy`; toolchain `docs/informes/KMDF_TOOLCHAIN.md`. Installation and rollback scripts: `tools/win/`; test-signing ON.
- `ssh garnet` = 25H2 over Wi-Fi. Device-specific values live in `tools/local.env` (safe to source in bash; contributors copy `tools/local.env.example`; Python via `tools/pc/localenv.py`); Windows scripts take values as parameters.
