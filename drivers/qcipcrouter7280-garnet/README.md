# WPSS-only IPC router staging — 2026-12-07

**GO for a controlled router-only experiment; NO-GO for WLAN activation.**
Static RE/staging only: no live DSDT edit, compilation, installation or device access.
Parent-supplied runtime OBSERVED: G7 on QCOM0684, WPSS Link up/IPCRTR open, battery OK.
This study does not independently measure that boot.
Addresses below are RVAs; original SYS base 0x140000000. Full disassembly retained.

## OBSERVED — package and configuration

Source: downloads/wifibt_infs_20261130/7280_WINDOWS_CLS_200.0.15.0/qcipcrouter7280.extract/ (deleted 2026-12-09, regenerate via cabextract from qcipcrouter7280.cab; see TRIMMED.txt).
Original SYS/INF/CAT plus qsocketipcrum.dll copied under original/; SHA256SUMS pins all.
Original INF: ACPI\QCOM0A0D, service QCIPC_ROUTER, demand-start, KMDF1.33.
Staged qcipcrouter7280-garnet.inf keeps that HID/service, original SYS and DLL;
new catalog name and INF version distinguish this **unsigned staging package**.
Original CAT is reference only and cannot authenticate the modified INF.
Root SYS/DLL are byte-identical copies for the staged INF's SourceDisksFiles.
No driver binary patched; no donor firmware or MMIO settings copied.
Donor WPP autologgers/property decoration omitted; HW ACL/secure-open retained.

Registry is service-relative `Services\QCIPC_ROUTER\Parameters`:
- ProcessorID=1 (local QRTR identity), NumTransports=1.
- \0: Type=1, Transport="SMEM", RemoteSS="wpss", PortName="IPCRTR", Options=0.
- \0 MaxIntents=4; \0\0..3 Size/Count: 0x80/16, 0x200/8, 0x480/5, 0x2080/1.
- Exactly donor transport4 moved to transport0; no MPSS/LPASS/CDSP/DSPS transport.

Registry reader 0x125c0–13170:
ProcessorID query0x126a8–126e4 is optional: stack default **1** at 0x125e8–125f0;
query failure reaches 0x12764 with that default. 0x12768 passes it to 0x5408;
0x541c stores global0xe0e0. It is not a SMEM/IPCC remote processor selector.
NumTransports defaults0 (0x125ec); query failure is not immediately rejected,
but zero count skips transport creation. Supply it explicitly.
Each numbered subkey must open; Type query0x129a4 must succeed and equal1.
Transport/RemoteSS/PortName conversion/query failures abort that transport setup;
Options0x12c90 and MaxIntents0x12d14 queries also fail setup when absent.
Each declared intent subkey must open and supply Size/Count (0x12df8/12e90).
String destinations are fixed-size32-byte ANSI fields: retain exact short donor names.
Do not increase MaxIntents: fixed 0xb0-byte config allocation at0x12a14 includes four slots.
No Parameters Version key or mandatory physical-address key found in this binary.
Existing extra numbered transport subkeys are ignored with NumTransports=1;
staged INF does not delete existing service data. Verify no preexisting router instance.

## OBSERVED / INFERRED — identity, ACPI and dependencies

ProcessorID global is consumed as the local node in packet/client paths
(0x3dcc, 0x4abc, 0x4de4, 0x4f54, 0x6468).
**Keep1 because binary default and donor APSS configuration independently agree.**
Android log collect/2026-12-07-wifi-android/wifi_wpss_readonly.txt:133 observes
an AP client Node1 (not WLFW); consistent with local QRTR APSS1.
parrot.dtsi local-pid0 belongs to SMEM, not QRTR. WPSS SMEM host13 is not node13 proof.
Its wpss_qrtr DT child selects transport; no fixed QRTR node recovered there.
Android qrtr-lookup capture contains header only, no WLFW node/port evidence.
UNKNOWN: garnet WPSS QRTR node, instance/port, or firmware acceptance of Windows local1.
INFERRED: default1 is justified for this isolated attach; do not force a remote node.

R7 registers GLINK arrival `{F9D15453-8335-434C-AA72-FCD925F135F3}`
(0x12fdc–13000), opens `\Device\GLINK`, and requests
**{DC424AEC-4D0F-4A41-8EA6-B33F4CCADF28}, size0xc0/version1**
(0xae98–aebc). G7 exports exactly this GUID/size/callback layout;
same interface used by working PMIC. G7's zero-initialized returned header Version
is shared with G8, not evidence of a new request-version mismatch.
Full runtime compatibility still requires the controlled test.

No separate QMI NS/PIL/subsys service dependency is declared in donor INF.
Imports/UTF16 names and traced transport initialization identify GLINK, not PIL/RPEN/
AMSSStats or an ACPI _DSM contract. Internal cached name database:0xa1d8.
No MmMapIoSpace import or physical-address registry setting found; router uses GLINK API.
INFERRED: no router MMIO/IRQ/_DSM required; empty _CRS and _DEP{GLNK} are sufficient.
dsdt_ipcr_node.dsl is insertion-only G67 draft under \_SB, after GLNK/before PMGK.
Live GLNK/PMGK/BAT0 and all existing resources remain unchanged.
No UEFI full draft/table built or AML validated in this task.

qcpmicglink8280 contains GLINK arrival/query GUIDs (raw0x1c960/1c950),
not router arrival/query GUIDs, and communicates on PMIC_RTR_ADSP_APPS.
WIN_BATTERY.md ACPI chain is GLNK→PMGK→BAT0, without IPCR.
OBSERVED working battery predates any router. **No ADSP router transport needed.**
INFERRED: adding LPASS would unnecessarily open ADSP IPCRTR and broaden remote
service/control traffic; not intrinsically proven harmful, but excluded from this test.
Router is downstream of shared GLINK: a driver/transport fault can still regress battery.

## Observation and acceptance

OBSERVER.md recovers user-mode **\\.\IPC / IOCTL0x00122008**, exact input/output structs,
local cache-only lookup, WPP providers and limits. qsocketipcrum.dll supplies user-mode API.
First useful observation: cached service0x45/version1, printing service, packed instance,
decoded version/instance, QRTR node and port. Cache hit establishes learned advertisement,
not WLFW request/response, firmware readiness, CE/DMA compatibility or Wi-Fi.
Direct read-only lookup success without socket-init is UNKNOWN until tested.
Complete enumerate-all user-mode API is UNKNOWN; bounded service-ID/v1 scan is partial.
Do not call a driver Running state or undecoded ETL a remote-service result.

Next experiment changes only router presence/configuration; preserve G66 PIL, G7,
IPCC client24 patch, SMP2P profile, battery drivers and boot rescue setup.
No WLAN/PIL/SUBSYS/PDSR node, service, reset, firmware reload, MSA/CE resource or rail change.
Before any later deployment: new catalog/test signature, capture existing service/package
state and explicit rollback; install only from running Windows. No offline servicing.
Risks: shared GLINK failure, malformed router packets, intent exhaustion, kernel assertion,
unexpected remote control traffic, IRQ/CPU drain, delayed enumeration/cache empty.
Router startup sends protocol/control traffic; “read-only observer” does not make
the entire router attach passive. No persistent Android/UFS/NV writes authorized.
