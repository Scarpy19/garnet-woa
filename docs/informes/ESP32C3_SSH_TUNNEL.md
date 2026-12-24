# ESP32-C3 SSH tunnel — owner (2026-12-07)

Purpose: non-Bluetooth management link for garnet Windows — now the fallback, since native BT PAN/SSH is the primary link (`ssh garnet-23h2`, <WIN_BT_IP>).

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

## Limits and options

- USB-Serial-JTAG is USB 2.0 Full Speed; plan with 3-5 Mbit/s of reliable bulk data (web research 2026-12-07, not measured beyond the figures above). Wi-Fi is not the limit.
- To install again: copy both `.ps1` files to `C:\drivers\espbridge\`, run the installer as administrator, check the log for the COM port and `st3`, then `ssh garnet-esp`. Reboot test: not done.
- Not chosen: PPPoS or SLIP over the serial port — need a third-party Windows PPP/TUN gateway; the custom credit protocol works.
