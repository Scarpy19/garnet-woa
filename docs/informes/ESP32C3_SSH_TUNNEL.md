# ESP32-C3 SSH tunnel — owner (2026-12-07)

Purpose: non-Bluetooth management link for garnet Windows — now the fallback, since native BT PAN/SSH is the primary link (`ssh garnet`, <WIN_BT_IP>).

G63 update (2026-12-07): native BT PAN/SSH works at 3 Mbaud (recipe README); ESP32 = fallback (`ssh garnet-esp`), especially for BT restarts.

Path: `PC ssh → Wi-Fi → ESP32-C3 (<WIN_ESP_IP>:22) → USB-Serial-JTAG (CDC, VID_303A&PID_1001) → Windows bridge → 127.0.0.1:22 (sshd)`.

## State (OBSERVED, 2026-12-07)
- Earlier pre-replug state: COM3 bridge repeatedly logged `st3 link0` then serial semaphore timeout/restart. Replug + DTR/RTS fix results below.
- After user replug and Windows bridge DTR/RTS fix, COM3 re-enumerated and bridge reached `st3 link1`. Initial SSH KEX failure tracked to two Windows-bridge races: Send held `wl` while waiting for credit, blocking ACK processing on the same lock; stale channel Pump could send `C` after channel ID reuse. Fixed by waiting outside `wl` and sending `C` only if that Pump still owns the channel. `ssh -vvv garnet-esp "echo KEX_PROBE"` then completed; confirms KEX and command.
- Acceptance observed: 1 MiB scp PC→phone and phone→PC; SHA-256 `94294eb6dc05e7b11b7442fb8b55e35e67ff8da7b149b8501ff0d68cda84aba0` matched all copies. Two simultaneous SSH commands both succeeded. Stop/start task resilience succeeded: task stopped (no bridge PID remained), restarted to `st3 link1`; link-back SSH validation completed. No semaphore timeout observed after replug.
- Installer invocation from its installed directory exposed a same-file Copy-Item error; fixed by skipping copy when source and destination resolve identically.
- Previous PC-side acceptance below remains separate evidence; no phone reboot performed.
- `GarnetEspSshBridge` task disabled 2026-12-10; emergency re-enable: `Enable-ScheduledTask -TaskName GarnetEspSshBridge` (needs a working remote link or local console). OBSERVED `Settings.Enabled=False`; current invocation still reports `Running` and was not stopped.
- Board: ESP32-C3 QFN32 rev0.4, 4 MB, OLED SSD1306 I2C SDA=GPIO10 SCL=GPIO0 @0x3C; OK button = GPIO9 = BOOT. Never drive GPIO9/18/19. LEDs/buzzer pins unknown, ignored (user OK).
- Firmware `tools/esp32c3/sshbridge/` flashed; Wi-Fi creds stored in NVS `net` (via secret card; never erase flash). OLED shows Wi-Fi, IP:22, RSSI, Win link, sessions, bytes.
- Host twin `tools/pc/esp_ssh_bridge.py` (`.venv-esp/bin/python -I … bridge [--target]`, `wifi` subcommand reads `WIFI_SSID`/`WIFI_PASS`).
- Acceptance on PC (temp sshd): scp 5 MiB both ways, SHA-256 match; 3 parallel ssh sessions OK. Throughput: PC→target 340 KiB/s, target→PC 143 KiB/s.
- Windows bridge `tools/win/esp_ssh_bridge.ps1` (PS 5.1 + inline C#, compiled with mcs; PS syntax not validated) + `tools/win/install_esp_ssh_bridge.ps1` (task `GarnetEspSshBridge`, SYSTEM, at startup, restart 1 min; `-Uninstall`). Logs `C:\drivers\espbridge\bridge.log`.

## Protocol
Frame `A5 type ch lenLo lenHi data` (≤1024). ESP→host: `O` open, `D`, `C`, `R` ch 0xFF heartbeat `hb <ip> st<n> link<n>` every 2 s, `A` ch 0xFE LE16 bytes consumed (every 512 B / RX empty / hb). Host→ESP: `D`, `C`, `P` ping 1 s, `W` "ssid\0pass". Host waits for `st3` heartbeat before writing; credit window 3072 B, chunk 1531 B. ESP: RX/TX buffers 4096, writes only whole frames that fit (HWCDC drops otherwise), avoids 64-B-multiple writes, drains rx before `C`, link timeout 60 s, 4 channels.

## Gotchas (OBSERVED)
- Opening the port with DTR/RTS low resets the C3; reset while host→ESP data is pending wedges USB OUT until replug. Host must not toggle RTS (Linux: leave default high; Windows bridge: DtrEnable/RtsEnable false, never toggled).
- `pgrep -f`/`pkill -f` with the bridge path matches the calling shell itself: use exact PIDs.
- Linux needs `/dev/ttyACM0` access (dialout or `chmod 666` after each replug).

## Next (needs phone in Windows + SSH link; native BT PAN primary, ESP fallback)
1. Move ESP32 from PC to phone hub (SUTOUG). 2. Over native BT PAN SSH (`ssh garnet`; ESP fallback if BT restarts): copy both ps1 to `C:\drivers\espbridge\`, run installer as admin, check log for COM port + `st3`. 3. From PC `ssh garnet-esp` (same key as `ssh garnet`; `Host garnet-esp` in `~/.ssh/config`, <WIN_ESP_IP>). 4. Reboot test: task restarts, link back.
## Research background (Brave Ask + Deep Research, 2026-12-07)

Two ordered queries, one tab each; facts from the Brave answer; URLs marked VERIFIED returned HTTP 200 with matching title. No project-private data sent. UNVERIFIED unless a verified URL.

- Throughput ceiling: USB 2.0 Full Speed 12 Mbit/s theoretical (1.5 MB/s); reliable bulk ~3-5 Mbit/s (~0.375-0.625 MB/s), limited by host polling/USB overhead. Anecdotes: ~10 Mbit/s with 10-byte chunks, ~700 kbit/s with 1-byte writes. A later answer cites a generic ~0.8-1 MB/s full-speed upper bound: the two conflict; use the C3-specific 3-5 Mbit/s for planning.
- USB-Serial-JTAG failure modes: RX FIFO stall when host OUT data arrives after reset but before `Serial.begin()` (ISR flag `USB_SERIAL_JTAG_INTR_SERIAL_OUT_RECV_PKT` cleared → device NAKs every OUT); HWCDC TX drops (each packet copied to a 256-byte queue; >252 bytes in one write reported lost; removing `flushTXBuffer()` helps, not eliminates); DTR/RTS reset wedge (controller can stop after reset; needs watchdog/re-attach); unlike a USB-UART bridge, the JTAG path blocks until the application reads; Arduino #6089 `flush()` blocks on unplug and `write()` when the ring fills; exactly 64-byte `usb_serial_jtag_write_bytes()` may not reach the host until a non-64-byte write/flush; ~20% idle CPU in the HWCDC ISR on Arduino-ESP32 3.3.13+.
- Settings: default 256-byte TX/RX; `usb_serial_jtag_driver_install()` rejects ≤64 (65 minimum); 2048-byte buffers cut chunk count; `Serial.setTxTimeoutMs(0)` avoids the default ~2 s (100 ms x 20) stall; 2 ms pacing was lossless up to 2048 bytes. CDC-ACM has no standard hardware flow control here → application-level credit/windowing. PlatformIO `esp32c3.serial.disableDTR=true`/`disableRTS=true` avoid terminal-close resets.
- Windows TCP/SSH over CDC (Q2): recommended stack = C3 Wi-Fi station + PPPoS (`esp_modem` over USB CDC-ACM), Windows `usbser.sys` COM port + userspace `pppd.exe` with Wintun/TAP-Windows; Windows has no native SLIP/PPP netif over generic CDC-ACM, only serial emulation. esp_modem lifecycle `esp_modem_new()`/`esp_modem_set_mode()`/`esp_modem_destroy()`. ESP-IDF netif hooks `ESP_NETIF_DEFAULT_PPP()` in `esp_netif_defaults.h`, runtime config `esp_netif_ppp.h`; example `examples/common_components/protocol_examples_common`. Device side: `idf.py add-dependency espressif/esp_tinyusb^1`, example `examples/peripherals/usb/device/tusb_serial_device`.
- SLIP alternative: `CONFIG_LWIP_SLIP_SUPPORT`, `sio_open/sio_send/sio_read`, `slipif_init(..., tcpip_input)`, default route, manual `slipif_poll()` (`SLIP_USE_RX_THREAD=0`); host needs a TUN/framing gateway: `slattach -L -p slip` on Linux, third-party `slipgw.py` on Windows.
- Other Q2 facts: `tinyusb_cdcacm_read()` is limited to 64 bytes per call regardless of `CONFIG_TINYUSB_CDC_RX_BUFSIZE`; C3 Wi-Fi TCP ~20-35 Mbit/s RX / ~20-37 Mbit/s TX, so USB is the bottleneck; a custom serial-lan bridge measured ~1.7 MB/s over a pseudo-terminal. Windows `usbser.sys` sends `SET_CONTROL_LINE_STATE` only when DTR is written, not on RTS-only changes; a no-op DTR write after RTS is the workaround (Microsoft Q&A, ~10-year-old issue). `espp/cobs` strips zero bytes for delimiters (custom framing, not an IP tunnel); no standard ESP-IDF credit-flow component found. PPP quick-start serial settings 115200 8N1, XON/XOFF or RTS/CTS: 115200 is far below the USB link.
- Inference: PPPoS + app-level credit/windowing is the only path with a native IP stack on both ends; SLIP needs custom serial hooks and a Windows TUN gateway; SSH over raw CDC needs a custom framing/credit protocol with no standard Windows peer. The C3 link (~0.4-0.6 MB/s credible) dominates SSH latency; Wi-Fi is not the limit.
- Unknowns: exact `pppd.exe` build/repo named by Brave not captured (likewise `slipgw.py` and `espp/cobs` URLs); sidebar forum sources had no captured URL; an S3 comparison (>7 Mbit/s Arduino vs >5 Mbit/s ESP-IDF) is not a C3 measurement; no measured PPPoS-over-C3 USB CDC SSH throughput; verify `setTxTimeoutMs(0)` against the installed Arduino-ESP32 API and whether TX overflow drops or blocks.
