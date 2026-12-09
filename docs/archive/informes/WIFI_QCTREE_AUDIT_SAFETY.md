# QcTrEE / SCM Android-safety audit — 2026-12-08

## Verdict / scope

**NO-GO for installing the unmodified donor secure stack.** USB boot and absence of a Windows UFS driver do **not** establish Android safety. OBSERVED host paths include RPMB writes, HDCP provisioning, arbitrary secure calls, TA loading, secure EFI-variable writes, and an automatic MOR-variable clear on service disconnect. UNKNOWN: which writes Garnet TZ accepts, secure-world storage fallbacks, rollback/fuse policies, and shared Android secure-storage namespaces.

Criterion supplied during audit: ordinary UFS reads/writes may be acceptable; **Android, its existing data/credentials and ability to boot must remain intact**. Thus harmless, confined USB writes need not be blocked. Shared secure state, firmware, RPMB key programming, rollback/fuse changes and credential/DRM namespace changes remain blockers. This report proposes controls/tests; it does not authorize changing project hard prohibitions.

Static/offline only. No SSH, adb, device access, install, firmware execution or driver/source changes. Only this new report and locally authored scratch analysis under `/tmp/opencode/`. Downloaded files treated as data; PE parsing used installed `pefile` through `.venv-build/bin/python -I`; disassembly used host `llvm-objdump`. **OBSERVED below means observed in bytes/control flow, not a runtime write.** INFERRED denotes consequence/contract interpretation; UNKNOWN is not evidence of safety.

All SYS addresses below are **RVAs**, image base `0x140000000`. Scope: `downloads/pil_secure_audit_20261208/`, seven packages; provenance `SOURCES.txt`, `SHA256SUMS`.

| Artifact | SHA-256 |
|---|---|
| `QcTrEE/QcTrEE.sys` | `348e249c867857192710ad5d4dcf19971bc672d137dcf121062ba27a7411e759` |
| `qcscm/qcscm.sys` | `c74d676fcd84976f1abdb66ce214743c590925370b4bfff1d7a6890632f0c0d2` |
| `qcsecapp/qcsecapp.sys` | `347d1e36478a3d24fd9575ccb68e8945371cc80e32f4b4cda375c9a1290ac2a5` |
| `qcscm/SCMF.bin` | `675444f3dc3eaf7fca95d26ba7247baea0ddec28e41c6e7d31362fa20f6bc121` |
| `qcfirmware7280_UFS/*.cap` | `3b7cdabb51eeb959d05b08afacde5bb11015ba93af2285da7c2ba4892f46d164` |

**Coverage limit:** identified host write families and their concrete entry points are enumerated below. An exhaustive enumeration of *every transitive secure-world write* is impossible from these Windows packages alone. Resident Garnet TZ/apps, WindowsTrustedRT RPMB implementation and capsule updater are outside the supplied target set. No blanket “fail-closed” certification.

## 1. Concrete host paths, triggers, transports

### RPMB

OBSERVED `QcTrEE`:

- `0x180f0` = `RpmbListenerCallback`; readiness test `0x181b4–181b8` checks context `+0xc` bit0. Unready path returns **`0xc0000464`** at `0x18210`; literal `0x18404`.
- Request command at buffer offset0: `0x101` → `RpmbInit` `0x18410`; `0x102` → read; **`0x103` → write**. `0x1829c–182bc` chooses UFS `0x19740` when storage type `0xfa`, otherwise eMMC `0x18ab0`.
- `UfsRpmbWrite` `0x19740`: validates buffer bounds / nonzero 512-byte-multiple length; copies caller frames at `0x19974–1999c`. No pre-send RPMB request-type allowlist was found in this leaf. Sends `TR_SERVICE_REQUEST.FunctionCode=0x10004` (`0x199a0`, literal `0x19cec`) to OS service **`{27447C21-BCC3-4D07-A05B-A3395BB4EEE7}`** (`0x199f4` → GUID `0x56a60`), indirect call `0x19a04`.
- `EmmcRpmbWrite` `0x18ab0` similarly sends **`0x10002`**, literal `0x18e34`, call `0x18ca0`. Disabling only UFS leaf leaves this alternate route.
- `RpmbInit` uses `0x10001` for eMMC / UFS-specific value selected at `0x18618–18630`, calls same OS-service GUID at `0x1866c`. It obtains device information; **not evidence of RPMB-key provisioning**. Read leaves: eMMC `0x187b8`, UFS `0x18e48`.
- `0x1c118` sets up RPMB service target: GUID at `0x1c1e4`, post-open `0x1af90`, pre-close `0x1b170`. Post-open registers **TZ listener `0x2000`**, handler `0x180f0`, shared buffer `0x20000` (`0x1b068–1b07c`), marks ready `0x1b0d0–dc`, then calls `0x27918`.
- `0x27918` automatically sends TPM command **`0x4014`**, named `TPM_HLOS_TREE_IS_UP`, when TPM app id is nonzero (`0x279cc–279f8`). This is automatic on successful RPMB target open, not necessarily on a user application request.

INFERRED trigger: WindowsTrustedRT/DMF target arrival/open registers listener; subsequent secure operations can return listener requests synchronously, including during driver/service initialization. There is no requirement that a human invoke an explicit “write RPMB” tool. UNKNOWN whether Garnet TZ will request one during startup/shutdown/suspend.

Transport boundary is **TrSecureDeviceCallOSService**, not a proven direct UFS IOCTL in QcTrEE. Signature matches local WDK `km/trustedruntimeclx.h:123–129`: bind context/device/GUID/request/bytes. QcTrEE has no imported `ZwDeviceIoControlFile`/`IoCallDriver` storage sink. **UNKNOWN downstream WindowsTrustedRT path:** UFS IOCTL, storage protocol command, SCSI SECURITY PROTOCOL OUT (`0xb5`, protocol `0xec` for RPMB), or other provider. Those are verification targets, not observed outgoing CDBs here.

INFERRED risk: frame-carrying write transport is a potential route for authenticated data writes and possibly RPMB program-key requests if lower layers permit them. **No dedicated automatic RPMB-key-programming routine established.** Normal Android hardware usually already has a programmed key; neither that assumption nor one-time programming semantics proves no other secure state can change.

**Error caveat:** normal leaf failures are copied into response headers (`UFS 0x19b34–40`, eMMC `0x18bc8–d4`); callback ultimately returns success at `0x183e0` after handling a recognized command. This is a two-level status protocol. A naïve leaf `return error` patch can leave stale success/data in the shared response; not a verified denial.

### Filesystem / secure-storage backing files

OBSERVED `QcTrEE`:

- FS listener `0x7f50`, dispatch table `0x563b0`, indexed from command `0x202` (`0x7fdc–8010`). Mutating families: open/create `0xac20`, mkdir `0xb700`, write `0xc480`, rmdir `0xc790`, remove `0xcaa0`, unlink `0xcda0`, rename `0xd2e0`. Write sink imports `ZwWriteFile` at IAT `0x550c0`, calls `0xc628/0xc638`. Open/create/disposition/rename/delete use native file APIs elsewhere in these leaves.
- GP listener `0xe120`: op0 read `0xedb0`, op1 **write `0xf190`**, op2 remove `0xfac8`, op3 rename `0xfd18` (`0xe248–e368`). Write sinks `0xf838`, `0xf8e8`, oversize alternative `0xf944`; temporary/copy/replace handling also occurs within that leaf.
- GP initialization `0xe418` opens/creates backing objects (`ZwCreateFile` calls `0xe67c`, `0xe720`, `0xe824`). Called by **TA load-from-file** `0x21f18` at `0x2201c`; therefore filesystem mutation can be automatic when an enabled `LoadApp=1` service connects.
- Configured path: `Parameters\FileListenerPath="\DriverData"` (`QcTrEE.inf:148`); path query `0x60c80`, fallback literal `0x53148`; read in prepare path `0x292a0–292fc`.
- GP listener `0x7000` registration `0x1b3e4–1b3f8` precedes separate FSListener gate `0x1b454–1b47c`, which registers only legacy listener `0xa`.

INFERRED trigger: secure app listener requests; GP setup during app loading. Filesystem failures do not themselves establish a secure-world “no fallback/no reset” policy. If every resolved target really lies on external Windows USB, direct Android-block impact is **none**. UNKNOWN: full path confinement, namespace compatibility and TA fallback policy; do not equate any `\DriverData` backing store with Android `/data`.

`qcsecapp` has no SMC instructions in this image. `PublishTzAppsInterface` `0x295f0` optionally checks/creates `\DriverData` using `ZwCreateFile` `0x29890`, gated by context `+0x28` / `SfsDirCheck`; check is **not** a global secure-storage disable. Prepare `0x2bb20` reads `SfsDirCheck` `0x2bdb8`; default INF1, failed query defaults0. Timer `0x1af0` can publish TZapps interface later. Log-buffer registration uses TrEE clients; its firmware-call side effects are not comprehensively closed. Its `ZwWriteFile` xrefs are generic WER/live-kernel-dump support (`0x46688` family), not an identified Android partition writer.

### Secure EFI variables / TPM / MSSEC

OBSERVED `QcTrEE`:

- Secure EFI SetVariable encoder **`0x2dee8`** builds command **`0x8001`** (`0x2e080–2e128`), forces attributes `|0x6` while preserving supplied NV bit, sends to secure app via `0x22890`. This is **not** Mu's RAM-backed `VariableRuntimeDxe` implementation.
- Request handler `0x2e270` permits named operations subject to its name checks; native setter call `0x2e35c`.
- **Automatic disconnect write:** `UefiVariablesServiceDisconnectSecureService` **`0x2cde0`** clears `MemoryOverwriteRequestControl` to one zero byte, attrs7, via setter `0x2cea0`; callback table pointer `0x59910`. Trigger: WindowsTrustedRT disconnect/teardown (may include power/removal/shutdown lifecycle; exact invocation per power state UNKNOWN). Not request-only.
- MSSEC PPI helper `ServicePpi` `0x316d8` writes **`UIPPI`**, attrs7, at `0x31b0c`; command-selective request path. TPM invoke/PPI `0x26b30`/`0x27000`, MSSEC invoke/PPI `0x31000`/`0x312f0` expose opaque secure operations.
- `MssecServiceShutdown` **`0x31450`** sends **`0x4005`** at `0x31564–31584`; it is a service-request dispatch target (pointer `0x56610`), **not proof** that driver shutdown automatically invokes it.

INFERRED: writes can be persistent in the secure app's backend, independent of emulated UEFI variables. TPM PPI/NV commands may alter secure state; specific destructive/clear/provision commands and Garnet namespace mapping remain UNKNOWN. Existing Android credentials may depend on the same backend even where Windows service GUIDs differ.

### HDCP / DRM / biometric / inline crypto

OBSERVED `QcTrEE`:

- **`HdcpServiceTransmitterProvisionKey` `0x14110`** encodes **`0x1008`** at `0x142f0`, sends app command at `0x14364`.
- **`HdcpServiceTransmitterUpdateSrm` `0x146d0`** encodes **`0x100a`** at `0x1477c`, subsequently sends secure app request.
- `InlineCryptoServiceProgramKey` `0x14e70` calls `0x2bcc8` at `0x15068`, id **`0x02001004`**, arginfo **`0x85`** (literal `0x15100`). Key programming is not proof of persistent key-slot/fuse writes; runtime ICE slots can be volatile.
- Generic secure-app connect `0x23640` consults `LoadApp` byte at `0x237dc–e0`; true path `0x238ec` → `TzOsAppLoadFromFile` `0x21f18`; false path looks up existing app. Generic request/send `0x23f50`, `0x24210`, `0x24340`, `0x24510`; PlayReady request entry `0x17c10`.
- OEM extension enables fingerprint `fingerpr` and `dxhdcp2`, both `LoadApp=1`; Qcom extension enables `pr_3_wp`, `hdcp2p2`, `hdcp1`, `hdcpsrm`, `LoadApp=1`. Test/FIPS/QWES entries shown in Qcom INF are disabled. Package directory lacks some filenames referenced by disabled/OEM entries; an INF entry is not proof the app can be loaded.

INFERRED trigger: automatic TA load at service connection; explicit OS/client requests for provision/update/process operations. A TA's init/cleanup can persist state without host code naming that write. UNKNOWN actual Garnet TA acceptance, startup provisioning, keymaster/gatekeeper/fingerprint/DRM cross-namespace behavior. No dedicated Keymaster/Gatekeeper reset routine established in these SYS files.

### SCM provisioning / arbitrary SCM access

OBSERVED `qcscm`:

- `Provisioning.c` path **`0xa808`**, invoked at **`0xbb7c`** inside secure-app request routine `0xb980`, under app-name/state checks `0xbb4c–bb74`. It queries named provisioning objects **`QCOM\HDCPCEK.PROVISION` / `QCOM\HDCPDATA.PROVISION`** through `0x2c5a0`, constructs commands **`0x102`/`0x103`** (`0xab14`, `0xade4`) and sends them via **`0xf940`**, calls **`0xac04`/`0xaed0`**. These commands are **app protocol values, not the RPMB listener values despite numeric overlap**.
- Additional provisioning-source helpers `0xa538`, `0xb070`, `0xb388`, `0xb6d8` exist; complete caller/consumer closure remains UNKNOWN. No conclusion that every helper programs a key.
- `MakeSSDDecryptSysCall` `0x106a0`, encrypt `0x10aa0`, protect `0x10e30`, decrypt-fragment `0x11090`; use syscall translator **`0xfee8`** → **`0xf940`**, including an id/arginfo lookup table `0x32410`. “SSD” is this secure-service protocol, not proof of a physical SSD/UFS write.
- `0xf940` builds a **48-byte** request and sends to TrEE at `0xfa0c` → `0x15a68`; `0xfee8` builds **88-byte** syscall payload then sends at `0xffb8`. PassThrough GUID consumer at `0x95ec–9608` (`{AE865C08-4A07-404D-BE51-D9A0465E23E5}`, data `0x30168`).
- D0 entry `0x38c00` calls initialization `0x5148` and target/interface startup **`0x90b0`** when previous state4; that startup enables/query-target paths at `0x91b8–91fc`, `0x92e0–936c`. App-initialization routine `0x8ce0` queries `qcom.tz.winsecapp` / `qcom.tz.uefisecapp` at `0x8dcc`/`0x8f0c`; startup is not simply interface publication. D0 exit `0x38e60` tears down buffers/targets. **No direct call from those lifecycle routines to `0xa808` established**; explicit provisioning trigger above is request handling, not proven unconditional boot provisioning.
- Embedded SMC stubs at `0x1000`, `0x1028`, `0x1060` (SMC instructions `0x1014`, `0x1040`, `0x1088`) exist, but no direct branch/static absolute-pointer references to these entries were found. **Reachability UNKNOWN; do not call them an observed active bypass.**

INFERRED: arbitrary secure requests/provisioning can reach TZ through TrEE even with no Windows block-device interface. Missing app/TrEE targets can fail requests, but failure of one target is not a global no-persistence guarantee.

### Actual secure-call boundary / autonomous TZ writes

OBSERVED `QcTrEE` pass-through `0x1d1a0` selects one of two callback types using request field `+0xc &0x7fff` (`0x1d258–304`), **not a PAS-only SMC allowlist**. `SipSyscall` `0x1d410` → `0x2bcc8`; `TzOsSyscall` `0x1d590` → `0x2be10`. Their vtable eventually selects legacy / ARMv8 transports. Concrete **SMC instructions `0x1014`, `0x1050`, `0x10a8`**; wrapper paths include `0x1d720`, `0x1d920`, `0x1e2f0`, `0x1e9c0`, `0x1f250`. Initialization `0x2b2a0` invokes `0x1e2f0` directly at `0x2b558`: patching only pass-through request dispatch misses startup calls.

Automatic master connection `0x295f0` calls TZ transport initialization `0x2b2a0`, `0x2c208`, then secure initialization `0x1ffc0`. This performs app lookup/shared-memory/security queries and listener setup. Tamper-fuse routine **`CheckTamperFuseStatus` `0x2a8b0`** is a **query**, called at `0x205e0`; no fuse-blow instruction/path established. It passes selector `0x17` and SMC id literal `0x2aa38`.

UNKNOWN whether any accepted SCM/TA request causes TZ to access controller/RPMB directly, use secure storage cached before EBS, advance antirollback metadata or touch fuses. Windows-driver absence cannot constrain such an autonomous secure-world path. UEFI UFSDxe is already allowed for the existing stock-like route; its existence neither proves nor disproves runtime TZ access. Historical `NOUFS_WRITE_RISK.md` describes an earlier UEFI configuration; it is not proof of Windows TrEE isolation.

### Firmware capsule / QCListen

OBSERVED `qcfirmware7280_UFS.inf`: Firmware-class binding **`UEFI\RES_{cc390084-098a-44cd-abdd-10bab3fa8341}`**, version **`0x0fd81130`**, `FirmwareFilename=%13%\qcfirmware7280v_UFS06600000.cap`. No SYS. Capsule: **13,549,765 bytes**, FMP GUID **`6dcbd5ed-e82d-4c44-bda1-7194199ad92a`**, header `0x20`, flags **`0x50000`**, total `0xcec0c5`; embedded payload strings include XBL/UFS/boot firmware.

INFERRED trigger: Windows firmware-resource matching/staging and later firmware update processing, not qcscm/PIL. Actual partition writes/update RVAs belong to updater not supplied here. UNKNOWN Garnet ESRT match/rejection/update semantics. **Omit entire package/capsule.** Relying on “donor capsule should be rejected” is not a safety control.

OBSERVED **QCListenSM7280 is audio Sound Model extension, not a QSEE storage listener**: INF targets `AUCD\VEN_QCOM&DEV_0A29...`, adds `SWC\VEN_QCOM&DEV_QCListenSoundModel&PLAT_7280`; no executable in package. No demonstrated secure-storage write path in these files. Result does not audit any separately installed SW component implementation.

## 2. Android impact and sufficient boundaries

Consequences below are INFERRED risk classes, **not claims that a write happened**. “Recoverable” requires verified backup/restore or merely volatile state; registry rollback cannot undo TZ persistence.

| Path/state | Android impact | Required boundary |
|---|---|---|
| Confined external-USB files/logs/registry | **None**, if truly USB-only; filesystem traversal/resolution still needs proof | Pin volume/path/handles; no Android partitions exposed; permitted writes need not all be denied |
| Volatile shared buffers / ICE runtime key slots | Usually **recoverable** on clean reboot; wrong MMIO/memory may still damage running firmware | Correct Garnet resources, buffer bounds, PAS6 and reserved-range checks; no arbitrary physical addresses |
| Authenticated RPMB data writes | **Potential permanent data/credential loss** through shared secure objects/counters | Deny all RPMB mutation on every Windows route; if reads are allowed, parse complete request semantics; independently deny persistent TZ services |
| RPMB key programming | **Permanent** if accepted on unprogrammed storage; existing key usually not replaceable | Deny PROGRAM_KEY frames plus all alternate provisioning calls; safest deny whole RPMB OS service and TA provisioning |
| RPMB hardware write counter | Monotonic; **not itself firmware antirollback**, normally increments with authenticated writes; malicious/unexpected content/counter use can still break objects | Do not treat restored UFS sectors or counter comparison as rollback of secure storage |
| Firmware rollback counters / eFuses | **Permanent**; can reject current Android/boot firmware | No capsule/update path; strict secure-call allowlist with resident TZ semantics verified; no provisioning/fuse/rollback commands |
| Keymaster / Gatekeeper / FBE or Weaver-equivalent shared objects | **Potential permanent loss of existing userdata decryption/credential use** even if Android boots | No generic TA/SMC passthrough, no credential/provision/reset apps; block secure persistence, not just mounted userdata |
| Fingerprint enrollment/templates | At least **recoverable** only if safe re-enrollment remains possible; shared auth metadata can worsen impact | Do not enable/load fingerprint services; no enroll/delete/reset requests |
| HDCP / PlayReady / DRM provisioning, SRM/revocation state | **Potential permanent** license/key/counter/revocation changes; boot may still work but Android harmed | No DRM services/apps, `0x14110`, `0x146d0`, SCM `0xa808` and generic escape routes |
| Secure EFI MOR / UIPPI / TPM NV / MSSEC | MOR may be **recoverable**; PPI/NV/clear effects **UNKNOWN, potentially permanent** | Disable whole EFI/TPM/MSSEC service families and their lifecycle callbacks; deny generic invocation too |
| Android GPT/boot/firmware/metadata/userdata writes | From **recoverable with intact exact backups** to **permanent loss** of keys/bootability | No update package; do not expose writable Android namespaces; firmware-only reads allowed, no raw mutation controls |
| Donor firmware capsule | **Potential permanent boot loss / antirollback incompatibility** | Never stage/bind capsule package; no firmware updater needed for PIL_TZ |

**Which blocks suffice?** A verified denial covering *all* host storage mutations plus *all* non-allowlisted secure calls, with allowed PAS/query calls proven not to mutate shared secure state, would meet this criterion for this stack. Current package set proves neither half. Blocking only RPMB listener, only UFS driver, only app files, or only public interfaces is insufficient. A minimal, reviewed PAS6-only adapter is a smaller proof surface than enabling these unrelated donor services.

## 3. INF/registry controls: real scope, not a certified safe profile

OBSERVED `QcTrEE.inf:81–153`:

- `Parameters\SecureServices\<GUID>\Enabled`: parser `0x3e20`, descriptor `0x56260/0x56268`; query `0x4144`, zero test **`0x41c0`** branches through disabled/error cleanup instead of further parsing. `0x427c–4334` reads **SecureApp**, not Enabled. **Candidate** to suppress unwanted enumeration; verify final generated child/callback list after base plus every extension. Not a master-TZ-call disable.
- Base enables PassThrough, EFI variables, InlineCrypto, MemSharing, Invoke, SSG, MSSEC, TPM, WinSecApp. `LoadApp=0` for base secure apps **does not mean “no app commands”**: existing resident apps can still be looked up/used.
- OEM/Qcom extensions overwrite/add `Enabled=1, LoadApp=1` entries. Omit these extension packages rather than deleting only MBNs; inventory already-staged extension matches before any later test.
- `FSListener=0` is parsed at `0x29208–21c`, stored at context `+0x81`, tested `0x1b454`. It disables only listener `0xa`, **not** RPMB `0x2000`, GP `0x7000`, generic SCM calls, or TA-load GP initialization.
- `OSDependencies` RPMB appears on PassThrough/EFI/InlineCrypto/WinSecApp and several extension services. Removing it changes readiness, **does not remove code or forbid calls**. Leave denial in data plane; do not fake a ready storage service.
- Master has additional RPMB power dependency: `EvtQueryDevicePowerRelations` hook `0x5d5c0` calls **`0x2af58` at `0x5d668`**; target created by `0x1c118`, reference appended to relation list `0x2b130–19c`. Not controlled by `FSListener`.
- `FileListenerPath`, `SfsListenerWaitTime`, `DeprecatedAPISupported`, `QseeLogBuffer`, `RegisterShmBridge` are not read-only storage switches. `qcsecapp\SfsDirCheck=0` skips a directory check/create, not secure persistence. `qcscm` INF exposes buffer/PEP settings, **no demonstrated PAS-only / no-provisioning switch**.

UNKNOWN end-to-end startup behavior when RPMB provider is absent. OBSERVED one callback refuses unready access; other automatic direct calls occur independently. A failed master/child start may block PIL_TZ too. Do not remove dependency and interpret Code0 as safety.

## 4. Feasible containment changes — proposals only, none applied

1. **Non-publication:** omit QCOM04DE/SCM0/TLOG nodes and all packages → removes this new Windows stack's activation surface, but supplies no PIL_TZ. Do not publish a fake AE/B GUID or claim fake success; qcpil needs a real query/request contract.
2. **Restricted publication:** retain only AE PassThrough; disable EFI/TPM/MSSEC/InlineCrypto/Invoke/SSG/DRM/biometric services, omit OEM/Qcom/QCListen/capsule; do not load qcsecapp unless proven necessary. Shrinks surface, **not sufficient**: master initialization, arbitrary AE calls and possible resident-TZ persistence remain.
3. **RPMB denial:** intercept OS service GUID `27447C21...` **before** its downstream target/call, or prevent RPMB post-open/registration `0x1af90`. Deny, never emulate success. Covers supplied Windows RPMB route; possible initialization failure/hang must be modeled. Leaf patches at `0x19740` **and** `0x18ab0` require correctly initialized failure responses; see two-level status caveat. This alone cannot stop TZ direct storage or a separate OS-service listener route.
4. **Other write-family denial:** suppress legacy+GP listeners and GP init `0xe418`; deny EFI setter `0x2dee8` including disconnect MOR and PPI; deny DRM provision/SRM helpers and SCM provisioning; prevent generic app load/invoke. These are concrete candidate patch points, **not a complete minimal cut** until indirect calls/lifecycle paths are closed.
5. **Actual secure-call allowlist:** enforce at every reachable low-level transport, not merely `0x1d1a0`, `0x2bcc8` or `0x2be10`; startup calls bypass those request wrappers. Deny legacy serialized ABI unless fully decoded; validate function id, arginfo, full payload, PAS=6, address overflow/overlap, approved WPSS reservation and lifecycle order. Reject all other apps/provisioning/rollback/fuse/storage calls and all unexpected listener continuations. Needed non-PAS queries/shared-memory setup require individual semantic review; **no safe numeric allowlist derived by this audit**.
6. **Preferred alternative:** small PAS6-only adapter providing the required TrEE contract to existing qcpil loader, or existing RAM-only UEFI deferred PIL path. Do not import generic TPM/DRM/firmware-update stack to obtain one interface. This is a design recommendation, not an implemented/validated replacement.

Offline verification before any device test: hash-pin input binaries; machine-check every changed byte/RVA and all executable sections; resolve direct, vtable, callback, OS-service and lifecycle paths to the actual storage/SMC sinks. Test denial response/status/lengths; model missing interface, timeout, suspend/teardown and malformed buffers. QEMU user-mode may emulate **the extracted/reimplemented logic with mocked SMC/storage sinks**, never issue real syscalls/SMCs from donor binaries. Assert zero sink calls for all disallowed operations and correct errors, not success. Verify one legitimate request only after payload/ABI is understood. No patched binary created here; signing/CFG/PAC/unwind correctness is additional work.

## 5. What is required merely to expose PIL_TZ?

OBSERVED package contract:

- `QcTrEE.inf:38,72–76`: **ACPI QCOM04DE**, boot-start SYS; dependencies **WindowsTrustedRT, WindowsTrustedRTProxy, fastfat**. Driver AddDevice `0x27e10` hands master device to the class extension with callbacks table **`0x598a0`**. Prepare `0x288d0` parses resources/boot handoff, defaults storage type UFS `0xfa` (`0x289fc`, invalid handoff also forces UFS); connect `0x295f0` performs real TZ initialization. Supplying only an HID/Enabled key is not enough.
- Donor GPIO/TCMA/TCML values are **not Garnet resources**. Exact Garnet secure environment handoff/interrupt/shared-memory requirements remain UNKNOWN; blind donor transplantation is not justified.
- AE PassThrough GUID maps to callback table `0x59780` via `0x2a418–43c`. This is supplied through WindowsTrustedRT service enumeration, **not qcscm publishing AE**. Base service declares RPMB OSDependency; master also has RPMB target/power relation.
- `qcscm.inf:40,81–99`: **QCOM04DD**, system-start, KMDF1.33; target configuration `0x9400` consumes AE. `SCMF.bin` is **269-byte PEP/BSRC-like resource data**, not executable firmware: names `\_SB.SCM0`, `/arc/client/rail_cx`. Correct SCM0/PEP integration needed; actual minimum dependency for qcpil remains unproven.
- `qcsecapp`: QCOM0AE3, KMDF1.33; publishes TZapps OS service after directory readiness, not identified as the missing second qcpil provider.
- Previous qcpil evidence is owned by `WIFI_WPSS_PARENT.md:144–159`: AE **and** **`{B726CD96-88C9-4562-AF45-45DD2B96E32E}`** arrivals gate PIL_TZ, plus standard TrEE query `{D10DD1FE-E9E1-431D-AA2E-EC5AAFEE269B}` / readiness. **B publisher still UNKNOWN.** B GUID bytes absent in all three audited SYS images; WindowsTrustedRT-class-extension hypothesis is not proved.

UNKNOWN whether qcscm is required at all for the two qcpil arrivals. Do not install it simply because its name contains SCM. Minimum useful deliverable is real AE/B publication, successful standard-interface query and compatible request/lifecycle handling with persistent paths denied. GUID arrival/driver Loaded/Code0 alone proves none of that.

## 6. Phased go/no-go plan under the Android-preservation criterion

**These are future gates, not actions performed/authorized by this offline task.** A passing Android boot is regression evidence, not proof that hidden irreversible counters never changed. No health test can undo a provisioned key, fuse or rollback counter.

| Phase | Work / evidence | GO gate; otherwise STOP |
|---|---|---|
| 0 — finish offline proof | Identify B publisher and exact 23H2 WindowsTrustedRT RPMB transport; close all indirect/lifecycle paths; decide restricted stock versus PAS-only adapter. Obtain resident Garnet TZ semantics for permitted calls; classify capsule independently and exclude it. | Finite reviewed call/argument allowlist, complete storage/provision denial, offline negative tests; **currently NO-GO** |
| 1 — Android baseline | With user/device approval later: ordinary stock Android boot; user verifies existing PIN/password unlock after boot, existing encrypted files/apps readable, existing fingerprint unlock, existing DRM playback. Read-only collect slot/build/boot/security properties, relevant boot/vold/keystore/gatekeeper/biometric errors and service availability; keep private. | Baseline healthy, exact stock build/slot known, existing USB fallback intact; do not proceed with unexplained pre-existing faults |
| 2 — inert Windows provider | One variable: isolated provider/adapter with all SMC/storage sinks denied, **no PAS**, no OEM/Qcom/firmware package. Inspect actual AE/B/query lifecycle and denial logs; publication/readiness may legitimately fail while required queries remain denied. Never fake success to force the gate. Later normal reboot, teardown/suspend/resume tested separately only when no dump pending. | No permitted path escapes deny fence; no unexpected target, provision, persistent call or invalid memory; repeat baseline Android checks after each lifecycle class |
| 3 — necessary queries only | Enable only individually reviewed readonly/volatile initialization queries; log complete ids/arginfo/validated buffer metadata without secrets. USB backing-file writes only if proven isolated. | Matched expected bounded trace; no persistence request/opaque fallback; Android health unchanged. Unknown call/listener → deny+STOP, not “allow to see what happens” |
| 4 — PAS6 WPSS only | One approved action at a time: metadata/segments preparation, then separately authentication/start; only Garnet firmware and reserved memory, no generic app loading or SSR. | Both host allowlist and TZ-side no-persistence rationale established for each action; Android checks after each materially new call/lifecycle; no-progress rule still applies |
| 5 — lifecycle / release | Cold return to Android, clean Windows shutdown/restart, allowed standby/resume and fallback-image recovery; hashes/configuration reproduce audited closure. Publish last with explicit user approval; never redistribute patched Qualcomm binaries. | Existing Android data/credentials/biometrics/DRM intact, no unexpected secure-state errors, no unresolved permanent-impact route. Tests cannot substitute for Phase0 proof |

Health checks must **not** enroll/delete biometrics, reset PIN/keystore/TPM, reprovision Widevine/HDCP, unlock/relock bootloader, change slots, flash/restore partitions, mount extra filesystems, or probe RPMB by a write. No qfprom/nvmem read; no Android `adb push`; existing project read-only Android procedure applies. “Recoverable by factory reset” **fails** preservation of existing userdata. No automatic repair on discrepancy: stop, preserve private evidence, identify cause before any next write.

## Remaining blockers / effort

- **Hard blockers:** B identity/contract; WindowsTrustedRT RPMB downstream implementation and absent-provider/fallback behavior; full indirect/lifecycle call closure; resident Garnet TZ/app semantics for storage/fuses/rollback; correct Garnet resources. Supplied donor packages alone cannot resolve the last semantic guarantee.
- **Estimate, not commitment:** ~2–4 focused engineer-days for Windows-side RE/closure and a reviewed denial/allowlist design; another ~2–5 days for a minimal adapter plus offline ABI/error/lifecycle harness, depending on B/TrEE contract. Device gates add several separate boots/sessions. Full generic PIL_TZ replacement remains days–weeks. Absolute “Android always survives” cannot be certified by a fixed-duration soak or by these host binaries without secure-world assurance.
