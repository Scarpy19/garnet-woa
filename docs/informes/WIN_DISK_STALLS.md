# Windows USB system-disk stalls (2026-12-22)

## Conclusion
- **INFERRED:** SSH timeouts were caused by Windows system-disk stalls, not Wi-Fi.
- **INFERRED (strong, test 2026-12-22):** the SanDisk stick is the cause, not the shared USB path (phone port, xHCI, hub): an SSD on the same hub in the same boot had no write over 81 ms while the stick kept stalling. Not separated: stick hardware vs Windows BOT driver (`USBSTOR`); the SSD uses UAS (`UASPStor`).

## Evidence
- Evidence bundle: `collect/windows/2026-12-22-ssh-stall/` (`io.txt`, `writers.txt`, `baseline.txt`, `run.txt`, `passive.pcap`, plus `disk.txt`, soak captures and scripts). Boot `14:32:53`.
- **OBSERVED:** System disk is a SanDisk 3.2Gen1 USB flash stick (`0781:5591`). NTFS event 147 logged 40 I/Os over 30 s, 14:44–14:55. Events span both 180 s hangs:
  - mesa4Health 14:42:31–14:45:31: `csc.exe` waited 95 s to write 3 KB (from 14:42:33); more I/O was blocked until 14:45:40.
  - mesa6Health 14:49:53–14:52:53: `powershell.exe` waited 191 s to read `System.Management.Automation.ni.dll` (from 14:49:59).
- **OBSERVED** load: Edge update task ran 14:40:40; EdgeCore, Edge and WebView2 `159.0.4402.78` folders were created 14:46–15:00; one 209 MB write took 84 s. **INFERRED:** Edge install, with Windows Update and Store work, saturated the stick.
- NTFS event 147 also recurred 11-26, 11-27, 12-08 to 12-11 and 12-15; other heavy writes can trigger it.
- **OBSERVED:** 138 Wi-Fi connections 15:06–15:11, SYN-ACK median 4 ms, banner median 0.18 s; no WLAN event 14:33–15:02.
- Win32-OpenSSH 10.4 has bug [#2501](https://github.com/PowerShell/Win32-OpenSSH/issues/2501), which needs another live session. None was logged at the 14:40 and 14:46 timeouts; it is not needed to explain them.
- Soak before change 1, boot 15:16:58, 15:21–15:31: 187 SSH, 0 failures, median 0.86 s, p90 2.62, max 11.92; disk latency median 19 ms, p99 1.67 s, max 4.40 s at only 289 KB/s written. **OBSERVED:** multi-second stick stalls under light load.
- Soak after change 1 stopped by user after 22 s (7 SSH, 0 failures); no valid before/after comparison. Testing paused by user 2026-12-22 15:32; 30 min soak not done.
- Client trap: `ControlPersist` can hang callers that pipe stderr (`compute-run.py` does); open the master separately first.

## SSD vs stick test (2026-12-22, G99, boot 16:39:56)
- Setup: both on the same powered hub. SSD = 500 GB behind a JMicron USB-NVMe bridge `152d:0581` (bridge hides the model; Kingston NV3 per user), erased with user approval, NTFS `S:`. Tool `tools/win/disk_stall_test.ps1`; evidence `collect/windows/2026-12-22-ssd-stall/`.
- **OBSERVED**, write-through latency per write:

| Disk | Test | MB/s | Median ms | p99 ms | Max ms | Writes >1 s |
|---|---|---|---|---|---|---|
| Stick `C:` | 1 MiB sequential, 2 GiB | 2.8 | 63.14 | 5566 | 10152 | 167 / 2048 |
| Stick `C:` | 4 KiB random, 120 s | 0.4 | 8.67 | 78.55 | 4309 | 3 / 10871 |
| SSD `S:` | 1 MiB sequential, 8 GiB | 30.6 | 31.89 | 38.83 | 80.6 | 0 / 8192 |
| SSD `S:` | 4 KiB random, 120 s | 8.4 | 0.42 | 0.62 | 5.2 | 0 / 258711 |

- **OBSERVED:** during the SSD run the stick, with only background load, had 15 of 540 one-second samples over 1 s (max 3.25 s); the SSD had none.
- **OBSERVED:** no NTFS 147 (threshold 30 s) and no System level 1-3 event from 16:39:50 to after the test.
- Limits: one boot, ~6.5 min of SSD load; stick test wrote to the live system volume, so Windows I/O competed. Not a soak, and not a test of Windows booting from the SSD.

## Ruled out
- **INFERRED:** shared USB path as the cause (test above).
- **INFERRED:** Wi-Fi is not the cause: connection/SYN-ACK/banner measurements were healthy and no WLAN event overlapped the stalls.
- OpenSSH bug #2501 does not explain the timeouts: no other live session was logged then.

## Changes applied on the 23H2 stick + rollback
- **Change 1 (2026-12-22 15:31, user):** Edge/WebView2 auto-update disabled using `tools/win/edge_update.ps1` (2 tasks, 2 services; verified). Rollback: `-Rollback`. Edge/WebView2 receive no security fixes while disabled; update by hand.
- Leftover autologger `glink7280` writes `%USERPROFILE%\boot_glink7280.etl`; candidate for removal (23H2 stick only).

## Open / next
- **DONE (2026-12-22):** Windows 25H2 runs from the SSD (`STATUS.md`). UNKNOWN: write latency while booted from it; no stall reported so far.
- 30-minute soak dropped by the user (2026-12-22): do not run it. No valid soak exists after change 1.
