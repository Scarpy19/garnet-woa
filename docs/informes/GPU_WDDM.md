# GPU — WDDM driver stack

Owner of the WDDM miniport, its user-mode clients and their results. State and next step: `GPU.md`. Runs are G109, 25H2, 2026-12-24, OBSERVED, WHEA 0, unless noted. `drivers/garnet-*` and `collect/` are private.

## Miniport (`drivers/garnet-wddm/`)

- WDDM 2.7, GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. Bring-up shared with the KMDF driver: `drivers/garnet-gpu/hw_a710.c`.
- Builds: `none` touches no hardware and logs what dxgkrnl asks; `a710` drives the GPU. Host tests with mutants: `drivers/garnet-wddm/test.sh`.
- INF version = `0.0.<build>.0` from build 5 on (0.0.1.0 before).
- Design `collect/2026-12-23-wddm-exec/DESIGN.md`, review `CODE_REVIEW.md` beside it; gates `collect/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/2026-12-23-wddm-ddi/MATRIX.md`; startup reading `collect/2026-12-24-wddm-none/STATIC.md`.
- `SupportPerEngineTDR` stays 0: dxgkrnl does not force it, and we have no engine reset.
- Not chosen: porting SharkyWoA's miniport — it writes the APPS TCS. BasicDisplay plus render-only as the end state — does not accelerate DWM (INFERRED).

### Hazards

- A hung or faulting job, or sleep, ends in a bugcheck (INFERRED): no GPU reset. Controlled loads only, phone awake.
- One GPU bring-up per boot: a new build needs a restart. Never load the KMDF driver and the miniport in one boot.
- `a710` never autoloads: the installer sets service `Start`=4 after the load.
- `PHYSICALADAPTERCAPS` must return `DxgkPhysicalAdapterHandle` = `DXGKRNL_INTERFACE.DeviceHandle`. NULL is bugcheck 0x7E in `dxgkrnl!DpiGetPnpRegistryKeyName` (`dumps/ramdump_wddmnone2_49ca26c9_20261224_004318/ANALYSIS.md`).
- `HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\DisableAutoAcpiPostDeivce`=1 (sic) is required while render-only. Without it dxgkrnl takes our ACPI adapter for the boot display (`DpiFdoDetectPostDevice`): event 549 `StartAdapter_PostDeviceIsRenderOnly`, code 43, black screen, Windows alive.
- The `wddm_client` binary older than the first `a710` load submitted arbitrary data: never run it on `a710`.
- Turnip is registered as the system Vulkan driver (`HKLM\SOFTWARE\Khronos\Vulkan\Drivers`): any Vulkan program may use it while the driver is loaded.

### Loads

| Build | Boot | Change | Result |
|---|---|---|---|
| inert | before `none` | rollback proof | PASS, `collect/2026-12-24-wddm-inert/` |
| `none` 1, 2 | | first loads | FAIL, bugcheck 0x7E (handle above) |
| `none` 3 | | handle returned | FAIL, code 43, black screen (event 549) |
| `none` 4 | | registry value above | PASS, code 0; then 1000 empty jobs, two clients, one killed; also with the package installed at boot 01:16:57. `collect/2026-12-24-wddm-none/` |
| `a710` 1 `01ec4eac…` | 01:16:57 | real GPU | PASS, 1100 exact compute jobs (1 MiB compared each), 1000 NOP. `collect/2026-12-24-wddm-a710/` |
| 2 `4a34afdb…` | 01:40:41 | 0.5 ms wait timer instead of 15.6 ms ticks; log keeps 256 entries for errors | PASS, D3D11 cube 33 to 200+ fps. `v2/` |
| 3 `1879116f…` | 01:50:48 | NODEPERFDATA, ADAPTERPERFDATA answered | PASS, Task Manager Performance page shows data (user). `v3/` |
| 4 `33ee7ae4…` | 02:11:07 | cached allocations the GPU snoops | PASS, table below. `v4/` |
| 5 `b5a219f4…` | 02:19:33 | real-time executor thread | PASS, no gain (142 and 24 fps beside 4 and 8 busy threads): dropped. `v5/` |

Not covered: GPU fill/copy paging, preemption, timeout reset, load at boot.

### Facts learned

- dxgkrnl discards its own usage statistics when NODEPERFDATA or ADAPTERPERFDATA fails (`collect/2026-12-24-wddm-a710/PERF.md`, probe `kmtq.c`). We report 345 MHz: the clock we request, not a measurement. Temperature, power and fan are 0 = not measured.
- The GPU snoops CPU caches: MAIR index 1 write-back, inner shareable (`GW_CACHED`). The vendor DT marks the GPU SMMU `dma-coherent`; KGSL lists IOCOHERENT.
- Presenting copies every frame with the CPU. Reads of GPU memory, slow core / fast core: uncached 142 / 1570 MB/s, cached 4900 / 6900.

| D3D cube, fps (`collect/2026-12-24-fps/`) | Build 3, uncached | Build 4, cached |
|---|---|---|
| D3D11, Windows idle | 222 | 305 |
| D3D12, Windows idle | 285 | 335 |
| D3D11 on the slow cores | 51 | 258 |
| D3D11 beside 4 busy threads | 44 | 161 |
| D3D11 beside 8 busy threads | 3 | 28 |

What remains under load is ordinary CPU competition with the program itself (INFERRED). Right after a restart Windows is busy: measure later.

## Clients

| Layer | State | Evidence |
|---|---|---|
| `wddm_client` (D3DKMT, compute fixture) | PASS; negative control on `none` fails as it must | `drivers/garnet-wddm/wddm_client.c` |
| Turnip over D3DKMT, `6ee8b9ba…` | PASS: compute, 303 exact triangles in sysmem, gmem, gmem with UBWC | `collect/2026-12-24-turnip-wddm/` |
| D3D11 per app: DXVK 3.2.1 | PASS, at most 1 level from WARP | `C:\drivers\garnet-d3d11-wddm\cube.ps1` |
| D3D12 per app: vkd3d-proton 3.2, unpatched | PASS, FL 11_1, SM 6.0. No FP64 shaders or timestamps; FL 12_0 blocked by sparse residency | `collect/2026-12-24-vkd3d/` |
| D3D11 user-mode driver, phase 1 | PASS loaded directly, not registered: device, clear, triangle exact | `drivers/garnet-umd/`, `collect/2026-12-24-umd/` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

## Procedure

Install, rescue restart and rollback: `collect/2026-12-23-wddm-inf/ROLLBACK.md`. New build: restart into G109, then on the phone in `C:\drivers\garnet-wddm-a710`: `swap.ps1` (old package out), `run.ps1` (load, NOP, compute), `stress.ps1`; then `C:\drivers\garnet-turnip-wddm\run.ps1`. Frame rate: `phases.ps1`, `load.ps1` in `C:\drivers\garnet-fps`.
