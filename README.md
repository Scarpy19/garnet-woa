# Garnet Windows on ARM

Experimental Windows 11 ARM64 (25H2) port for the Xiaomi Redmi Note 13 Pro 5G
(`garnet`, SM7435). Windows runs from an external USB drive. Mu-Silicium UEFI is
loaded into RAM with `fastboot boot` and is never flashed.

Touch, buttons, battery, Bluetooth and Wi-Fi work with the drivers in this
repository. GPU acceleration (Direct3D 11 and 12, Vulkan, OpenGL), brightness and
120 Hz also work on the test phone, with a driver that is not published yet.

## Quick start

**[Start here: run Windows from a USB SSD](docs/INSTALL.md)**

Follow one page from Linux setup to the Windows desktop. Read the driver
limits before erasing a disk. One command builds the drivers and a double click
installs them.

## Risk and disclaimer

This is experimental, unsupported work with no warranty. The project is designed
to leave Android intact: do not flash firmware or write Android partitions, GPT,
RPMB or persistent UEFI variables. Stock-like UFS activity is not the same as
zero writes; see the [UFS risk analysis](docs/informes/NOUFS_WRITE_RISK.md).
An unlocked bootloader is required; unlocking may erase data. Back up your device
and understand the risks before proceeding. Windows test-signing is enabled for
the project's test-signed drivers, reducing system security.

## Status

Updated 2026-12-28, tested on one phone with Windows 11 25H2.

- ✅ works by following the guide
- 🔒 works on the test phone; its driver is **not published yet**
- 🚧 not finished
- ❌ does not work, not planned

| Feature | | Details |
|---|---|---|
| Desktop, restart, shutdown | ✅ | Every start needs a PC (`fastboot boot`) |
| Sleep | ✅ | Modern Standby enters and resumes; no deep CPU idle. With the GPU driver only the screen goes off (tested up to 27 minutes); battery use then is not measured |
| CPU | ✅ | 8 cores at fixed clocks, big cores at 1.9 GHz (Android reaches 2.4 GHz); no frequency scaling |
| RAM | ✅ | Windows sees 6953 MB; about 1 GB stays reserved |
| Touch | ✅ | 10 points; no tap to wake |
| Power and volume buttons | ✅ | |
| Battery and charging | ✅ | |
| Bluetooth | ✅ | Audio and PAN included |
| Wi-Fi | ✅ | 2.4 and 5 GHz |
| USB | ✅ | USB 2.0: storage, input, hubs, passive USB-C to USB adapter |
| GPU: desktop, Direct3D 11, Vulkan | 🔒 | Own WDDM driver for the Adreno 710, loaded by Windows at boot; Direct3D feature level 11_0; recovers when a GPU job hangs |
| Brightness | 🔒 | From Windows settings. Night light has no effect with the current driver |
| 60, 90 and 120 Hz | 🔒 | From Windows settings |
| Direct3D 12 | 🔒 | Installed with the driver, for ARM64 programs; feature level 11_0 |
| OpenGL | 🔒 | Version 4.6 for ARM64 programs; Khronos sample: 1,752 passed, 298 unsupported, 0 failed. Full conformance untested |
| Lower resolutions | 🔒 | 1080x2400 and 720x1600, from Windows settings |
| GPU power saving, higher clocks, x86/x64 programs | 🚧 | Power saving in development; the rest not started |
| Internal speakers | ❌ | Bluetooth audio works |
| Cameras, sensors, modem | ❌ | |
| Internal storage (UFS) | ❌ | No Windows driver, on purpose: keeps Android safe |
| Start without a PC | ❌ | Would need flashing |

Without the GPU driver, Windows uses its basic display driver: no acceleration,
fixed brightness and refresh rate. Hardware support is not guaranteed on another
installation, and the boot image alone does not include the drivers. Evidence
and limits: [current status](docs/STATUS.md).

## Repository

| Path | Contents |
|---|---|
| [uefi](uefi/README.md) | Pinned firmware patch series and build instructions |
| `drivers/` | Project drivers and patch notes; the [driver kit](docs/DRIVER_KIT.md) builds and installs them |
| [tools](tools/android/README.md) | PC, Windows and read-only Android utilities |
| [docs](docs/INDEX.md) | Status, replication, research and decisions |
| [GLOSSARY.md](GLOSSARY.md) | Project terminology |

## Documentation and agents

Start with the [documentation index](docs/INDEX.md),
[status](docs/STATUS.md), and [technical reference](docs/REPLICATION_GUIDE.md).
AI agents must read [AGENTS.md](AGENTS.md) for safety and workflow rules.
Contributors: activate the publication hook with `git config core.hooksPath .githooks`.

## Credits

- [Project-Silicium / Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium)
  for the UEFI foundation.
- [WOA-Project / Qualcomm-Reference-Drivers](https://github.com/WOA-Project/Qualcomm-Reference-Drivers)
  for upstream driver sources used in this work.
- [ximiyad123](https://github.com/ximiyad123) for the xHCI hub enumeration
  fixes (PR #1).
- [Mesa](https://www.mesa3d.org/) (Turnip, Zink), [DXVK](https://github.com/doitsujin/dxvk),
  [vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton) through the
  [D-Ogi fork](https://github.com/D-Ogi/vkd3d-proton), and Triton (Turing Software),
  the base of the user-mode part of the unpublished GPU driver.
- [qdl](https://github.com/linux-msm/qdl) contributors for the diagnostic
  capture tool; this project uses an audited local build.

See [NOTICE.md](NOTICE.md) for pinned revisions, third-party terms and trademarks.
Project-authored material is licensed under the [MIT License](LICENSE), except
where third-party terms apply.
