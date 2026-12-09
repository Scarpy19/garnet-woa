/* Legacy SMP2P 0x268/0x269 uses qcGLINK GetEx unchanged.
 * G81 adds one read-only mapping: reserved GD RAM [0xC1000000,+0x8000).
 * No user-selected mapping. See docs/informes/WIFI_SMP2P_PROBE.md. */
#include <ntddk.h>

#define GET_ITEM CTL_CODE(FILE_DEVICE_UNKNOWN, 0x801, METHOD_BUFFERED, FILE_READ_DATA)
#define MAX_COPY 4096u
#define GD_READ CTL_CODE(FILE_DEVICE_UNKNOWN, 0x802, METHOD_BUFFERED, FILE_READ_DATA)
#define GD_LOG_BASE 0xC1000000ULL
#define GD_LOG_SIZE 0x8000u
#define GD_SIGNATURE 0x4744555047313847ULL

/* G81 reserved RAM only. No user-controlled address, no register mappings/writes. */
static NTSTATUS gd_read(PIRP irp, PIO_STACK_LOCATION s) {
    PHYSICAL_ADDRESS address;
    PVOID mapping;
    ULONG *header;
    NTSTATUS st = STATUS_DATA_ERROR;
    if (s->Parameters.DeviceIoControl.InputBufferLength != 0 ||
        s->Parameters.DeviceIoControl.OutputBufferLength != GD_LOG_SIZE ||
        !irp->AssociatedIrp.SystemBuffer)
        return STATUS_INVALID_PARAMETER;
    address.QuadPart = GD_LOG_BASE;
    mapping = MmMapIoSpaceEx(address, GD_LOG_SIZE, PAGE_READONLY);
    if (!mapping) return STATUS_INSUFFICIENT_RESOURCES;
    header = (ULONG *)mapping;
    if (*(volatile ULONGLONG *)mapping == GD_SIGNATURE &&
        header[2] == 1 && header[3] == GD_LOG_SIZE &&
        header[4] >= 128 && header[4] <= GD_LOG_SIZE &&
        header[6] <= (GD_LOG_SIZE - 128) / 24 &&
        header[4] == 128 + header[6] * 24 &&
        *(ULONGLONG *)(header + 10) == GD_LOG_BASE) {
        RtlCopyMemory(irp->AssociatedIrp.SystemBuffer, mapping, GD_LOG_SIZE);
        st = STATUS_SUCCESS;
    }
    MmUnmapIoSpace(mapping, GD_LOG_SIZE);
    return st;
}

static const GUID GlinkClass = { 0xf9d15453, 0x8335, 0x434c, { 0xaa, 0x72, 0xfc, 0xd9, 0x25, 0xf1, 0x35, 0xf3 } };
static const GUID SmemIface  = { 0x54415e20, 0x5fc4, 0x4938, { 0x89, 0x58, 0x31, 0x96, 0x6f, 0x44, 0x1c, 0x63 } };

typedef struct { ULONG host, item, size, pad0; PULONG addr; ULONG flags, pad1; } SMEM_REQ;
C_ASSERT(sizeof(SMEM_REQ) == 32);
typedef struct { INTERFACE hdr; PVOID fn[6]; } SMEM_IF;
C_ASSERT(sizeof(SMEM_IF) == 0x50);
C_ASSERT(FIELD_OFFSET(SMEM_IF, fn[5]) == 0x48);
typedef int (*GET_EX)(SMEM_REQ *);
typedef struct { LONG result; ULONG size, copied, reserved; } REPLY;

static UNICODE_STRING linkname = RTL_CONSTANT_STRING(L"\\DosDevices\\GarnetSmem");

static NTSTATUS complete(PIRP irp, NTSTATUS status, ULONG_PTR size) {
    irp->IoStatus.Status = status;
    irp->IoStatus.Information = size;
    IoCompleteRequest(irp, IO_NO_INCREMENT);
    return status;
}
static NTSTATUS open_close(PDEVICE_OBJECT dev, PIRP irp) {
    UNREFERENCED_PARAMETER(dev);
    if (IoGetCurrentIrpStackLocation(irp)->MajorFunction == IRP_MJ_CREATE &&
        !SeSinglePrivilegeCheck(RtlConvertLongToLuid(SE_DEBUG_PRIVILEGE), irp->RequestorMode))
        return complete(irp, STATUS_PRIVILEGE_NOT_HELD, 0);
    return complete(irp, STATUS_SUCCESS, 0);
}
static NTSTATUS query_interface(PDEVICE_OBJECT top, SMEM_IF *iface) {
    KEVENT event;
    IO_STATUS_BLOCK iosb;
    PIO_STACK_LOCATION s;
    PIRP irp;
    NTSTATUS st;
    KeInitializeEvent(&event, NotificationEvent, FALSE);
    irp = IoBuildSynchronousFsdRequest(IRP_MJ_PNP, top, NULL, 0, NULL, &event, &iosb);
    if (!irp) return STATUS_INSUFFICIENT_RESOURCES;
    irp->IoStatus.Status = STATUS_NOT_SUPPORTED;
    s = IoGetNextIrpStackLocation(irp);
    s->MinorFunction = IRP_MN_QUERY_INTERFACE;
    s->Parameters.QueryInterface.InterfaceType = &SmemIface;
    s->Parameters.QueryInterface.Size = sizeof(*iface);
    s->Parameters.QueryInterface.Version = 1;
    s->Parameters.QueryInterface.Interface = &iface->hdr;
    s->Parameters.QueryInterface.InterfaceSpecificData = NULL;
    st = IoCallDriver(top, irp);
    if (st == STATUS_PENDING) {
        KeWaitForSingleObject(&event, Executive, KernelMode, FALSE, NULL);
        st = iosb.Status;
    }
    return st;
}
static NTSTATUS get_item(ULONG item, REPLY *reply, PULONG data, ULONG room) {
    PWSTR list = NULL;
    UNICODE_STRING name;
    PFILE_OBJECT file;
    PDEVICE_OBJECT dev, top;
    SMEM_IF iface;
    SMEM_REQ req;
    ULONG i, n;
    NTSTATUS st = IoGetDeviceInterfaces(&GlinkClass, NULL, 0, &list);
    if (!NT_SUCCESS(st)) return st;
    if (!*list) { ExFreePool(list); return STATUS_NOT_FOUND; }
    RtlInitUnicodeString(&name, list);
    st = IoGetDeviceObjectPointer(&name, FILE_READ_ATTRIBUTES, &file, &dev);
    ExFreePool(list);
    if (!NT_SUCCESS(st)) return st;
    top = IoGetAttachedDeviceReference(dev);
    RtlZeroMemory(&iface, sizeof(iface));
    st = query_interface(top, &iface);
    if (NT_SUCCESS(st)) {
        if (iface.hdr.Size != sizeof(iface) || !iface.fn[5]) {
            st = STATUS_REVISION_MISMATCH;
        } else {
            RtlZeroMemory(&req, sizeof(req));
            req.host = 13;
            req.item = item;
            req.flags = 0x40000000; /* no legacy/global fallback */
            reply->result = ((GET_EX)iface.fn[5])(&req);
            if (!reply->result && req.addr && !((ULONG_PTR)req.addr & 3)) {
                reply->size = req.size;
                n = min(min(req.size, MAX_COPY), room) & ~3u;
                for (i = 0; i < n / 4; i++) data[i] = READ_REGISTER_ULONG(req.addr + i);
                reply->copied = n;
            }
        }
        if (iface.hdr.InterfaceDereference) iface.hdr.InterfaceDereference(iface.hdr.Context);
    }
    ObDereferenceObject(top);
    ObDereferenceObject(file);
    return st;
}
static NTSTATUS ioctl(PDEVICE_OBJECT dev, PIRP irp) {
    PIO_STACK_LOCATION s = IoGetCurrentIrpStackLocation(irp);
    ULONG item, outlen = s->Parameters.DeviceIoControl.OutputBufferLength;
    REPLY *reply = (REPLY *)irp->AssociatedIrp.SystemBuffer;
    NTSTATUS st;
    UNREFERENCED_PARAMETER(dev);
    if (s->Parameters.DeviceIoControl.IoControlCode == GD_READ) {
        st = gd_read(irp, s);
        return complete(irp, st, NT_SUCCESS(st) ? GD_LOG_SIZE : 0);
    }
    if (s->Parameters.DeviceIoControl.IoControlCode != GET_ITEM ||
        s->Parameters.DeviceIoControl.InputBufferLength != sizeof(item) ||
        !reply || outlen < sizeof(*reply) + 344) /* user IOCTL: PASSIVE_LEVEL */
        return complete(irp, STATUS_INVALID_PARAMETER, 0);
    item = *(PULONG)reply;
    if (item != 0x268 && item != 0x269) return complete(irp, STATUS_INVALID_PARAMETER, 0);
    RtlZeroMemory(reply, outlen);
    st = get_item(item, reply, (PULONG)(reply + 1), outlen - sizeof(*reply));
    return complete(irp, st, NT_SUCCESS(st) ? sizeof(*reply) + reply->copied : 0);
}
static VOID unload(PDRIVER_OBJECT driver) {
    IoDeleteSymbolicLink(&linkname);
    IoDeleteDevice(driver->DeviceObject);
}
NTSTATUS DriverEntry(PDRIVER_OBJECT driver, PUNICODE_STRING registry) {
    UNICODE_STRING name = RTL_CONSTANT_STRING(L"\\Device\\GarnetSmem");
    PDEVICE_OBJECT device;
    NTSTATUS st;
    UNREFERENCED_PARAMETER(registry);
    st = IoCreateDevice(driver, 0, &name, FILE_DEVICE_UNKNOWN,
                        FILE_DEVICE_SECURE_OPEN, FALSE, &device);
    if (!NT_SUCCESS(st)) return st;
    st = IoCreateSymbolicLink(&linkname, &name);
    if (!NT_SUCCESS(st)) { IoDeleteDevice(device); return st; }
    driver->MajorFunction[IRP_MJ_CREATE] = open_close;
    driver->MajorFunction[IRP_MJ_CLOSE] = open_close;
    driver->MajorFunction[IRP_MJ_DEVICE_CONTROL] = ioctl;
    driver->DriverUnload = unload;
    device->Flags &= ~DO_DEVICE_INITIALIZING;
    return STATUS_SUCCESS;
}
