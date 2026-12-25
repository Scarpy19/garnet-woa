# User-mode graphics and API coverage

OBSERVED unless marked otherwise: G109, Windows 11 25H2, 2026-12-24/25, WHEA 0. Evidence paths are private.

## Contracts and limits
- `pfnPresent1` may bring several surfaces (DirectComposition): submit all, give only the last to `pfnPresentCb`. Refusing makes XAML programs create the device again without end (OBSERVED, build 19).
- **dwm compiles pipelines on a thread with a 128 KiB stack**: large local arrays in our user-mode DLLs kill the desktop (0xC00000FD, build 24). Largest Turnip frame since build 25: 15 KiB. `dumps/dwm_v24_20261224_1528/ANALYSIS.md`.
- The user-mode DLL cannot be replaced without a restart: Windows reads its path at adapter start and the installed file is locked (OBSERVED).
- Turnip is registered as the system Vulkan driver (`HKLM\SOFTWARE\Khronos\Vulkan\Drivers`): any Vulkan program may use it while the driver is loaded.
- The D3D11 driver declares feature level 11_0 since 0.0.47.0: 11_1 promises a forced sample count that DXVK on Turnip ignores (OBSERVED on the phone with the old DLL: Direct2D icons may come out nearly transparent). Integer vertex inputs are right with the old and the new DLL on the system runtime (OBSERVED). `rt_test` checks both.
- **Stopped adapter:** Windows neither signals our monitored fences nor sets them to `UINT64_MAX` when the driver is stopped; DWM waited for ever in Turnip `wddm_wait` (black screen, stacks OBSERVED with 0.0.48.0). Since 0.0.49.0 every long wait asks each 200 ms with `D3DKMTQueryAdapterInfo`, from any thread; c00002b6 = device removed. Never wait without that check.

D3D cube, cached (build 4) against uncached (build 3): D3D11 305 / 222 fps idle, 28 / 3 beside 8 busy threads; D3D12 335 / 285 (`collect/gpu/wddm/2026-12-24-fps/`). What remains under load is ordinary CPU competition with the program itself (INFERRED). Right after a restart Windows is busy: measure later.
## Clients

| Layer | State | Evidence |
|---|---|---|
| `wddm_client` (D3DKMT, compute fixture) | PASS; negative control on `none` fails as it must | `drivers/garnet-wddm/wddm_client.c` |
| Turnip over D3DKMT, `6ee8b9ba…` | PASS: compute, 303 exact triangles in sysmem, gmem, gmem with UBWC | `collect/gpu/turnip/2026-12-24-turnip-wddm/` |
| D3D11 per app: DXVK 3.2.1 | PASS, at most 1 level from WARP | `C:\drivers\garnet-d3d11-wddm\cube.ps1` |
| D3D12 per app: vkd3d-proton 3.2, unpatched | PASS, FL 11_1, SM 6.0. No FP64 shaders or timestamps; FL 12_0 blocked by sparse residency | `collect/gpu/d3d12/2026-12-24-vkd3d/` |
| D3D11 user-mode driver, installed by the INF | On the system `d3d11.dll`, declares feature level 11_0: offscreen, shared, keyed mutex and window PASS; dwm, explorer and normal programs use it. Programs survive a GPU reset (0.0.35.0, 0.0.38.0) | `drivers/garnet-umd/`; DLLs of 0.0.49.0 `collect/2026-12-25-umd6/`; first `collect/2026-12-24-umd2/`; device loss `collect/2026-12-24-umd3/`, `collect/gpu/d3d11/2026-12-25-umd-lost/README.md` |
| OpenGL per app: Zink on Turnip | `smoke` PASS (GL 3.2, exact pixels); `scene` draws its first picture, then crashes in the first `SwapBuffers`: Zink `bound_bo_access_instr` reads a NULL variable (`zink_compiler.c:1568`, OBSERVED); why it is missing: UNKNOWN (0.0.45.0) | `collect/gpu/opengl/2026-12-25-opengl/NOTES.md`, `collect/gpu/opengl/2026-12-25-scene-crash/ANALYSIS.md` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

Use the 2026-12-25 OpenGL set: earlier binaries predate the desktop hang fix. A reported feature level alone proves no feature. See the GPU plan for per-level gates.
