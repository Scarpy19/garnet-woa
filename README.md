# Garnet Windows on ARM

Experimental Windows 11 23H2 ARM64 port for the Xiaomi Redmi Note 13 Pro 5G
(`garnet`, SM7435). Windows runs from an external USB drive. Mu-Silicium UEFI is
loaded into RAM with `fastboot boot` and is never flashed.

## Quick start

**[Start here: run Windows from a USB SSD](docs/INSTALL.md)**

Follow one page from Linux setup to the Windows desktop. Read the driver
limits before erasing a disk. All drivers also work on a fresh 25H2 install;
installing them in a single run is still being tested.

## Risk and disclaimer

This is experimental, unsupported work with no warranty. The project is designed
to leave Android intact: do not flash firmware or write Android partitions, GPT,
RPMB or persistent UEFI variables. Stock-like UFS activity is not the same as
zero writes; see the [UFS risk analysis](docs/informes/NOUFS_WRITE_RISK.md).
An unlocked bootloader is required; unlocking may erase data. Back up your device
and understand the risks before proceeding. Windows test-signing is enabled for
the project's test-signed drivers, reducing system security.

## Status

| Works | Doesn't work (yet) |
|---|---|
| Desktop, restart/shutdown; sleep = Modern Standby (S0 low-power idle) enters and resumes, CPU idle limited to WFI (no deep C-states) | GPU acceleration (in progress) |
| 8 cores at fixed clocks (big cores 1.9 GHz) | CPU frequency scaling (Android reaches 2.4 GHz) |
| Touch, 10 points at once | Touch with screen off (tap to wake) — not planned |
| Power and volume buttons | Internal speakers (Bluetooth audio works) |
| Battery and charging | Brightness control, 120 Hz |
| Bluetooth (incl. PAN) | Cameras, sensors, modem — not planned |
| Wi-Fi 2.4 and 5 GHz | Internal storage (UFS): no Windows driver; UEFI only reads firmware — not planned (keeps Android safe) |
| USB 2.0 (hub, storage, input); open-source UEFI xHCI host, external hubs fixed | Booting without a PC (`fastboot boot` each time) — not planned (would need flashing) |
| | USB-C to USB (OTG-style) adapter not detected since the new USB host (regression, under investigation) |

Hardware support is not guaranteed on another installation; an image alone does
not provide the drivers. See [current status](docs/STATUS.md) for supported
components, evidence and limitations.

## Repository

| Path | Contents |
|---|---|
| [uefi](uefi/README.md) | Pinned firmware patch series and build instructions |
| [drivers](drivers/minipep/INSTALL.md) | Project drivers and driver-related work |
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
- [qdl](https://github.com/linux-msm/qdl) contributors for the diagnostic
  capture tool; this project uses an audited local build.

See [NOTICE.md](NOTICE.md) for pinned revisions, third-party terms and trademarks.
Project-authored material is licensed under the [MIT License](LICENSE), except
where third-party terms apply.
