# User-mode graphics and API coverage

OBSERVED unless marked otherwise: G109, Windows 11 25H2, 2026-12-24/25, WHEA 0. Evidence paths are private.

## Contracts and limits
- `pfnPresent1` may bring several surfaces (DirectComposition): submit all, give only the last to `pfnPresentCb`. Refusing makes XAML programs create the device again without end (OBSERVED, build 19).
- **dwm compiles pipelines on a thread with a 128 KiB stack**: large local arrays in our user-mode DLLs kill the desktop (0xC00000FD, build 24). Largest Turnip frame since build 25: 15 KiB. `dumps/dwm_v24_20261224_1528/ANALYSIS.md`.
- The installed user-mode DLL is locked while the driver runs. It is replaced with a new package at a live stop and start (from 0.0.51.0, OBSERVED); a program that stayed open may hold the old copy.
- The INF registers Vulkan (`VulkanDriverName`, 0.0.58.0) and OpenGL (`OpenGLDriverName`, 0.0.55.0) on the adapter: any ARM64 program uses them with no files beside it (`vkinfo`, `gl_installed.ps1` PASS, OBSERVED).
- The D3D11 driver declares feature level 11_0 since 0.0.47.0: 11_1 promises a forced sample count that DXVK on Turnip ignores (OBSERVED on the phone with the old DLL: Direct2D icons may come out nearly transparent). Integer vertex inputs are right with the old and the new DLL on the system runtime (OBSERVED). `rt_test` checks both.
- **Stopped adapter:** Windows neither signals our monitored fences nor sets them to `UINT64_MAX` when the driver is stopped; DWM waited for ever in Turnip `wddm_wait` (black screen, stacks OBSERVED with 0.0.48.0). Since 0.0.49.0 every long wait asks each 200 ms with `D3DKMTQueryAdapterInfo`, from any thread; c00002b6 = device removed. Never wait without that check. It does not notice a GPU reset: a plain Vulkan wait then reports device lost only when its own timeout ends (OBSERVED, 8 s and 20 s; without a timeout probably never, INFERRED; `collect/gpu/d3d12/2026-12-27-dred/README.md`). After a device loss refuse the job before touching any sync: dwm crashed in `RtlEnterCriticalSection` at a driver stop until 0.0.57.0 (`collect/gpu/wddm/2026-12-25-dwm-freeze/crash/`; then 0 crashes in 15 stops, OBSERVED).
- **Shaders kept on disk** (from 0.0.68.0, OBSERVED on Vulkan): Turnip stores them in `%LOCALAPPDATA%\GarnetTurnip`, 64 MiB at most; 16 pipelines 51 to 86 ms the first time, under 1 ms later. Off for dwm, Windows programs and sandboxes. Not measured in a D3D11 program. `collect/gpu/turnip/2026-12-26-turnip-fixes/cache/README.md`.
- **Own D3D12 driver, installed for every ARM64 program from 0.0.74.0** (OBSERVED, 2026-12-27): DDI 0082 on Triton's MIT translation, vkd3d-proton 3.2 and its own copy of Turnip, level 11_0, shader model 6.0. Shared resources (other device, other process, D3D11 both ways, keyed mutex, fence), CPU access to 1D, 2D, 3D, array and compressed textures, antialiasing resolves (call, region, render pass, depth MIN/MAX), windowed flips. Registry `HKLM\SOFTWARE\Garnet\D3D12`: `Off=1` disables it, `Log=1` writes `%TEMP%\d12-<program>.log`.
  - 10 of 12 official DirectX samples run in RGBA8, the 5 static ones pixel for pixel like the software adapter. `D3D12nBodyGravity` fails by a bug of the sample and runs with that line fixed. `D3D12ExecuteIndirect` changes root arguments, which needs `VK_EXT_device_generated_commands`, absent in Turnip: refused, will not be done (user, 2026-12-27).
  - vkd3d-proton's tests, build 17 (`phone-49-full`), 632 cases: 566 without failures (some with skips), 44 fail, 17 crash, 5 time out.
  - Open: level 11_1 and cheap optional features, tiled resources. Evidence: `collect/gpu/d3d12/2026-12-26-triton-umd/` (`TESTS.md`).
- **D3D12 contracts** (OBSERVED on Windows 26200): `ExecuteCommandLists` must return without waiting for the GPU, or a program with a queued wait blocks itself; a creation may fail only with E_OUTOFMEMORY or device removed, any other error removes the device; textures on CPU-visible heaps need a custom heap in the engine; Windows asks 1 to 32 samples for every format, so that answer must be cheap; level 1_0_GENERIC refuses root signatures. `ResolveSubresourceRegion` removes the device below programmable sample positions tier 1. A `ResourceDataSize` other than the one Windows expects for a layout the program chose removes the device.

D3D cube, cached (build 4) against uncached (build 3): D3D11 305 / 222 fps idle, 28 / 3 beside 8 busy threads; D3D12 335 / 285 (`collect/gpu/wddm/2026-12-24-fps/`). What remains under load is ordinary CPU competition with the program itself (INFERRED). Right after a restart Windows is busy: measure later.
## Clients

| Layer | State | Evidence |
|---|---|---|
| `wddm_client` (D3DKMT, compute fixture) | PASS; negative control on `none` fails as it must | `drivers/garnet-wddm/wddm_client.c` |
| Turnip over D3DKMT, `6ee8b9ba…` | PASS: compute, 303 exact triangles in sysmem, gmem, gmem with UBWC | `collect/gpu/turnip/2026-12-24-turnip-wddm/` |
| D3D11 per app: DXVK 3.2.1 | PASS, at most 1 level from WARP | `C:\drivers\garnet-d3d11-wddm\cube.ps1` |
| D3D12 per app: vkd3d-proton 3.2, unpatched | PASS, FL 11_1, SM 6.0. No FP64 shaders or timestamps; FL 12_0 blocked by sparse residency | `collect/gpu/d3d12/2026-12-24-vkd3d/` |
| D3D11 user-mode driver, installed by the INF | On the system `d3d11.dll`, declares feature level 11_0: offscreen, shared, keyed mutex and window PASS; dwm, explorer and normal programs use it. Programs survive a GPU reset (0.0.35.0, 0.0.38.0) | `drivers/garnet-umd/`; DLLs of 0.0.70.0 `collect/2026-12-26-umd-v68/`, of 0.0.62.0 `collect/2026-12-25-umd15/`; first `collect/2026-12-24-umd2/`; device loss `collect/2026-12-24-umd3/`, `collect/gpu/d3d11/2026-12-25-umd-lost/README.md` |
| OpenGL: Zink on Turnip, installed by the INF | `smoke` and `scene` PASS (GL 3.2, exact pixels, resize, 1271 frames in 20 s), 2026-12-25, `sources/mesa-t3`. The old crash (`zink_compiler.c:1568`) was a Mesa bug: after an internal blit Zink forgot that the bound geometry shader was its own (`is_generated_gs_bound`); fix still absent upstream that day. | `collect/gpu/opengl/2026-12-25-scene-fix/` (`NOTES.md`, `fix.patch`), `collect/gpu/opengl/2026-12-25-mesa-main/` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

Use the 2026-12-25 OpenGL set: earlier binaries predate the desktop hang fix. A reported feature level alone proves no feature. See the GPU plan for per-level gates.
