# External development tools

Which external tools the project uses, how to run them and what they cannot see. Decisions: user, 2026-12-27. Results are OBSERVED unless marked. Trials: PC `collect/tools/2026-12-27-pc-trials/README.md`; phone, one README per tool, linked below.

## Adoption rule

Keep a tool only if all of this holds:

- It answers an open question of the plan, or saves boots or measurable time.
- It runs on ARM64 or on the PC, and its output is short: PASS/FAIL or CSV.
- No tool of ours nearly does the job. If one does, add the missing part to it.
- The user approves it. Downloads follow `AGENTS.md` §Safety.

Try it on the PC first. Several tools may share one boot; never restart the phone only for a trial.

## PC tools

| Tool | Use | Limits |
|---|---|---|
| `dtc`, `fdtget` | `dtc -q -I dtb -O dts -s FILE` to compare device trees; `fdtget FILE NODE PROPERTY` for one value | `fdtget -l` stops early on `garnet.dtb` |
| ACPICA `acpiexec` 20251212 | `acpiexec -di -b 'evaluate \_SB.USB0._STA' FILE.aml` runs an AML method before a boot | Exits 0 even if the method is missing: read the value and `AE_*`. No hardware model |
| UEFIExtract 0.40.0 | `python3 -I tools/pc/uefi_diff.py UEFIEXTRACT OLD.img NEW.img` lists the modules that differ | A changed binary does not prove a changed function |
| Hypothesis 6.151.5 | Random input for code that reads external data, when that code changes | Ubuntu package `python3-hypothesis` |
| lychee 0.24.2 | `lychee --no-progress --format compact $(git ls-files '*.md')`, before pushing changed external URLs | Offline checks are in `tools/docs_check.py` |
| evtx_dump 0.18.0 | `evtx_dump -o jsonl System.evtx`, for a Windows that does not start | Not used yet on a log of ours |
| minidump-stackwalk 0.28.1 | `minidump-stackwalk --human FILE.dmp`: reason, registers and stack of a user-mode dump | Refuses kernel dumps: use `tools/whea_from_dump.py` |

## Phone tools

`tools/pc/devtool.sh` runs each tool and prints a short summary; its header lists the commands. The tools live in `C:\garnet-tools`, and `devtool.sh setup` refreshes them. Nothing is installed.

| Tool | Command | Answers | Evidence |
|---|---|---|---|
| Vulkan CTS 1.4.7.2 | `cts` | Did a Turnip change break Vulkan? Run it after EVERY change. 6 known failures, all small f16 inputs | `collect/gpu/turnip/2026-12-27-vkcts/README.md` |
| Khronos validation layer 1.4.370.0 | `validate` | Which Vulkan call is wrong? | `collect/gpu/turnip/2026-12-27-validation-layer/README.md` |
| GFXReconstruct 1.0.5 | `capture`, `replay` | Does a captured Vulkan frame look the same on two builds? | `collect/gpu/turnip/2026-12-27-gfxrecon/README.md` |
| Crash Diagnostic Layer 1.4.370 | `hang` | Which Vulkan command hung the GPU? Refuses classic render passes | `collect/gpu/d3d12/2026-12-27-dred/README.md` |
| PIX 2612.15 ARM64 | `pix` | What does a D3D12 frame do? Commands and image, no Adreno counters | `collect/gpu/d3d12/2026-12-27-pix/README.md` |
| PresentMon 2.6.1 (x64, emulated) | `frames` | How many frames reach the screen, and when? | `collect/gpu/wddm/2026-12-27-presentmon/README.md` |
| `cdb`, WinDbg 1.2612 ARM64 | `debug` | Where does a program crash? | `collect/gpu/d3d12/2026-12-27-dred/README.md` |
| 12 DirectX-Graphics-Samples (MIT, `6cbc15a09be3`) | `tools/pc/phone-trial.sh` | Do real D3D12 programs match the software adapter? | `collect/gpu/d3d12/2026-12-27-dxsamples/README.md` |

Limits they share:

- The three Vulkan layers need a program that is not elevated and that opens the Vulkan loader. Our OpenGL and Direct3D drivers open Turnip directly, so the layers do not see them. DXVK or vkd3d-proton beside a program should work (INFERRED).
- No message proves nothing until the summary says `layer loaded: True`.
- PresentMon does not see our OpenGL programs.
- The tools need the Visual C++ libraries, absent in this Windows: `C:\garnet-tools\vc`.
- PIX needs Developer Mode; the script turns it on only while it runs.

## Our own tools, extended

- `tools/pc/xhci_test.sh` tests the port logic of the patched `XhciSched.c` in 1.2 s. Run it before an image that changes xHCI. It proves nothing about the hardware.
- `tools/win/usb_tree.ps1` prints the USB tree over SSH: state, speed, VID:PID, problem code. Read only.
- `.githooks/pre-commit` checks the syntax of staged Python and shell, and runs `tools/docs_check.py` when a document changes.

## SHA-256 of the downloads

| Download | SHA-256 |
|---|---|
| UEFIExtract, x64 Linux ZIP | `ca2e48d3040b315cafbc593410dc9d142870a453a2909f097ec42834d557cb73` |
| lychee, x64 Linux | `1f4e0ef7f6554a6ed33dd7ac144fb2e1bbed98598e7af973042fc5cd43951c9a` |
| evtx_dump, x64 Linux | `879e5273ac6c1cba01ef06e81982a0f2bef1894d385d476d02f0323c47b5080f` |
| minidump-stackwalk, x64 Linux | `62711f554c3fb0e4ca553120b64961a0791e6895008f62be9e699929758cabf7` |
| LunarG Vulkan SDK ARM64 (the three layers) | `c74289e4589a77b37f3289dca6cda59bfbb1a0af70c359ece14b823653740e3c` |
| PresentMon, x64 console | `809c339627136cb618b1c702a330045614d90bed42a9a4c74f0d817d8142845a` |
| PIX ARM64 installer | `8235a30edc3161262f9cb246855465c081e9e53846aed45eea3eb7a7784ccad2` |

## Discarded

Dangerous here:

- Not chosen: Driver Verifier — boot hang, prohibited by `AGENTS.md`.
- Not chosen: CHIPSEC — reads protected MMIO (WHEA, hang).
- Not chosen: UEFI-SCT — writes UEFI variables and boot entries.
- Not chosen: USB-IF XHCICV, USB3CV — take over xHCI and cut off the boot SSD.
- Not chosen: KDNET-EEM-USB — changes BCD; unproven on our xHCI.
- Not chosen: USBPcap — filter driver and a restart; ARM64 unconfirmed.

Covered by what we have:

- Not chosen: RenderDoc — no Windows ARM64 build; GFXReconstruct and PIX.
- Not chosen: `D3DDred.js` — archived; `dred.cpp` reads the same data, empty on our driver even after a real hang.
- Not chosen: `cdb`, `dumpchk` on the PC — need Windows. Reconsider for a small kernel dump (`PAGEDU64`), which no tool of ours reads.
- Not chosen: UsbTreeView — window only; `usb_tree.ps1`.
- Not chosen: DriverStore Explorer — window only; `pnputil /enum-drivers`.
- Not chosen: Cinebench 2026 — `tools/win/cpu_freq_bench.ps1`.
- Not chosen: `python-evtx` — slower than `evtx_dump`.
- Not chosen: `adbutils` — wraps the `adb` calls of `tools/android/`.
- Not chosen: SQLite CLI — `patches/result.py`.
- Not chosen: pytest — same result as `unittest`.
- Not chosen: pre-commit — two short hooks need no framework.
- Not chosen: EDK2 `UnitTestFrameworkPkg` — `xhci_test.sh` compiles the file directly.
- Not chosen: `edk2-msm` — no SM7435; its kernel patcher does less than ours.

Too little for their cost:

- Not chosen: HLK — needs a second computer with Windows Server.
- Not chosen: CodeQL — its licence excludes our unpublished driver.
- Not chosen: Pester 6.3.0 — Windows commands still need stubs.
- Not chosen: markdownlint-cli2 0.25.0 — nearly all notices are style.
- Not chosen: FWTS 26.03 — aborts on our FADT and missed injected faults.
- Not chosen: 3DMark — ARM64 custom runs need a paid licence.
- Not chosen: Basemark GPU — always uploads its results.
- Not chosen: MVT — made for spyware forensics.
