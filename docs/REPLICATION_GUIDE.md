# Replication guide — Windows 11 23H2 ARM64 on `garnet` from USB

Goal reached 2026-11-26: Windows 11 23H2 ARM64 (22631.2715) desktop on a Xiaomi Redmi Note 13 Pro 5G (`garnet`, SM7435-AB), booted from an external USB drive via a Mu-Silicium v4.1 image loaded in RAM with `fastboot boot`. Phase 2 = peripherals + publication. Current state/next step: `docs/STATUS.md`; per-boot log is maintainer-only/private. Evidence tags: PROVEN (isolated), BUNDLED (with other changes), CARRIED (never isolated). 25H2 Pro on a USB SSD also reached the desktop on G107 (2026-12-22; no project driver installed yet; [first boot](#first-boot-of-the-ssd)).

## 0. Prerequisites and safety

| Item | Used |
|---|---|
| Phone | `garnet`, SM7435-AB, unlocked bootloader, `fastboot` |
| USB drive | SanDisk 3.2Gen1 Ultra Flair `0781:5591`, ~57.3 GiB |
| Dock | powered hub + PD; phone USB-C is USB 2.0 only (no DP Alt Mode/USB3); no VBUS from phone on non-ADSP images (G59+ADSP can use an unpowered hub) |
| Peripherals | USB mouse + on-screen keyboard for OOBE |
| PC | Linux with `fastboot`/`adb`, git, LLVM/clang 21, `aarch64-linux-gnu-objdump`, `llvm-objcopy`, Python; separate Windows PC + Rufus to write the USB |

Read the mandatory [safety rules](../AGENTS.md#safety) before proceeding; see also the [UFS risk analysis](informes/NOUFS_WRITE_RISK.md).

## 1. Build

Public setup and build: [UEFI instructions](../uefi/README.md). Maintainer builds use `sources/Mu-Silicium-v4.1`; its `Silicium-ACPI/Platforms/Xiaomi/garnet/` is untracked in its submodule, so a submodule checkout does not restore it. Do not pass `-c` or `-u` to the upstream build script. Recipe evidence: the private per-boot image history.

## 2. Images and boot

Current images, hashes and roles: [status](STATUS.md). The public build produces `Mu-garnet.img`.

```sh
fastboot devices
fastboot boot /path/to/new-checkout/Mu-garnet.img
```

`fastboot boot` does not persist: after every Windows reboot the phone returns to Android and the command must be repeated. Connect the USB drive to the dock **before** booting. Expected first boot: fastboot → UEFI DEBUG lines → Windows logo/spinner → "Getting ready" (several automatic restarts, repeat `fastboot boot`) → OOBE (mouse + on-screen keyboard) → desktop, 8 cores, 8 GB RAM (2 GB "hardware reserved"). For every compiled image report the SHA-256, the exact `fastboot boot` line and the DEBUG lines to transcribe (prefix, expected value, meaning) before any photo.

Unpowered hub (G59/ADSP only): boot G59 with the PC cable, swap to the unpowered hub at the boot menu, wait ~10 s → USB Storage; never unplug the hub while Windows runs (change PD chargers with Windows off; unplug can BSOD 0x7B).

## Windows USB

### Image source

- Windows 11 23H2 ARM64, build 22631.2715, CLIENT ESD, English (UK, `en-gb`), Professional edition installed. ESD SHA-1 `ba1791a1d488b2b53e8d8c7737399f6b1f82da86` (verify before converting).
- Source: official Microsoft ESD listed at [WoR Project ESD Image Downloader](https://worproject.com/esd). Converted to ISO with [abbodi1406's ESD>ISO converter](https://github.com/abbodi1406/BatUtil/tree/master/esd-decrypter-wimlib): place the ESD beside `decrypt.cmd` and run it.
- We do not host or redistribute Windows ISO/ESD files; Microsoft licensing applies.
- 24H2 was briefly tried but not fully tested. 23H2 was selected on community recommendation. **UNKNOWN:** whether 24H2 works; version and KEP evidence: [`WIN_VERSIONS.md`](informes/WIN_VERSIONS.md).

### Rufus

Rufus ran on a separate Windows PC. Settings used:

| Setting | Value |
|---|---|
| Rufus | 4.16 |
| Boot selection / image option | Windows To Go |
| Partition scheme / target filesystem | GPT / NTFS |
| USB | 64 GB SanDisk, USB ID `0781:5591` |
| Windows User Experience | Prevent Windows To Go from accessing internal disks; remove online Microsoft account requirement; create a local account; disable data collection; set regional options same as this PC |

BCD read back on the running Windows USB (2026-12-10): `{current}` winload.efi, `locale en-GB`, `testsigning Yes`, `recoveryenabled No`, `nx OptIn`, `bootmenupolicy Standard`, `isolatedcontext Yes`; `{bootmgr}` default `{current}`, `timeout 30`. Only `testsigning` was set by hand (section 4); the rest are Rufus/Windows defaults.

For a from-scratch USB, connect a USB mouse and keyboard through the dock and repeat `fastboot boot` through each automatic "Getting ready" restart. After first desktop, optional settings used on 23H2: `tools/win/garnet_settings_20261128.md` (`AutoReboot=0`, `chkntfs /x C:`, hibernate off, WU pinned to 23H2, driver search off; rollback `tools/win/revert_garnet_settings.ps1`).

### Windows 11 25H2 installer USB

- Source: `26200.6584.250915-1905.25h2_ge_release_svc_refresh_CLIENT_CONSUMER_A64FRE_en-gb.iso`, 7,306,639,360 bytes, SHA-256 `f00ca08fd3b58024817b1ca2a91b8f299ce4f8be9b80bbf79de32c91e217d2bb`. Link source: [massgrave.dev Windows ARM links](https://massgrave.dev/windows_arm_links), which links to Microsoft. Hash matches a third-party listing; Microsoft has not confirmed it. Editions: Home, Home Single Language, Pro. `boot.wim` reports 26100.6584; `install.wim` reports 26200.6584.
- Make the USB from Linux with `tools/pc/make_win_installer_usb.sh [--sha256 HASH] ISO /dev/disk/by-id/usb-...`; without arguments it lists USB disks. **This erases the selected disk.**
- Layout, GPT, both partitions Microsoft basic data: 2 GiB FAT32 `WINBOOT` = all ISO files outside `sources/`, plus only `boot.wim` from `sources/`; NTFS `WINFILES` in the remaining space = all ISO files, `install.wim` included. ISO files are not modified; no SAN policy added. Used on a SanDisk 3.2Gen1 stick (~57.3 GiB).
- Why two partitions: the phone boots the FAT32 one; `install.wim` is 6,405,099,325 bytes, over FAT32's 4 GiB file limit.
- **Keep the rest of `sources/` out of `WINBOOT`.** Tried with everything except `install.*` there: Setup opened on “Install driver to show hardware” (OBSERVED, user, G107). INFERRED cause: `setupcore.dll` takes as media the drive holding the same `Sources\SetupHost.exe` it runs, here `C:` (`WINBOOT`), which had no `install.wim`; Setup log not read. No driver was missing.
- The stick that booted was made by hand with this layout; the script reproduces it. **OBSERVED (2026-12-22, loop disk, real ISO):** the script completes, reads both partitions back against the ISO and stops with an error on a corrupted copy. No script-made stick has been written or booted yet.
- **OBSERVED (user, G107 `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd`, 2026-12-22):** with this layout Setup boots to the language screen. In the previous boot (first layout) the Shift+F10 console worked and `diskpart` listed only the stick's two volumes and an empty removable drive, no internal storage. Nothing installed.
- **Limits of this installer on garnet (user report, G107, 2026-12-22):** (1) Setup cannot install: it stops at the Windows 11 TPM and Secure Boot requirement, which this firmware does not meet. The check can be skipped (OBSERVED, user), but the way to do it changes between builds: look up the one for the version you downloaded. (2) Setup also refuses the USB SSD as target because it detects it as a USB disk, so **this installer cannot install Windows on garnet**; it is only useful as a WinPE console. (3) The phone's internal storage (UFS) is not detected for now, so only USB disks can be targets; G107 declares no UFS controller in its DSDT. Keep it that way: [UFS risk analysis](informes/NOUFS_WRITE_RISK.md).
- Not chosen: installing with Setup — refuses USB targets (above). Chosen instead: [write Windows to the SSD from Linux](#windows-on-a-usb-ssd-from-linux).
- Not chosen: raw write with `dd`/Etcher — not tried. Editing `boot.wim` — user wants unmodified ISO files.

### Windows on a USB SSD from Linux

One command writes Windows 11 ARM64 to a USB disk, Windows To Go style. Input: the ISO above, or any ARM64 `.wim`/`.esd`. **It erases the disk**; it shows the disk and asks for `ERASE` first.

```sh
sudo apt install wimtools ntfs-3g gdisk dosfstools libwin-hivex-perl curl
tools/pc/make_wintogo_ssd.sh        # lists USB disks
sudo tools/pc/make_wintogo_ssd.sh Win11_ARM64.iso /dev/disk/by-id/usb-...
```

| Step | What it does |
|---|---|
| Partitions | GPT: ESP FAT32 300 MiB, MSR 16 MiB, NTFS for the rest |
| Windows | `wimlib-imagex apply` onto the unmounted NTFS partition (keeps ACLs and links) |
| Boot files | [BCD-SYS](https://github.com/jpz4085/BCD-SYS) 2.4 (`bcdboot` equivalent, pinned by SHA-256) copies them and makes the BCD |
| BCD values | `testsigning` on (project drivers), recovery off, hypervisor off ([why](informes/WIN_VERSIONS.md)) |
| Windows settings | `PortableOperatingSystem=1`; `SanPolicy=4` (meant to keep internal disks offline; effect on garnet UNKNOWN, no UFS is visible so far); no automatic BitLocker encryption; VBS off; local account at first start: `BypassNRO=1` (continue without network) and `HideOnlineAccountScreens` in `Windows/Panther/unattend.xml` (no Microsoft sign-in page) |

If you do it by hand:

- Always give BCD-SYS `-s <mounted ESP>`. Without it, it adds a boot entry to the firmware of the PC you run it on.
- BCD-SYS names the fallback loader `BOOTX64.efi`; copy `bootmgfw.efi` to `EFI/BOOT/bootaa64.efi` yourself. It does not turn `testsigning` on.
- Its AppImage bundles its own tools: `attr`, `fatattr`, `pev` and `libhivex-bin` are not needed.

**OBSERVED (2026-12-22, 25H2 Pro `26200.6584`):** the complete script ended with `OK` on the USB SSD (Kingston NV3 500 GB in a JMicron `152d:0581` enclosure) in under 2 minutes. Read back read-only afterwards: BCD device GUIDs equal to the GPT ones, `bootaa64.efi`, kernel and loader hashes as in the ISO, settings present. PC boot entries unchanged (checked in an earlier disk-image test). It boots on garnet through OOBE to the desktop, local account created, no project driver installed yet ([first boot](#first-boot-of-the-ssd); OBSERVED, user). With no network connected, "I don't have internet" was offered and used (the `BypassNRO` route, INFERRED). **UNKNOWN:** first start with network (`HideOnlineAccountScreens`). Method suggested by a contributor.

- Not chosen: hand-made BCD — BCD-SYS already does it.

### First boot of the SSD

**OBSERVED (user, G107, 2026-12-22, 25H2 Pro `26200.6584`):** SSD plugged straight into the phone (USB-C to USB-C, no hub) at boot: detected by UEFI, "Getting ready" passed in 8-9 min, OOBE reached in 20-25 min, one automatic restart; OOBE done with keyboard and mouse on the powered hub, no network, "I don't have internet", local account created, desktop reached; no errors reported, no project driver installed yet. Desktop checks: Disk Management shows only the SSD (no UFS), 8 processors, test mode on. **UNKNOWN:** the other BCD values and the problem device list.

The SSD can boot without a hub, but OOBE needs a keyboard or mouse, so the hub is needed by then. Swap only while Windows is off.

Before: the script must have ended with `OK: Windows is on ...`. Connect only the SSD, a USB keyboard and a USB mouse to the powered hub. Disconnect every other Windows disk (the 23H2 stick, the installer stick), so there is one boot candidate, and leave the hub's network cable out.

1. Boot the image listed in [status](STATUS.md) as public recipe with `fastboot boot`, then connect the hub. Touch does not work until its driver is installed.
2. Windows restarts by itself during "Getting ready" (once in the boot above). Each restart returns the phone to Android: go to fastboot and repeat the same `fastboot boot`.
3. At first start choose the option to continue without internet and create a local account. If only a Microsoft account is offered, stop and note the exact screen.
4. On the desktop, before connecting the network or installing drivers, run these read-only checks in an elevated PowerShell:

   ```powershell
   [Environment]::OSVersion.Version; (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
   Get-Disk | Format-Table Number,FriendlyName,BusType,Size,OperationalStatus
   bcdedit /enum '{current}'
   Get-CimInstance Win32_PnPEntity | Where-Object ConfigManagerErrorCode -ne 0 | Format-Table Name,PNPDeviceID,ConfigManagerErrorCode
   ```

   | Check | Expected |
   |---|---|
   | Version / processors | build 26200 / 8 |
   | Disks | only the USB SSD. If internal storage (UFS) appears, do not bring it online, initialise or format it |
   | BCD | `testsigning Yes`, `recoveryenabled No`, `hypervisorlaunchtype Off` |
   | Problem devices | some, until the project drivers are installed |

5. Optional, before connecting any network: apply the [Windows settings](#windows-settings).
6. Then SSH ([section 6](#6-pc--windows-link)) and drivers ([section 4](#4-test-signed-driver-install), [driver kit](DRIVER_KIT.md)). They were only validated on 23H2.

If it fails: note the last visible line or the stop code. To go back, disconnect the SSD and boot the previous Windows disk with the same image.

### Windows settings

Optional. Stops background disk and network work on the USB system disk: Windows Update, driver downloads, Store and Edge updates, SysMain, hibernation, USB selective suspend and, if you choose, Defender. **Security cost:** no automatic security updates; with Defender off, no antivirus either.

1. On the PC, copy the three files to any USB data stick (FAT32 or exFAT), all in the same folder:

   ```sh
   cp tools/win/GARNET.cmd tools/win/first_run.ps1 tools/win/garnet_settings.ps1 /path/to/usb-stick/
   ```

2. On the phone, with no network, plug the stick into the hub (do not touch the Windows disk) and double-click `GARNET.cmd`. Accept the administrator prompt, choose whether to turn Defender off and follow the window: for Defender it asks you to turn Tamper Protection off by hand.
3. At `RUN 1 FINISHED`, restart Windows and repeat the same `fastboot boot`. At `SOMETHING FAILED`, do not restart; read `results\apply.txt`.
4. Open `GARNET.cmd` again: it sees the restart and only checks. At `RUN 2 FINISHED`, compare the `Now` and `Wanted` columns.

The stick keeps the logs in `results\`: `before.txt`, `apply.txt`, `after.txt` and `problem_devices.csv` (devices without a working driver).

To undo, in an elevated PowerShell in the stick's folder: `powershell -ExecutionPolicy Bypass -File garnet_settings.ps1 -Rollback`, then restart. It restores the state saved in `C:\garnet\settings_backup.xml` by the first run.

Status: tested against a simulated Windows only; on a real 25H2 **UNKNOWN**.

## 4. Test-signed driver install

Build and test-signing setup: [miniPEP installation](../drivers/minipep/INSTALL.md); certificate/PFX rules: [driver kit signing](DRIVER_KIT.md#signing). Touch-specific installation: [touch installation](../drivers/ft3683touch/INSTALL.md). Always `Write-VolumeCache C` after staging: a BSOD can lose unflushed USB writes.

## 5. Peripherals

Short steps; details in the linked owner.

- **GPIO/SPMI/PMIC/PMIC GPIO/GPI:** ACPI `GIO0`/`QCOM0A0C`, `QCOM0C0B`, `QCOM0A2B`, `PM01`/`QCOM0A2D`, `QGP1`/`QCOM0A88` → Windows `qcgpio7280`, `qcspmi8380`, `qcpmic7280`, `qcpmicgpio7280`, `qcgpi7280`. Working.
- **SPI (touch bus):** `SP12`/`QCOM0C0E` → `qcspi8380`, needs `SpiSerialBus` V1 and `drivers/minipep` (KMDF PEP plugin `PEP0`/`GRNT0001`, BSRC QI, 19.2 MHz). Install: `drivers/minipep/INSTALL.md`.
- **Touch (FT3683G):** `TCH0`/`FTTS3683` (SpiSerialBus V1) + `drivers/ft3683touch` 1.0.16.2. Install/live swap: `drivers/ft3683touch/INSTALL.md`. Do not install over a running device; swap from a SYSTEM task.
- **Buttons/Vol+:** power/vol− via `PM01` PON pins. Vol+ (PM6450 GPIO1, pin `0xC1`) needs the patched `qcpmic7280`: `drivers/qcpmic-patch/README.md`.
- **Battery (ADSP path):** UEFI ADSP PIL (`FULL_ADSP` from `modem_a`) + IPCC/GLINK/PMIC GLINK. Firmware: `docs/informes/ADSP_LOAD_PLAN.md`; Windows chain/registry/rollback: `docs/informes/WIN_BATTERY.md`; patched qcipcc `drivers/qcipcc-patch/README.md`; PMIC `drivers/qcpmic-patch/README.md`. GLINK is the kit's `qcglink7280` package, installed by `tools/win/install-drivers.ps1` ([driver kit](DRIVER_KIT.md)). Do not enable qcsubsys/qcpil (restarts the UEFI-loaded ADSP; qcpil package deleted 2026-12-08).
- **BT:** package `drivers/qcbt7180_garnet/README.md`; hardware `docs/informes/BT_HW_FACTS.md`.
- **Wi-Fi:** use an image built from [`uefi/`](../uefi/README.md) (WPSS/SMMU/DSDT recipe), qcGLINK SMP2P configuration, qcsubsys .4408, PDSR and `GarnetAmssStats` as specified in `docs/informes/WIFI_WCN399X_PLAN.md`. Build and install `qcwlan7180` and `amssstats` with the [driver kit](DRIVER_KIT.md). Package includes the garnet `bdwlan.bin`; G79 ETL confirms DriverStore read, no separate BDF copy. Set `GARNET_WLAN_MAC` privately before building; the kit installer writes it where the driver reads it, effective next boot (`docs/informes/MAC_AUTOSOURCE.md`). Do not reuse another device's address.

## 6. PC ↔ Windows link

PC: `sudo python3 -I tools/pc/bt_nap.py --dial <GARNET_BT_MAC> --dial-minutes 0` (dials the phone PANU, NAP `<BT_BRIDGE_CIDR>` on `br-bt`, `--dial-minutes 0` = keep dialing; allow bridge traffic, e.g. `ufw allow in on br-bt`). Windows: pair the PC in Settings → Bluetooth; do not rely on "Connect using → Access point" (returns `hr=0x80070057`). Install OpenSSH Server ARM64, run `tools/win/ssh_setup.ps1` (key-only auth, `-PubKeyFile` = your PC's SSH public key), then `ssh garnet` (`<WIN_BT_IP>`). Once Wi-Fi works, add a second `~/.ssh/config` host `garnet-wifi` (`<WIN_WIFI_IP>`, same user and key); scripts use either alias. Remote shell is PowerShell (quote `'{current}'`). ESP32 fallback: `ssh garnet-esp`, `docs/informes/ESP32C3_SSH_TUNNEL.md`.

## 7. Crashdump capture

Capture only to answer a specific question; follow the [capture procedure](informes/INFORME_RECOLECCION_LOGS.md).

## 8. Known issues

- `_LPI` (CPU C3 idle) withdrawn: watchdog after ~10–24 min idle (G13/G14).
- 2 GB RAM "hardware reserved": cause not investigated.
- BT 3.2 Mbaud blocked (51.2 MHz clock absent); Wi-Fi works (MAC source confirmed 2026-12-09) (`docs/informes/WIFI_WCN399X_PLAN.md`); GPU in progress: first compute job from Windows on a DIAG image, no acceleration yet (`docs/informes/GPU.md`); audio parked.
- Phone USB-C is USB 2.0 only; non-ADSP images get no VBUS from the phone.
- Live touch driver replacement can crash the stack (0xCA / DRIVER_POWER_STATE_FAILURE): `drivers/ft3683touch/INSTALL.md`.
- Windows RTC lags real time: test certs need an old `NotBefore`.
- Optional performance tweaks (not required by garnet): pausing Windows Update by policy, partly disabling Defender (signature updates INFERRED to cause UI lag, sshd stalls and slow shutdowns) and disabling SysMain improved responsiveness on 23H2.

## 9. Sources

`docs/STATUS.md` · `the per-boot image history` · `the minimal recipe history` · `docs/INDEX.md` · `AGENTS.md`.
