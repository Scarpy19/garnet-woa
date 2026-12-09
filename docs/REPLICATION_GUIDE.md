# Replication guide — Windows 11 23H2 ARM64 on `garnet` from USB

Goal reached 2026-11-26: Windows 11 23H2 ARM64 (22631.2715) desktop on a Xiaomi Redmi Note 13 Pro 5G (`garnet`, SM7435-AB), booted from an external USB drive via a Mu-Silicium v4.1 image loaded in RAM with `fastboot boot`. Phase 2 = peripherals + publication. Current state/next step: `docs/STATUS.md`; per-boot log is maintainer-only/private. Evidence tags: PROVEN (isolated), BUNDLED (with other changes), CARRIED (never isolated).

## 0. Prerequisites and safety

| Item | Used |
|---|---|
| Phone | `garnet`, SM7435-AB, unlocked bootloader, `fastboot` |
| USB drive | SanDisk 3.2Gen1 Ultra Flair `0781:5591`, ~57.3 GiB |
| Dock | powered hub + PD; phone USB-C is USB 2.0 only (no DP Alt Mode/USB3); no VBUS from phone on non-ADSP images (G59+ADSP can use an unpowered hub) |
| Peripherals | USB mouse + on-screen keyboard for OOBE |
| PC | Linux with `fastboot`/`adb`, git, LLVM/clang 21, `aarch64-linux-gnu-objdump`, `llvm-objcopy`, Python; separate Windows PC + Rufus to write the USB |

Safety (non-negotiable; full rules: `AGENTS.md` "Hard prohibitions"):
- **UFS:** stock-like writes only: stock Qualcomm `UFSDxe`, LOGFS UEFI logs and EBS device-mode callback permitted; never write Android partitions, GPT, RPMB, NV/persistent vars; `PcdEmuVariableNvModeEnable=TRUE`, no Qualcomm VariableDxe; no flashing, EDL/Firehose/QFIL, `rawprogram`, `erase*`. Firmware runs from RAM only. `docs/informes/NOUFS_WRITE_RISK.md`.
- **Dumps:** never reset while a dump is pending; use the audited `qdl` (reset call removed, `e0474abc…`); re-enumerate USB instead of rebooting. New `0700` dir per capture, never uploaded.
- **Windows USB:** modify only from the running Windows (drivers/registry/bcdedit), no offline DISM, no restore points (reinstall if broken), version fixed 23H2.
- **One variable per image:** analyse the previous boot/dump before the next build.

## 1. Build

Tree `sources/Mu-Silicium-v4.1` (Mu-Silicium v4.1); isolated env `.venv-build/bin/python` (Python 3.14, `python-registry`, GitPython, antlr4). `Silicium-ACPI/Platforms/Xiaomi/garnet/` is untracked in its submodule: copy the directory, `git checkout` of the submodule commit will not restore it. Do not pass `-c` (clean) or `-u` (update) to the build script.

```sh
cd sources/Mu-Silicium-v4.1
(cd BootShim && clang --target=aarch64-linux-gnu -c BootShim.S -o BootShim.elf \
  -DREQUIRES_KERNEL_HEADER=1 -DFD_BASE=0xa7100000 -DFD_SIZE=0x300000 && \
  llvm-objcopy -O binary BootShim.elf BootShim.bin)
export CLANGPDB_AARCH64_PREFIX=aarch64-linux-gnu-
.venv-build/bin/python build_uefi.py -d garnet -r DEBUG -m 0
cp Mu-garnet.img Mu-garnet-gNN.img && sha256sum Mu-garnet-gNN.img
```

`build_uefi.py` re-applies upstream `Mu_Basecore` patches (`Resources/MuPatches/*`), not part of this recipe's diff. Recipe diffs/evidence: `the minimal recipe history`, `the per-boot image history`.

## 2. Images and boot

| Image | SHA-256 | Role |
|---|---|---|
| `Mu-garnet-g8b.img` | `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23` | minimal recipe: desktop, 8 cores, USB/Ethernet, no touch, no ADSP |
| `Mu-garnet-g48.img` | `d54d3751…` | recipe without ADSP (fallback): KEP + BTN1 `0xC1`; touch/power/buttons/BT |
| `Mu-garnet-g59.img` | `27f02bc5…` | clean phase-2 recipe: ADSP + battery; unpowered hub OK |
| `Mu-garnet-g65.img` | `67a1651d…` | current BT recipe (G64 + BT summary) |
| `Mu-garnet-g66.img` | `9819ac32…` | Wi-Fi step 1 (G65 + FULL_WPSS PIL); Wi-Fi base. Deleted 2026-12-08; rebuild from `.g66` sources in `the private UEFI source history` |
| `Mu-garnet-g80.img` | `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9` | **current recipe image** (BT + Wi-Fi, clean): FULL_WPSS PIL from `modem_a`, WLAN DSDT resources, SMMU SIDs 0x4c0/0x4c1; sources `.g80.*` |
| `Mu-garnet-g79.img` | `a145c1c2…` | first automatic Wi-Fi image (G80 + deferred-route leftovers). Deleted 2026-12-09; rebuild from `.g79` sources |

Full hashes and image state: `docs/STATUS.md`.

```sh
fastboot devices
fastboot boot sources/Mu-Silicium-v4.1/Mu-garnet-g59.img
```

`fastboot boot` does not persist: after every Windows reboot the phone returns to Android and the command must be repeated. Connect the USB drive to the dock **before** booting. Expected first boot: fastboot → UEFI DEBUG lines → Windows logo/spinner → "Getting ready" (several automatic restarts, repeat `fastboot boot`) → OOBE (mouse + on-screen keyboard) → desktop, 8 cores, 8 GB RAM (2 GB "hardware reserved"). For every compiled image report the SHA-256, the exact `fastboot boot` line and the DEBUG lines to transcribe (prefix, expected value, meaning) before any photo.

Unpowered hub (G59/ADSP only): boot G59 with the PC cable, swap to the unpowered hub at the boot menu, wait ~10 s → USB Storage; never unplug the hub while Windows runs (change PD chargers with Windows off; unplug can BSOD 0x7B). Details: `docs/archive/informes/VBUS_OTG.md`.

## 3. Windows USB

### Image source

- Windows 11 23H2 ARM64, build 22631.2715, CLIENT ESD, English (UK, `en-gb`), Professional edition installed. ESD SHA-1 `ba1791a1d488b2b53e8d8c7737399f6b1f82da86` (verify before converting).
- Source: official Microsoft ESD listed at [WoR Project ESD Image Downloader](https://worproject.com/esd). Converted to ISO with [abbodi1406's ESD>ISO converter](https://github.com/abbodi1406/BatUtil/tree/master/esd-decrypter-wimlib): place the ESD beside `decrypt.cmd` and run it, following [MAS Windows ARM64 download instructions](https://massgrave.dev/windows_arm_links.html).
- We do not host or redistribute Windows ISO/ESD files; Microsoft licensing applies.
- 24H2 was briefly tried but not fully tested. 23H2 was selected on community recommendation. **UNKNOWN:** whether 24H2 works.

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

For a from-scratch USB, connect a USB mouse and keyboard through the dock and repeat `fastboot boot` through each automatic "Getting ready" restart. After first desktop, optional settings used on garnet: `tools/win/garnet_settings_20261128.md` (`AutoReboot=0`, `chkntfs /x C:`, hibernate off, WU pinned to 23H2, driver search off; rollback `tools/win/revert_garnet_settings.ps1`).

## 4. Test-signed driver install

Drivers are KMDF, built with `drivers/<name>/build.sh` (clang-cl + lld-link + WDK NuGet, `tools/kmdf_toolchain/`) and test-signed with your own certificate (maintainer uses `CN=GARNET TEST SIGNING 2020`, back-dated 2020–2040 because the device RTC lags real time; never published). Create one as in `drivers/minipep/INSTALL.md`. Test-signing is ON, Secure Boot off. Full step-by-step: `drivers/minipep/INSTALL.md` (imports the cert) and `drivers/ft3683touch/INSTALL.md` (reuses it, do not re-import).

```powershell
# once per device, then reboot:
bcdedit /set testsigning on
Import-Certificate -FilePath .\<your-test-cert>.cer -CertStoreLocation Cert:\LocalMachine\Root
Import-Certificate -FilePath .\<your-test-cert>.cer -CertStoreLocation Cert:\LocalMachine\TrustedPublisher
Import-PfxCertificate -FilePath .\<your-test-cert>.pfx -CertStoreLocation Cert:\LocalMachine\My -Password (Read-Host -AsSecureString 'PFX password')
# per driver, staging folder with <name>.inf/.sys only:
$cert = Get-ChildItem Cert:\LocalMachine\My | ? Subject -eq 'CN=GARNET TEST SIGNING 2020' | select -First 1
New-FileCatalog -Path . -CatalogFilePath .\<name>.cat -CatalogVersion 2.0
Set-AuthenticodeSignature -FilePath .\<name>.cat -Certificate $cert -HashAlgorithm SHA256
pnputil /add-driver .\<name>.inf /install
```

`New-FileCatalog` makes a generic SHA-2 catalog, not an `Inf2Cat` package catalog; if `pnputil` rejects it, stop and reassess. Always `Write-VolumeCache C` after staging (a BSOD loses unflushed USB writes).

## 5. Peripherals

Short steps; details in the linked owner.

- **GPIO/SPMI/PMIC/PMIC GPIO/GPI:** ACPI `GIO0`/`QCOM0A0C`, `QCOM0C0B`, `QCOM0A2B`, `PM01`/`QCOM0A2D`, `QGP1`/`QCOM0A88` → Windows `qcgpio7280`, `qcspmi8380`, `qcpmic7280`, `qcpmicgpio7280`, `qcgpi7280`. Working.
- **SPI (touch bus):** `SP12`/`QCOM0C0E` → `qcspi8380`, needs `SpiSerialBus` V1 and `drivers/minipep` (KMDF PEP plugin `PEP0`/`GRNT0001`, BSRC QI, 19.2 MHz). Install: `drivers/minipep/INSTALL.md`.
- **Touch (FT3683G):** `TCH0`/`FTTS3683` (SpiSerialBus V1) + `drivers/ft3683touch` 1.0.16.2. Install/live swap: `drivers/ft3683touch/INSTALL.md`; design/history `docs/archive/informes/TOUCH_FT3683.md`; bus `docs/archive/informes/TOUCH_SPI_BUS.md`. Do not install over a running device; swap from a SYSTEM task.
- **Buttons/Vol+:** power/vol− via `PM01` PON pins. Vol+ (PM6450 GPIO1, pin `0xC1`) needs the patched `qcpmic7280`: `drivers/qcpmic-patch/README.md` (rationale `docs/archive/informes/QCPMIC_PATCH.md`).
- **Battery (ADSP path):** UEFI ADSP PIL (`FULL_ADSP` from `modem_a`) + IPCC/GLINK/PMIC GLINK. Firmware: `docs/informes/ADSP_LOAD_PLAN.md`; Windows chain/registry/rollback: `docs/informes/WIN_BATTERY.md`; patched qcipcc `drivers/qcipcc-patch/README.md`; PMIC `drivers/qcpmic-patch/README.md`. After installing the chain run `tools/win/Set-GarnetGlinkBootFix.ps1 -Install` (qcGLINK boot-order race fix). Do not enable qcsubsys/qcpil (restarts the UEFI-loaded ADSP; qcpil package deleted 2026-12-08).
- **BT:** package `drivers/qcbt7180_garnet/README.md`; design/evidence `docs/archive/informes/BT_WIN_DESIGN.md`.
- **Wi-Fi:** use G80 (`.g80.*` sources) and its WPSS/SMMU/DSDT recipe, qcGLINK SMP2P configuration, qcsubsys .4408, PDSR and `GarnetAmssStats` as specified in `docs/informes/WIFI_WCN399X_PLAN.md`. Generate .4406 from the original `drivers/qcwlan7180-garnet/qcwlan7180.sys` using `tools/pc/patch_qcwlan7180_trwait.py` and its required original SHA-256; output is unsigned. Sign SYS/catalog on running Windows and install the .4406 INF using `tools/win/install_qcwlan_4406.ps1` (see script for prerequisites and rollback). Package includes the garnet `bdwlan.bin`; G79 ETL confirms DriverStore read, no separate BDF copy. Provision the device's own MAC privately to `C:\Windows\ServiceState\qcwlan\Data\macaddress.txt` with `tools/win/Set-GarnetMacs.ps1` after qcwlan is installed (the driver creates a generic file there on first start); takes effect next boot (source confirmed 2026-12-09, `docs/informes/MAC_AUTOSOURCE.md`). Do not reuse another device's address.

## 6. PC ↔ Windows link

PC: `sudo python3 -I tools/pc/bt_nap.py --dial <GARNET_BT_MAC> --dial-minutes 0` (dials the phone PANU, NAP `<BT_BRIDGE_CIDR>` on `br-bt`, `--dial-minutes 0` = keep dialing; allow bridge traffic, e.g. `ufw allow in on br-bt`). Windows: pair the PC in Settings → Bluetooth; do not rely on "Connect using → Access point" (returns `hr=0x80070057`). Install OpenSSH Server ARM64, run `tools/win/ssh_setup.ps1` (key-only auth, `-PubKeyFile` = your PC's SSH public key), then `ssh garnet` (`<WIN_BT_IP>`). Remote shell is PowerShell (quote `'{current}'`). ESP32 fallback: `ssh garnet-esp`, `docs/informes/ESP32C3_SSH_TUNNEL.md`.

## 7. Crashdump capture (summary)

Full procedure: `docs/informes/INFORME_RECOLECCION_LOGS.md`. Capture only to answer a specific question. Confirm crashdump `05c6:900e`, `fastboot devices`/`adb devices` empty, ~8.1 GB free, then:

```sh
umask 077; cd dumps; mkdir -m 700 ramdump_<tag>_<hash8>_<ts>; cd ramdump_<tag>_<hash8>_<ts>
../../sources/qdl/build/qdl ramdump -o . > capture.log 2>&1
python3 ../../.opencode/skills/garnet-dump-extract/scripts/dump_scan.py validate --dir . --hash --out 20
```

Every announced region dumped or skipped per filter, no `.partial`, device still `05c6:900e` with the same serial. `RST_STAT=0x03` = watchdog, `0x42` = forced dump. Analyze before any new build; bound every scan (`--start/--end/--out`).

## 8. Known issues

- `_LPI` (CPU C3 idle) withdrawn: watchdog after ~10–24 min idle (G13/G14).
- 2 GB RAM "hardware reserved": cause not investigated.
- BT 3.2 Mbaud blocked (51.2 MHz clock absent); Wi-Fi works (MAC source confirmed 2026-12-09) (`docs/informes/WIFI_WCN399X_PLAN.md`); GPU next (`docs/informes/GPU.md`); audio parked.
- Phone USB-C is USB 2.0 only; non-ADSP images get no VBUS from the phone.
- Live touch driver replacement can crash the stack (0xCA / DRIVER_POWER_STATE_FAILURE): `drivers/ft3683touch/INSTALL.md`.
- Windows RTC lags real time: test certs need an old `NotBefore`.
- Optional performance tweaks (not required by garnet): pausing Windows Update by policy, partly disabling Defender (signature updates INFERRED to cause UI lag, sshd stalls and slow shutdowns) and disabling SysMain improved responsiveness on 23H2.

## 9. Sources

`docs/STATUS.md` · `the per-boot image history` · `the minimal recipe history` · `docs/INDEX.md` · `AGENTS.md`.
