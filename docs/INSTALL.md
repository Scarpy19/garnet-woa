# Run Windows 11 from a USB SSD on the Redmi Note 13 Pro 5G

Windows lives on the external drive. Each time you want Windows, a Linux PC
sends a small boot image to the phone's memory. Android stays on the phone.

**Which version?** Use Windows 11 **25H2 ARM64 Pro**. Touch, buttons, battery,
Bluetooth and Wi-Fi work on it with the steps below, tested on one phone.
23H2 works too, but this driver installer was not tested on it.

## What you need

- Xiaomi Redmi Note 13 Pro 5G (`garnet`) with an **already unlocked bootloader**.
  Stop if it is locked. Unlocking can erase the phone.
  Root is not needed.
- Android as it came from Xiaomi, or a custom ROM. The test phone runs a
  **custom ROM**, so the step that reads the phone (section 1, step 4) may
  behave differently on yours. If it fails, see [Common problems](#common-problems).
- A 64-bit Intel or AMD Linux PC with internet, administrator access and a
  USB data cable. Commands below use Debian or Ubuntu and Bash.
- A spare USB SSD (at least 60 GB), powered USB-C hub, USB keyboard and mouse.
  Touch won't work during setup. Use a separate FAT32 or exFAT USB stick for files.
- A licensed Windows 11 **ARM64** image containing **Windows 11 Pro**.
  Microsoft offers the ISO on its [Windows 11 Arm64 page](https://www.microsoft.com/software-download/windows11arm64);
  it may be newer than the tested build. [Exact images and sources](REPLICATION_GUIDE.md#image-source).

**Back up the phone and SSD first.** This is experimental. The SSD will be
erased. Use `fastboot boot` only. **Never flash the phone.** Windows test
mode allows experimental drivers and reduces security. Never bring the phone's
internal storage online, initialise it or format it.

## 1. Build the boot image on Linux

This makes the file that starts Windows. Keep the same terminal open.
Run each block in order. Stop if a command fails.

1. Install the tools:

   ```bash
   sudo apt update
   sudo apt install git fastboot python3 python3-venv python3-pip python3-git \
     build-essential mono-devel uuid-dev nasm gcc-aarch64-linux-gnu \
     binutils-aarch64-linux-gnu clang llvm lld gettext locales gnupg \
     ca-certificates acpica-tools adb cabextract p7zip-full unzip curl wimtools ntfs-3g gdisk dosfstools libwin-hivex-perl
   iasl -v
   ```

   Look for compiler version `20251212`. If it differs, see [Common problems](#common-problems).

2. Download the project and prepare the boot files (several GB):

   ```bash
   git clone https://github.com/Scarpy19/garnet-woa.git "$HOME/garnet-woa"
   cd "$HOME/garnet-woa"
   ./uefi/setup.sh "$HOME/garnet-boot"
   ```

   Look for `DSDT.usb5.aml: OK` and no errors.

3. Build the image:

   ```bash
   python3 -m venv "$HOME/garnet-venv"
   "$HOME/garnet-venv/bin/pip" install -r "$HOME/garnet-boot/pip-requirements.txt"
   UEFI_PYTHON="$HOME/garnet-venv/bin/python" ./uefi/build.sh "$HOME/garnet-boot"
   ls -lh "$HOME/garnet-boot/Mu-garnet.img"
   ```

   The last line should list `Mu-garnet.img` with a nonzero size.

4. Start the phone in **Android**, turn on **USB debugging** and connect it to
   the PC. Then build the drivers:

   ```bash
   tools/pc/make_driver_folder.sh "$HOME/garnet-usb"
   ```

   Accept the USB debugging prompt on the phone. The script only reads its
   Wi-Fi and Bluetooth addresses and model, and downloads the matching
   Wi-Fi file from Xiaomi's official ROM.
   Look for `OK: 21 driver packages`.
5. Copy the `garnet-usb` folder to the separate USB stick and eject it.
   **Don't share this folder.** It holds your phone's addresses.

## 2. Write Windows to the SSD

Linux puts Windows directly on the drive. The normal Windows installer refuses USB targets.

1. Save the Windows ISO as `Win11.iso` in your Linux home folder.
2. Disconnect other USB drives from the PC.
3. Plug in the SSD. If Linux opens it, **unmount** its volumes in the Disks app. Leave it plugged in.
4. List the available drives:

   ```bash
   tools/pc/make_wintogo_ssd.sh
   ```

   A `Usage:` line is normal. Find the SSD by size and label.

5. Paste the following block. At the prompt paste **only** the SSD path
   starting with `/dev/disk/by-id/usb-`.

   ```bash
   read -r -p "SSD path: " ssd && sudo tools/pc/make_wintogo_ssd.sh "$HOME/Win11.iso" "$ssd"
   ```

6. Check the displayed model, size and Windows edition. **This erases the entire selected disk.**
   If unsure, press **Ctrl+C**. Otherwise type `ERASE` and press Enter.
7. Wait for `OK: Windows is on ... Safe to unplug.` before moving the SSD to the hub.

## 3. Start Windows

Connect **only one Windows disk** to the powered hub. Leave Ethernet unplugged.
**Never disconnect the SSD, hub or hub power while Windows is running.**

1. Plug the keyboard and mouse into the hub. Leave the hub separate from the phone for now.
2. Turn the phone off.
3. Hold **Volume Down + Power** until you see **FASTBOOT**.
4. Connect the phone directly to the Linux PC with the data cable.
5. Check the connection:

   ```bash
   fastboot devices
   ```

   Continue only if one device appears with `fastboot` beside it.

6. Send the image to memory:

   ```bash
   fastboot boot "$HOME/garnet-boot/Mu-garnet.img"
   ```

7. Once the command finishes successfully and the boot menu appears,
   replace the PC cable with the powered hub.
8. Wait about 10 seconds, then choose **USB Storage**. Look for the Windows logo and **Getting ready**.
9. **At every restart**, including automatic ones, repeat steps 2–8.
   The phone can return to Android because the boot image disappears on restart.
   Allow about 20–25 minutes for the first setup screens.
10. Choose **I don't have internet** when asked to connect.
11. Follow the prompts to create a local account. You should reach the desktop.

## 4. Check the desktop

Before going online or adding drivers, check what Windows can see.

1. Right-click **Start → Terminal (Admin)** and accept the prompt. Use a PowerShell tab.
2. Run:

   ```powershell
   [Environment]::OSVersion.Version
   (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
   Get-Disk | Format-Table Number,FriendlyName,BusType,Size,OperationalStatus
   bcdedit /enum '{current}'
   Get-CimInstance Win32_PnPEntity | Where-Object ConfigManagerErrorCode -ne 0 | Format-Table Name,PNPDeviceID,ConfigManagerErrorCode
   ```

3. Check for build `26200` (25H2) or `22631` (23H2), **8** processors and
   **only the USB SSD**. If internal storage appears, cancel any prompts and
   stop. Never initialise or format it.
4. Look for `testsigning Yes`, `recoveryenabled No` and `hypervisorlaunchtype Off`
   on the Linux-made drive. Stop before installing drivers if they differ.
   Devices with missing drivers are expected.

## 5. Optional Windows settings

Skip this section to keep automatic updates. These settings reduce background
disk activity but **disable automatic security updates**. Keep Defender on
to retain antivirus protection. The public launcher has only been tested in
simulation; the phone test used an earlier launcher. On 25H2 the long update
pause was lost once online; automatic updates stayed off.

1. Plug the USB stick into the hub. Leave the SSD connected.
2. While offline, open `garnet-usb` on the stick, double-click `GARNET.cmd`
   and approve the administrator prompt.
3. Press Enter at **Turn Defender off too?** to keep it on.
4. At `RUN 1 FINISHED`, restart Windows and [boot again](#3-start-windows).
   At `SOMETHING FAILED`, **do not restart**. Read `results\apply.txt` on the stick.
5. Open `GARNET.cmd` again. At `RUN 2 FINISHED`, compare **Now** with **Wanted**.
   Ignore the Defender rows if you kept Defender on. The stick keeps the reports in `results\`.

## 6. Install the drivers

Do this offline, with the USB stick in the hub.

1. Open `garnet-usb` on the stick, double-click `DRIVERS.cmd` and approve the
   administrator prompt. It creates a signing certificate on the phone and
   installs every driver. Don't unplug anything.
2. At `INSTALLED`, press Enter, restart Windows and [boot again](#3-start-windows).
   At `SOMETHING FAILED`, **do not restart**. Read `results\drivers.txt` on the stick.
3. Open `DRIVERS.cmd` again. It checks every driver. Look for `ALL DRIVERS INSTALLED`.
   If it asks for one more restart to set the Wi-Fi address, do it and open it again.

If Windows crashes or a driver fails, [install one group at a time](DRIVER_KIT.md#find-a-bad-driver).

## 7. Check the hardware after driver installation

1. Tap Start and scroll with a finger.
2. Press both volume buttons and watch the volume indicator change.
3. Briefly press Power to turn the screen off and again to wake it.
4. Check the battery percentage and charging status in the taskbar.
5. Pair a Bluetooth device and try it.
6. Join a Wi-Fi network and open a web page.

## How to go back

- **Android:** choose **Start → Power → Shut down**. Once Windows is off,
  disconnect the hub and turn the phone on normally.
- **Previous Windows drive:** with Windows off, swap drives and [boot again](#3-start-windows).
- **Remove the drivers:** open `REMOVE_DRIVERS.cmd` on the stick and type `y`. Restart,
  [boot again](#3-start-windows) and open it once more. Look for `ALL DRIVERS REMOVED`.
  Use a USB mouse and keyboard.
- **Undo optional settings:** in an administrator PowerShell window, change
  to the stick's folder and run the command below, then restart.
  This restores the saved settings only. Rollback is untested on the phone.

  ```powershell
  powershell -ExecutionPolicy Bypass -File .\garnet_settings.ps1 -Rollback
  ```

## Common problems

- **Wrong `iasl` version:** Linux distributions ship different versions.
  Use `acpica-tools` with `iasl` version `20251212`. Never bypass a failed file check.
- **`destination exists`:** setup needs a new `garnet-boot` folder.
  Rename the previous folder before retrying.
- **`cannot read the Wi-Fi address`:** turn Wi-Fi and Bluetooth on in Android, then run the script again.
- **`this phone is '...', not garnet`, or the phone's data still can't be read:** your ROM
  hides it or names it differently. [Write the three files by hand](DRIVER_KIT.md#phone-data).
- **`Android's log no longer shows the Wi-Fi file`:** restart the phone, unlock it, wait a minute and try again.
- **`driver build failed`:** the script shows the last lines and the path of the full log.
- **No fastboot device:** check the FASTBOOT screen and use a data cable directly to the PC.
- **No Windows logo:** check hub power and that the SSD is the only Windows disk.
  Select **USB Storage** after the hub has had time to start.
- **Only Microsoft sign-in offered:** stop and record the exact screen.
- **Freeze or blue screen:** record the last line or stop code. Leave the drive connected.
