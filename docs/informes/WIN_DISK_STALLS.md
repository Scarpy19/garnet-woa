# Windows USB system-disk stalls (2026-12-22)

## Conclusion
- **INFERRED:** SSH timeouts were caused by Windows system-disk stalls, not Wi-Fi. Why the flash drive stalls so long (flash behaviour or USB path) remains **UNKNOWN**.

## Evidence
- Evidence bundle: `collect/2026-12-22-ssh-stall/` (`io.txt`, `writers.txt`, `baseline.txt`, `run.txt`, `passive.pcap`, plus `disk.txt`, soak captures and scripts). Boot `14:32:53`.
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

## Ruled out
- **INFERRED:** Wi-Fi is not the cause: connection/SYN-ACK/banner measurements were healthy and no WLAN event overlapped the stalls.
- OpenSSH bug #2501 does not explain the timeouts: no other live session was logged then.

## Changes applied + rollback
- **Change 1 (2026-12-22 15:31, user):** Edge/WebView2 auto-update disabled using `tools/win/edge_update.ps1` (2 tasks, 2 services; verified). Rollback: `-Rollback`. Edge/WebView2 receive no security fixes while disabled; update by hand.
- Leftover autologger `glink7280` writes `C:\Users\Scarpy\boot_glink7280.etl`; candidate for removal.

## Open / next
- Test: attach a USB SSD as a second disk on the same hub and run a sustained write while monitoring latency. No stalls → the flash stick is guilty; stalls → the USB path is implicated.
- No valid post-change soak yet; the planned 30-minute soak was not completed.
