# WIFI WPSS providers: TFTP and PIL_TZ

Static RE; no device run.

## TFTP {107A41BF-EB76-4FB8-A567-E7EF56968BBE}

OBSERVED
- GUID (LE) only in `qcsubsys*.sys`: 7280 x2, 7180/8180 x3, 850/8280 x2. Absent from all `qcpil*.sys`.
- `qcsubsys7280.inf`: binds QSM `ACPI\QCOM0A1E`; writes `QSM\DHMSS\MemClientInfo` = "Diag", null GUID, 0, `0x8B200000`, `0x00600000`; `QSMG`=2; `Parameters\DHMSS\Disable`=1.
- `qcsubsys7280.sys`: UTF-16 `TFTP`, `Interfaces`, `\Device\PIL`; imports `IoGetDeviceInterfaces`, `RtlGUIDFromString` (consumes MultiSZ list), `MmAddPhysicalMemory` (QSMG=2 reclaim), `Zw*File`/`ZwMapViewOfSection` I/O.
- `qcsubsys850.sys`: `\DriverData\QUALCOMM\TFTP\rfs\msm\{mpss,adsp}\ramdumps\`; INF maps `Mappings\TFTP\<hash>` Local `%13%\wlanmdsp.mbn` -> Remote `\rfs\...\wlanmdsp.mbn`.
- Donor DSDTs expose separate `QCOM06DC` TFTP device (`_DEP` IPC0); no collected INF binds it.
- 7280 INF writes no `Interfaces`; 7180/8180/850 list TFTP/PIL_TZ/GLINK under `0\AMSS\Interfaces`.

INFERRED
- TFTP is a GLINK/RFS transport: local mirror `\DriverData\QUALCOMM\TFTP\rfs\...`, remote paths from `Mappings\TFTP`. No mapping -> no writes.
- GUID is consumer-side evidence only, not proof QSM registers TFTP (registration API not visible).

UNKNOWN
- Who publishes TFTP on 7280 (QSM vs uncollected QCOM06DC driver).
- Whether QSMG=0 suppresses TFTP, leaving WPSS at `DEVICE_STATE_CHECK_AND_WAIT_FOR_INTERFACES`.

## QSM needs

OBSERVED
- Donor DSDT (lisa:15065, a52sxq:13189): `_HID "QCOM0A1E"`, `_DEP` {GLNK, IPC0, PILC, RPEN}, `_STA 0x0F`; no `_CRS`, no `_DSM`. Garnet has no such node.
- `0x8B200000/0x600000` is inside UEFI `PIL Reserved` `0x84B00000+0x1C900000` (`MemoryMapLib.c:18`, Reserv, DRAM), outside WPSS carve-out (ends 0x86C00000), not in DSDT: valid, OS-reserved via UEFI memory map.

## PIL_TZ {E2EB84C1-4068-4994-A48F-F3AC0D38DC29}

OBSERVED
- `qcpil.sys` (7180/8180/850) has the GUID once and `PIL-TZ Interface published/revoked`; 850 and battery qcpil lack it (pre-PIL_TZ).
- HIDs: qcpil7180 `QCOM04DF`, qcpil8180 `QCOM041B`, qcpil850 `QCOM023B`; service `qcPILC`; no INF resources.
- Donor PILC nodes are bare: miatoll/a52q `QCOM04DF`; lisa/a52sxq `QCOM06E0` (+`_STA`). No `_CRS`/`_DSM`.
- qcpil strings show TZ unlock/define-relocatable-memory calls in `image_memory.c`/`SetMemoryProtection`.

INFERRED
- 7180 is closest usable: DriverVer 2024-11-19, same release window as qcsubsys7280 (2024-12-06), `QCOM04DF` precedent, extension INF exists; 8180 is newer with another HID, 850 cannot publish PIL_TZ.
- TZ SCM calls occur on image load/protection; DriverEntry only publishes. Exact init path UNKNOWN statically.

## G69 plan

DSDT, under `\_SB`, before WPSS:
```
Device (PILC) { Name (_HID, "QCOM04DF") }
Device (QSM)  { Name (_HID, "QCOM0A1E")
  Name (_DEP, Package (4) { \_SB.GLNK, \_SB.IPCR, \_SB.RPEN, \_SB.PILC })
  Method (_STA, 0) { Return (0x0F) } }
```
INFs: qcpil7180 (`QCOM04DF` -> qcPILC) + qcsubsys7280. Keep `DHMSS Disable=1`; try `QSMG=1` (no reclaim), `QSMG=0` only to isolate AddDevice. qcpilEXT7180 needs `_SUB` `SUBSYS_*7180`.
