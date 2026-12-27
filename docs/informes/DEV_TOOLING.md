# External development tooling (decisions 2026-12-27)

Root invariant: the phone must always be able to return to Android (`AGENTS.md` §Safety). Windows-target tools run only from running Windows on the USB SSD; never write UFS, GPT, RPMB, Boot####/persistent NV variables, bootloader or recovery.

## Adoption rule (user, 2026-12-27)

A "SÍ" is a candidate to probe, not an adoption. Keep a tool only if it answers an open plan question (D3D12, display, clocks, USB, boot), saves boots or measurable manual time, starts on ARM64 with interpretable output, is approved by the user, and is token-efficient (short PASS/FAIL or CSV, not GUI or huge dumps). If a tool of ours already covers nearly everything and is more efficient, extend it with the missing part instead of adding the external one (user, 2026-12-27). Order: PC first, boots after; in phase 2 one new tool per boot. Downloads: own `0700` dir; review origin and hash and approve each installer before running it; `python3 -I` (`AGENTS.md` §Safety).

## Verified facts that constrain the choices (OBSERVED at origin, 2026-12-27)

- **PresentMon 2.6.1** release assets: `PresentMon-2.6.1-x64.exe`, `PresentMon-v2.6.1.msi`, symbols, source; **no ARM64 binary**. Build support since v1.6.0; MIT source compilable for ARM64. Needs "Performance Log Users".
- **Vulkan CTS**: Qualcomm Adreno X1/X2 are listed Vulkan-conformant on Windows arm64 (CTS 1.3.9.1 / 1.4.4.1), but there is **no public Windows ARM64 build documentation**; README documents VS Win64 only. ARM64 buildability UNKNOWN.
- **HLK 25H2** (Oct 2026): `HLKSetup.exe` or VHLK VHDX; `HLK_GRFX_FOD` unneeded since HLK 2004. `WGF11 D3DWDDM` and `11 on 12` list Arm64; test-signed driver + Test-Signed Mode is supported, `Signed Driver Check` intentionally fails test-signed drivers. Running WGF11 standalone without HLK controller UNKNOWN.
- **PIX 2612.15**: native ARM64 installer with Qualcomm Adreno plugin; launch GPU list named Adreno 8cx Gen 3 and 630. A710 plugin support UNKNOWN; standard D3D12 capture may still work.
- **LunarG Vulkan SDK for Windows 11 ARM64**: ARM64x loader and validation layers; 1.4.363.x matrix lists Windows-ARM for validation, GPU-assisted validation, debug printf and sync validation. Delivery format UNKNOWN.
- **Cinebench 2026**: native Windows arm64 build. Delivery format UNKNOWN.
- **UsbTreeView 4.8.0**: official `UsbTreeView_arm64.zip`; freeware, read-only tree plus XML export.
- **D3DDred.js**: MIT WinDbg JS extension (`!d3ddred`) for D3D12 device-removed DRED; repo archived 2026-06-15, read-only.

## Adopted (8, user, 2026-12-27; OBSERVED on the PC)

- **`dtc` / `fdtget` / `fdtdump`**: `dtc -q -I dtb -O dts -s FILE` to compare trees, `fdtget FILE NODE PROPERTY` for one value. `fdtget -l` on `garnet.dtb` stopped at `chosen` with exit 1: do not list nodes with it.
- **ACPICA `acpiexec` 20251212**: `acpiexec -di -b 'find USB0;evaluate \_SB.USB0._STA' FILE.aml` runs AML methods before a boot; correct on the six historical garnet DSDT variants. It exits 0 even when the method does not exist: check the value and `AE_*` in the output. It does not model the hardware. ASLTS not tried.
- **UEFIExtract 0.40.0** (LongSoft, x64 Linux ZIP, SHA-256 `ca2e48d3040b315cafbc593410dc9d142870a453a2909f097ec42834d557cb73`): `python3 -I tools/pc/uefi_diff.py UEFIEXTRACT OLD.img NEW.img` lists the modules that differ. G107 to G108: 45 of 102; G108 to G109: only `AcpiTables`. A changed binary does not prove a changed function. UEFIFind and the UEFITool GUI not tried.
- **Hypothesis 6.151.5** (Ubuntu `python3-hypothesis`; runs from plain Python or `unittest`): only when code that reads external data is written or changed. It found identifiers that `tools/pc/privacy_check.py` missed next to punctuation or inside `<>`; fixed, regression in `tools/test_privacy_check.py`. Serial framing and `tools/bsrc_dump.py` passed 3000 cases each.
- **lychee 0.24.2** (x64 Linux, SHA-256 `1f4e0ef7f6554a6ed33dd7ac144fb2e1bbed98598e7af973042fc5cd43951c9a`): only for external URLs, before pushing changed links: `lychee --no-progress --format compact $(git ls-files '*.md')`. Everything offline is in `tools/docs_check.py`, which now also checks anchors, reference links, HTML images and `<placeholders>` that GitHub hides.
- **evtx_dump 0.18.0** (omerbenamram/evtx, x64 Linux, SHA-256 `879e5273ac6c1cba01ef06e81982a0f2bef1894d385d476d02f0323c47b5080f`): `evtx_dump -o jsonl System.evtx`, for the event log of a Windows that does not start (SSD mounted read-only on the PC). 1601 events in 2 ms on a public sample. With Windows running, `Get-WinEvent` over SSH is enough. Not yet used on a log of ours.
- **minidump-stackwalk 0.28.1** (rust-minidump, x64 Linux, SHA-256 `62711f554c3fb0e4ca553120b64961a0791e6895008f62be9e699929758cabf7`): `minidump-stackwalk --human FILE.dmp` gives reason, address, registers and module + offset per thread of a user-mode dump, offline (OBSERVED on `scene.dmp`, ARM64). Kernel dumps are refused (`Header mismatch`): RAM dumps stay with `tools/whea_from_dump.py`.
- **Khronos validation layer 1.4.370.0** (from the LunarG ARM64 SDK, SHA-256 `c74289e4589a77b37f3289dca6cda59bfbb1a0af70c359ece14b823653740e3c`, opened with 7z on the PC, nothing installed): names the wrong Vulkan call of a program (OBSERVED on G109 with a deliberate error; `vkcube` is clean). Script and evidence: `collect/gpu/turnip/2026-12-27-validation-layer/README.md`.
  - Needs `MSVCP140.dll` and `VCRUNTIME140.dll` beside it (Windows does not have them) and a program that is not elevated.
  - It does not see our OpenGL and Direct3D drivers: they open Turnip without the Vulkan loader. INFERRED: it does see DXVK or vkd3d-proton placed beside a program.
  - No message proves nothing until `tasklist /m VkLayer_khronos_validation.dll` lists the program.

Ours, extended instead of adding a tool:
- `tools/pc/xhci_test.sh`: compiles the patched `XhciSched.c` with clang and tests its port logic (routes, retries, pending slot, unplug) with 6 broken copies, 1.2 s. Run it before an image that changes xHCI. Only the slot commands are fake: it proves nothing about the hardware.
- `.githooks/pre-commit`: also syntax of staged Python and shell, and `tools/docs_check.py` when a document changes.

## SÍ — still to probe (7)

Detailed probe steps and PASS/FAIL criteria live in the Knowledge plan *External tooling: staged evaluation*.

### Waiting for its case (1)
`D3DDred.js`: first D3D12 device removed.

### Phase 2 · Windows ARM64, one tool per boot (6)
PIX · HLK WGF11 · PresentMon (x64 under emulation first; ARM64 build from source if it fails) · Microsoft `DirectX-Graphics-Samples` · Cinebench 2026 · UsbTreeView (read-only/XML).

## NO — discarded (23)

Not chosen: EDK2 `UnitTestFrameworkPkg` — needs its own DSC, INF and `stuart` build; clang compiles our file directly (`tools/pc/xhci_test.sh`). Framework not built.
Not chosen: CodeQL — its licence only allows analysis of code released under an open licence; the WDDM driver is not published. `clang --analyze` on the WDDM and touch drivers: no real defect, and only 1 of 4 injected index errors found; the mutant tests of the drivers do better.
Not chosen: WinDbg `cdb`, `dumpchk` — need Windows; `minidump-stackwalk` and `tools/whea_from_dump.py` cover user-mode and RAM dumps. Reconsider for a small kernel dump (`PAGEDU64`), which neither reads.
Not chosen: `python-evtx` — same 1601 events as `evtx_dump` in 4.6 s, needs extra modules.
Not chosen: pre-commit — two hooks of one or a few lines do not need a framework.
Not chosen: `edk2-msm` (read at `e1952621f419`) — no SM7435 or SM7450; its kernel patcher does less than the Mu-Silicium one we use (286 lines against 1065); USB is binary only.
Not chosen: DriverStore Explorer — graphical; `pnputil /enum-drivers` and `Get-WindowsDriver` already give the list. Not run.
Not chosen: `adbutils` — a Python layer over the same `adb` calls that `tools/android/` makes. Not run.
Not chosen: Pester 6.3.0 — runs on Linux, but the existing `tools/win/*.test.ps1` already cover 96.4 % of `garnet_settings.ps1`, and missing Windows commands still need stubs.
Not chosen: markdownlint-cli2 0.25.0 — 1718 notices, nearly all style; its one useful check (hidden placeholders) is now in `tools/docs_check.py`.
Not chosen: FWTS 26.03 — on the G109 tables it found two details `iasl` does not (PPTT revision 1 with a revision 2 flag; 25-byte GICD entry inherited from Qualcomm Kona), harmless so far; the `madt` test aborts with our FADT 5.0; it missed an injected duplicate CPU UID, a broken PPTT parent and GTDT reserved bits.
Not chosen: pytest — same 6/6 result as `unittest` on `tools/test_docs_check.py`, slower start (289 vs 48 ms, one run), no shorter output.
Not chosen: 3DMark — only some benchmarks support Windows-on-Arm; Arm-native custom runs need Enterprise/Reviewers licence.
Not chosen: KDNET-EEM-USB — modifies BCD, EEM support on the patched xHCI unproven; no current debugging blocker.
Not chosen: CHIPSEC — loads a kernel driver and reads protected MMIO (WHEA/hang risk).
Not chosen: USB-IF XHCICV/USB3CV — takes control of xHCI and cuts off the USB boot SSD; needs external SuperMUTT hardware.
Not chosen: USBPcap — installs a filter driver and requires reboot; ARM64 unconfirmed; UsbTreeView covers most diagnosis.
Not chosen: Driver Verifier — prohibited by `AGENTS.md` (boot hang).
Not chosen: Basemark GPU — always uploads results to Powerboard, no breakdown, ARM64 unconfirmed.
Not chosen: Vulkan CTS — no public ARM64 Windows build docs, heavy dependency tree, large failure backlog at this stage.
Not chosen: MVT — surveillance-forensics scope, sensitive personal artifacts, excessive for bring-up.
Not chosen: UEFI-SCT — writes UEFI variables and boot entries; only admissible in QEMU, which does not model SM7435.
Not chosen: SQLite CLI — `patches/result.py` covers the current per-boot log scale; no schema migration justified.
