# User-mode graphics and API coverage

OBSERVED unless marked: G109, Windows 11 25H2, 2026-12-24 to 28, WHEA 0. Evidence paths are private.

## Contracts and limits
- `pfnPresent1` may bring several surfaces (DirectComposition): submit all, give only the last to `pfnPresentCb`. Refusing makes XAML programs recreate the device for ever (OBSERVED, build 19).
- **dwm compiles pipelines on a thread with a 128 KiB stack**: large local arrays in our DLLs kill the desktop (0xC00000FD, build 24). Turnip's largest since build 25: 15 KiB. `dumps/dwm_v24_20261224_1528/ANALYSIS.md`.
- The installed user-mode DLL is locked while the driver runs. It is replaced with a new package at a live stop and start (from 0.0.51.0, OBSERVED); open programs may keep the old.
- The INF registers Vulkan (`VulkanDriverName`, 0.0.58.0) and OpenGL (`OpenGLDriverName`, 0.0.55.0) on the adapter: any ARM64 program uses them with no files beside it (`vkinfo`, `gl_installed.ps1` PASS, OBSERVED).
- The D3D11 driver declares level 11_0: 11_1 promises a forced sample count that DXVK on Turnip ignores (OBSERVED: Direct2D icons may come out nearly transparent). Integer vertex inputs are right (OBSERVED). `rt_test` checks both.
- **Stopped adapter:** Windows neither signals our monitored fences nor sets them to `UINT64_MAX` when the driver is stopped; DWM waited for ever in Turnip `wddm_wait` (black screen, stacks OBSERVED with 0.0.48.0). Since 0.0.49.0 every long wait asks each 200 ms with `D3DKMTQueryAdapterInfo`, from any thread; c00002b6 = device removed. Never wait without that check. From 0.0.82.0 the same check also asks the device state, so a plain Vulkan wait reports a hang as device lost after about 2.5 s (OBSERVED). After a device loss refuse the job before touching any sync: dwm crashed in `RtlEnterCriticalSection` at a driver stop until 0.0.57.0 (`collect/gpu/wddm/2026-12-25-dwm-freeze/crash/`; then 0 crashes in 15 stops, OBSERVED).
- **Shaders kept on disk** (from 0.0.68.0, OBSERVED on Vulkan): Turnip stores them in `%LOCALAPPDATA%\GarnetTurnip`, 64 MiB at most; 16 pipelines 51 to 86 ms the first time, under 1 ms later. Off for dwm, Windows programs and sandboxes. Not measured in a D3D11 program. `collect/gpu/turnip/2026-12-26-turnip-fixes/cache/README.md`.
- **Own D3D12 driver for every ARM64 program from 0.0.74.0** (OBSERVED): DDI 0082 on Triton's MIT translation, vkd3d-proton 3.2 and its own copy of Turnip, level 11_0. Shared resources (other device, other process, D3D11 both ways, keyed mutex, fence), CPU access to 1D, 2D, 3D, array and compressed textures, antialiasing resolves (call, region, render pass, depth MIN/MAX), windowed flips. Registry `HKLM\SOFTWARE\Garnet\D3D12`: `Off=1` disables it, `Log=1` writes `%TEMP%\d12-<program>.log`.
  - 10 of 12 official DirectX samples run in RGBA8, the 5 static ones pixel for pixel like the software adapter. `D3D12nBodyGravity` fails by a bug of the sample and runs with that line fixed. `D3D12ExecuteIndirect` changes a root constant buffer view (INFERRED): refused, needs `force_raw_va_cbv`, off.
  - vkd3d-proton's tests, build 17 (`phone-49-full`), 632 cases: 566 without failures (some with skips), 44 fail, 17 crash, 5 time out.
  - **From 0.0.78.0**, OBSERVED on the phone with builds 22 and 24: shader model 6.5, variable rate shading tier 1, view instancing tier 2, any border colour (4096 per device). From 0.0.83.0 also view instancing with a layer or viewport written by the shader, and `ExecuteIndirect` with state changes (unmerged Mesa code; not with root constant buffer views). Evidence: `collect/gpu/d3d12/2026-12-26-triton-umd/` (`TESTS.md`).
  - Not chosen: level 11_1 — needs forced sample counts up to 16 and with a render target; Turnip has 1, 2 and 4 without one (user, 2026-12-27). Level 11_0 asks for 8 without a target: refused too, a known gap. 6.6 is not possible (no 64-bit buffer atomics). Open: tiled resources.
- **Border colours** (from 0.0.86.0): Direct3D 11 and Vulkan take any (OBSERVED; before: black), OpenGL too (INFERRED). At most 4096 such samplers per device, then `VK_ERROR_TOO_MANY_OBJECTS`. `collect/gpu/turnip/2026-12-28-border/`.
- **GPU timestamps** (from 0.0.87.0, OBSERVED): 19.2 MHz, same rate as the Windows clock within 0.001 %, also after idle. `collect/gpu/turnip/2026-12-28-timestamps/`.
- **Keep at every Mesa update:** 16-bit `log2` and inverse square root are computed in 32 bits (`ir3_lower_bit_size`); otherwise tiny inputs saturate at 65504 (6 CTS failures, 0 since 0.0.87.0).
- **WebGPU:** Edge 140 finds no adapter: its GPU process loads only Microsoft-signed DLLs and Windows blocks `garnet_d3d12umd.dll` (OBSERVED). With that rule off it draws on the Adreno: `tools/win/edge_webgpu_shortcut.ps1` makes a separate, less protected Edge.
- **Hazard, a7xx gen1:** a branch on a scalar predicate that stays live can go the wrong way. Turnip runs without them from 0.0.83.0 (`has_scalar_predicates = False`): 5 of 5 CTS cases failed before, 0 after (OBSERVED). Keep it at every Mesa update. Cost not measured.
- **D3D12 contracts** (OBSERVED on Windows 26200): `ExecuteCommandLists` must return without waiting for the GPU, or a program with a queued wait blocks itself; a creation may fail only with E_OUTOFMEMORY or device removed, any other error removes the device (pipelines too: up to 0.0.77.0 a refused one, such as 8 forced samples, lost it); textures on CPU-visible heaps need a custom heap in the engine; Windows asks 1 to 32 samples for every format, so that answer must be cheap; level 1_0_GENERIC refuses root signatures. `ResolveSubresourceRegion` removes the device below programmable sample positions tier 1. A `ResourceDataSize` other than the one Windows expects for a layout the program chose removes the device.

- **Mesa's per-program settings do not work in a Windows build without regex.h**: `xmlconfig.c` never matches an engine name, so up to 0.0.75.0 DXVK and vkd3d ran without their profile. Fixed in 0.0.76.0 (OBSERVED: texture coordinates now round to the nearest 1/256 texel). WARP truncates there: never use it as that reference. A new Mesa tree needs `profile.py` again: `collect/gpu/turnip/2026-12-27-engine-profile/`.

D3D cube, cached (build 4) against uncached (build 3): D3D11 305 / 222 fps idle, 28 / 3 beside 8 busy threads; D3D12 335 / 285 (`collect/gpu/wddm/2026-12-24-fps/`). The loss under load is CPU competition (INFERRED). Never measure right after a restart.
## Clients

| Layer | State | Evidence |
|---|---|---|
| `wddm_client` (D3DKMT, compute fixture) | PASS; negative control on `none` fails as it must | `drivers/garnet-wddm/wddm_client.c` |
| Turnip over D3DKMT, `6ee8b9ba…` | PASS: compute, 303 exact triangles in sysmem, gmem, gmem with UBWC | `collect/gpu/turnip/2026-12-24-turnip-wddm/` |
| D3D11 per app: DXVK 3.2.1 | PASS, at most 1 level from WARP | `C:\drivers\garnet-d3d11-wddm\cube.ps1` |
| D3D12 per app: vkd3d-proton 3.2, unpatched | PASS, FL 11_1, SM 6.0. No FP64 shaders or timestamps; FL 12_0 blocked by sparse residency | `collect/gpu/d3d12/2026-12-24-vkd3d/` |
| D3D11 user-mode driver, installed by the INF | On the system `d3d11.dll`, declares feature level 11_0: offscreen, shared, keyed mutex and window PASS; dwm, explorer and normal programs use it. Programs survive a GPU reset (0.0.35.0, 0.0.38.0) | `drivers/garnet-umd/`; DLLs of 0.0.87.0 `collect/2026-12-28-umd-v87/`; device loss `collect/2026-12-24-umd3/`, `collect/gpu/d3d11/2026-12-25-umd-lost/README.md` |
| OpenGL: Zink on Turnip, installed by the INF | GL 4.6 from 0.0.87.0 (3.2 before: no GPU timestamps): compute with doubles, tessellation, exact pixels PASS, `collect/gpu/opengl/2026-12-28-gl46/`. `sources/mesa-t3`. Keep our Zink fix at every Mesa update (`is_generated_gs_bound`, crash at `zink_compiler.c:1568`; absent upstream on 2026-12-25). | `collect/gpu/opengl/2026-12-25-scene-fix/` (`NOTES.md`, `fix.patch`), `collect/gpu/opengl/2026-12-25-mesa-main/` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

OpenGL binaries older than 2026-12-25 lack the desktop hang fix: do not use them. A reported feature level alone proves no feature.
