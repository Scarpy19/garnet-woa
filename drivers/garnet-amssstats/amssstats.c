/* Minimal \Device\AMSSStats for qcwlan7180 (normally provided by qcsubsys7180).
 * IOCTL 0x81290800: in = {GUID id; u64 size, low, high, boundary; u32 cache} (0x38),
 * out = 8-byte kernel VA of a provider-owned buffer. We always return NULL:
 * the miniport then allocates its own aux buffer and skips the state block; MSA
 * comes from the third _CRS memory entry. See docs/informes/WIFI_WCN399X_PLAN.md.
 *
 * v2: synchronous WPSS START from DriverEntry, diagnostics persisted in
 * Parameters of the service key; one 5 s retry in a system thread.
 * DISCARDED 2026-12-08 (user): the START/shim route is dropped, but the
 * GarnetAmssStats service stays on the phone (qcwlan7180 uses \Device\AMSSStats).
 * v1 source is not available; this v2 source is kept as reference only and
 * amssstats.v2.sys was deleted. Note: docs/archive/informes/WIFI_SHIM_START.md. */
#include <ntddk.h>

#define AMSS_IOCTL 0x81290800u
#define WPSS_GUID {0x78b05ac2, 0x49ea, 0x47ac, {0x93,0x71,0xda,0x1e,0xe9,0x72,0x00,0x01}}
#define WPSS_STATE_STARTED 0x54525453u /* SIGNATURE_32('S','T','R','T') */

/* Same ABI as UEFI WPSS_STATUS (WpssPrepare.h): 96 bytes. */
typedef struct {
    ULONG Version;
    ULONG State;
    ULONGLONG Counter;
    ULONGLONG PrepareStatus;
    ULONGLONG InitStatus;
    ULONGLONG MemStatus;
    LONGLONG InitPas;
    LONGLONG MemPas;
    ULONGLONG MetadataPhysical;
    ULONGLONG StartStatus;
    LONGLONG StartSmc;
    LONGLONG StartPas;
    ULONGLONG StartAttempts;
} WPSS_STATUS;
C_ASSERT(sizeof(WPSS_STATUS) == 96);

typedef struct {
    NTSTATUS SetStatus;
    NTSTATUS GetStatus;
    ULONG Attrs;
    ULONG Length;
    WPSS_STATUS Status;
} WPSS_RESULT;

static WCHAR g_regPathBuf[512];
static UNICODE_STRING g_regPath;
static PETHREAD g_retryThread;

static WPSS_RESULT wpss_round(VOID) {
    UNICODE_STRING commandName = RTL_CONSTANT_STRING(L"GarnetWpssCommand");
    UNICODE_STRING statusName = RTL_CONSTANT_STRING(L"GarnetWpssStatus");
    GUID vendor = WPSS_GUID;
    UCHAR command[16] = {2,0,0,0, 0x10,0,0,0, 'S','T','A','R','T',0,0,0};
    WPSS_RESULT r;

    RtlZeroMemory(&r, sizeof(r));
    r.Length = sizeof(r.Status);
    r.SetStatus = ExSetFirmwareEnvironmentVariable(
        &commandName, &vendor, command, sizeof(command), 7);
    r.GetStatus = ExGetFirmwareEnvironmentVariable(
        &statusName, &vendor, &r.Status, &r.Length, &r.Attrs);
    return r;
}

static BOOLEAN wpss_started(WPSS_RESULT *r) {
    return NT_SUCCESS(r->GetStatus) && (r->Status.State == WPSS_STATE_STARTED);
}

/* Open (create if needed) Parameters under the service key. */
static HANDLE open_params(VOID) {
    WCHAR path[600];
    UNICODE_STRING name;
    OBJECT_ATTRIBUTES oa;
    HANDLE key = NULL;
    ULONG disposition = 0;
    ULONG length;

    if (g_regPath.Buffer == NULL) return NULL;
    length = g_regPath.Length + (ULONG)(sizeof(L"\\Parameters") - sizeof(WCHAR));
    if (length > sizeof(path) - sizeof(WCHAR)) return NULL;
    RtlCopyMemory(path, g_regPath.Buffer, g_regPath.Length);
    RtlCopyMemory((PUCHAR)path + g_regPath.Length, L"\\Parameters", sizeof(L"\\Parameters"));
    name.Buffer = path;
    name.Length = (USHORT)length;
    name.MaximumLength = (USHORT)(length + sizeof(WCHAR));
    InitializeObjectAttributes(&oa, &name,
                               OBJ_CASE_INSENSITIVE | OBJ_KERNEL_HANDLE, NULL, NULL);
    if (!NT_SUCCESS(ZwCreateKey(&key, KEY_ALL_ACCESS, &oa, 0, NULL,
                                REG_OPTION_NON_VOLATILE, &disposition)))
        return NULL;
    return key;
}

static VOID put_value(HANDLE key, PCWSTR name, ULONG type, PVOID data, ULONG size) {
    UNICODE_STRING n;

    RtlInitUnicodeString(&n, name);
    ZwSetValueKey(key, &n, 0, type, data, size);
}

static VOID persist(ULONG phase, WPSS_RESULT *r) {
    HANDLE key = open_params();
    ULONG length = NT_SUCCESS(r->GetStatus) ? r->Length : 0;

    if (key == NULL) return;
    if (length > sizeof(r->Status)) length = sizeof(r->Status);
    if (phase == 1) {
        ULONG version = 2;
        put_value(key, L"ShimVersion", REG_DWORD, &version, sizeof(version));
        put_value(key, L"SetStatus", REG_DWORD, &r->SetStatus, sizeof(ULONG));
        put_value(key, L"GetStatus", REG_DWORD, &r->GetStatus, sizeof(ULONG));
        put_value(key, L"WpssStatus", REG_BINARY, &r->Status, length);
        put_value(key, L"GetAttrs", REG_DWORD, &r->Attrs, sizeof(ULONG));
    } else {
        put_value(key, L"RetrySetStatus", REG_DWORD, &r->SetStatus, sizeof(ULONG));
        put_value(key, L"RetryGetStatus", REG_DWORD, &r->GetStatus, sizeof(ULONG));
        put_value(key, L"RetryWpssStatus", REG_BINARY, &r->Status, length);
        put_value(key, L"RetryGetAttrs", REG_DWORD, &r->Attrs, sizeof(ULONG));
    }
    put_value(key, L"Phase", REG_DWORD, &phase, sizeof(phase));
    ZwClose(key);
}

static VOID retry_thread(PVOID context) {
    LARGE_INTEGER delay;
    WPSS_RESULT r;

    UNREFERENCED_PARAMETER(context);
    delay.QuadPart = -50000000LL; /* 5 s */
    KeDelayExecutionThread(KernelMode, FALSE, &delay);
    r = wpss_round();
    persist(2, &r);
    PsTerminateSystemThread(STATUS_SUCCESS);
}

static NTSTATUS complete(PIRP irp, NTSTATUS status, ULONG_PTR info) {
    irp->IoStatus.Status = status;
    irp->IoStatus.Information = info;
    IoCompleteRequest(irp, IO_NO_INCREMENT);
    return status;
}
static NTSTATUS open_close(PDEVICE_OBJECT dev, PIRP irp) {
    UNREFERENCED_PARAMETER(dev);
    return complete(irp, STATUS_SUCCESS, 0);
}
static NTSTATUS ioctl(PDEVICE_OBJECT dev, PIRP irp) {
    PIO_STACK_LOCATION s = IoGetCurrentIrpStackLocation(irp);
    UNREFERENCED_PARAMETER(dev);
    if (irp->RequestorMode != KernelMode ||
        s->Parameters.DeviceIoControl.IoControlCode != AMSS_IOCTL ||
        s->Parameters.DeviceIoControl.InputBufferLength < 0x38 ||
        s->Parameters.DeviceIoControl.OutputBufferLength < sizeof(ULONG64))
        return complete(irp, STATUS_INVALID_DEVICE_REQUEST, 0);
    *(PULONG64)irp->AssociatedIrp.SystemBuffer = 0;
    return complete(irp, STATUS_SUCCESS, sizeof(ULONG64));
}
static VOID unload(PDRIVER_OBJECT driver) {
    if (g_retryThread != NULL) {
        KeWaitForSingleObject(g_retryThread, Executive, KernelMode, FALSE, NULL);
        ObDereferenceObject(g_retryThread);
        g_retryThread = NULL;
    }
    IoDeleteDevice(driver->DeviceObject);
}
NTSTATUS DriverEntry(PDRIVER_OBJECT driver, PUNICODE_STRING registry) {
    UNICODE_STRING name = RTL_CONSTANT_STRING(L"\\Device\\AMSSStats");
    PDEVICE_OBJECT device;
    WPSS_RESULT r;
    NTSTATUS st;

    if (registry != NULL &&
        registry->Length <= sizeof(g_regPathBuf) - sizeof(L"\\Parameters")) {
        RtlCopyMemory(g_regPathBuf, registry->Buffer, registry->Length);
        g_regPath.Buffer = g_regPathBuf;
        g_regPath.Length = registry->Length;
        g_regPath.MaximumLength =
            (USHORT)(registry->Length + sizeof(L"\\Parameters"));
    }

    r = wpss_round();
    persist(1, &r);

    st = IoCreateDevice(driver, 0, &name, FILE_DEVICE_UNKNOWN,
                        FILE_DEVICE_SECURE_OPEN, FALSE, &device);
    if (!NT_SUCCESS(st)) return st;
    driver->MajorFunction[IRP_MJ_CREATE] = open_close;
    driver->MajorFunction[IRP_MJ_CLOSE] = open_close;
    driver->MajorFunction[IRP_MJ_CLEANUP] = open_close;
    driver->MajorFunction[IRP_MJ_DEVICE_CONTROL] = ioctl;
    driver->DriverUnload = unload;
    device->Flags &= ~DO_DEVICE_INITIALIZING;

    if (!NT_SUCCESS(r.SetStatus) || !wpss_started(&r)) {
        HANDLE thread = NULL;
        st = PsCreateSystemThread(&thread, THREAD_ALL_ACCESS, NULL, NULL, NULL,
                                  retry_thread, NULL);
        if (NT_SUCCESS(st)) {
            ObReferenceObjectByHandle(thread, THREAD_ALL_ACCESS, NULL, KernelMode,
                                      (PVOID *)&g_retryThread, NULL);
            ZwClose(thread);
        }
    }
    return STATUS_SUCCESS;
}
