/* Host test of XhcPollPortStatusChange in the patched XhciSched.c: real code, only the slot commands are fake.
   Build and run: tools/pc/xhci_test.sh */
#include "Xhci.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CHECK(x) do { if (!(x)) { printf ("xhci_test.c:%d: %s\n", __LINE__, #x); exit (1); } } while (0)
#define CONN  (USB_PORT_STAT_CONNECTION | USB_PORT_STAT_ENABLE | USB_PORT_STAT_HIGH_SPEED)
#define CRST  USB_PORT_STAT_C_RESET
#define CCON  USB_PORT_STAT_C_CONNECTION

static USB_XHCI_INSTANCE *x;
static int inits, disables, stalls;
static USB_DEV_ROUTE route;
static UINT8 speed;
static EFI_STATUS result;

EFI_STATUS EFIAPI XhcInitializeDeviceSlot (USB_XHCI_INSTANCE *Xhc, USB_DEV_ROUTE Parent, UINT16 Port, USB_DEV_ROUTE Route, UINT8 Speed)
{ inits++; route = Route; speed = Speed; return result; }
EFI_STATUS EFIAPI XhcInitializeDeviceSlot64 (USB_XHCI_INSTANCE *Xhc, USB_DEV_ROUTE Parent, UINT16 Port, USB_DEV_ROUTE Route, UINT8 Speed)
{ return XhcInitializeDeviceSlot (Xhc, Parent, Port, Route, Speed); }
EFI_STATUS EFIAPI XhcDisableSlotCmd (USB_XHCI_INSTANCE *Xhc, UINT8 SlotId)
{ disables++; Xhc->UsbDevContext[SlotId].Enabled = FALSE; return EFI_SUCCESS; }
EFI_STATUS EFIAPI XhcDisableSlotCmd64 (USB_XHCI_INSTANCE *Xhc, UINT8 SlotId) { return XhcDisableSlotCmd (Xhc, SlotId); }

BOOLEAN EFIAPI DebugPrintEnabled (void) { return FALSE; }
BOOLEAN EFIAPI DebugPrintLevelEnabled (CONST UINTN Level) { return FALSE; }
BOOLEAN EFIAPI DebugAssertEnabled (void) { return TRUE; }
void EFIAPI DebugAssert (CONST CHAR8 *File, UINTN Line, CONST CHAR8 *What) { printf ("ASSERT %s:%d %s\n", File, (int)Line, What); exit (1); }
static EFI_STATUS EFIAPI stall (UINTN Us) { stalls++; return EFI_SUCCESS; }
static EFI_BOOT_SERVICES bs = { .Stall = stall };
EFI_BOOT_SERVICES *gBS = &bs;

static USB_DEV_ROUTE at (UINT32 string, UINT32 root, UINT32 tier)
{ USB_DEV_ROUTE r; r.Dword = 0; r.Route.RouteString = string; r.Route.RootPortNum = root; r.Route.TierNum = tier; return r; }
static void slot (UINT8 id, USB_DEV_ROUTE r, UINT8 hw, UINT8 bus)
{ x->UsbDevContext[id].Enabled = TRUE; x->UsbDevContext[id].SlotId = id; x->UsbDevContext[id].RouteString = r;
  x->UsbDevContext[id].XhciDevAddr = hw; x->UsbDevContext[id].BusDevAddr = bus; }
static void reset (void) { memset (x, 0, sizeof *x); inits = disables = stalls = 0; route.Dword = 0; result = EFI_SUCCESS; }
static EFI_STATUS poll (USB_DEV_ROUTE parent, UINT8 port, UINT16 status, UINT16 change)
{ EFI_USB_PORT_STATUS s = { status, change }; return XhcPollPortStatusChange (x, parent, port, &s); }
static void pend (USB_DEV_ROUTE r) { x->PendValid = TRUE; x->PendRoute = r; }

int main (void)
{
  USB_DEV_ROUTE none = at (0, 0, 0), hub = at (0, 1, 1);
  x = malloc (sizeof *x);

  /* Device on the root port: slot created and remembered for SET_ADDRESS. */
  reset ();
  CHECK (poll (none, 0, CONN, CRST) == EFI_SUCCESS && inits == 1 && route.Dword == at (0, 1, 1).Dword);
  CHECK (speed == EFI_USB_SPEED_HIGH && x->PendValid && x->PendRoute.Dword == route.Dword);
  CHECK (poll (none, 0, CONN, 0) == EFI_SUCCESS && inits == 1); /* no change: nothing to do */

  /* Behind a hub: ports 14 and 15 must not share a route (patch 0020). */
  reset (); poll (hub, 14, CONN, CRST); CHECK (route.Dword == at (14, 1, 2).Dword);
  reset (); poll (hub, 15, CONN, CRST); CHECK (route.Dword == at (15, 1, 2).Dword);
  reset (); poll (at (3, 1, 2), 2, CONN, CRST); CHECK (route.Dword == at (0x23, 1, 3).Dword);
  reset (); CHECK (poll (at (0x11111, 1, 6), 1, CONN, CRST) == EFI_UNSUPPORTED && inits == 0);

  /* Retries: only for errors that can go away. */
  reset (); result = EFI_DEVICE_ERROR; poll (none, 0, CONN, CRST); CHECK (inits == XHC_INIT_DEVICE_SLOT_RETRIES + 1 && stalls == XHC_INIT_DEVICE_SLOT_RETRIES);
  reset (); result = EFI_TIMEOUT; poll (none, 0, CONN, CRST); CHECK (inits == XHC_INIT_DEVICE_SLOT_RETRIES + 1);
  reset (); result = EFI_OUT_OF_RESOURCES; poll (none, 0, CONN, CRST); CHECK (inits == 1 && stalls == 0);
  reset (); result = EFI_NOT_FOUND; poll (none, 0, CONN, CRST); CHECK (inits == 1 && stalls == 0);

  /* A stray change keeps a slot that waits for SET_ADDRESS; a reset or an addressed device does not. */
  reset (); slot (1, hub, 1, 0); poll (none, 0, CONN, CCON); CHECK (disables == 0 && inits == 0);
  reset (); slot (1, hub, 1, 0); poll (none, 0, CONN, CRST); CHECK (disables == 1 && inits == 1);
  reset (); slot (1, hub, 1, 5); poll (none, 0, CONN, CCON); CHECK (disables == 1);
  reset (); slot (1, hub, 1, 0); poll (none, 0, 0, CCON); CHECK (disables == 1 && inits == 0);

  /* Unplugging forgets the pending device on that branch only. */
  reset (); pend (at (0x23, 1, 3)); poll (none, 0, 0, 0); CHECK (!x->PendValid);
  reset (); pend (at (0x23, 1, 3)); poll (hub, 3, 0, 0); CHECK (!x->PendValid);
  reset (); pend (at (0x23, 1, 3)); poll (hub, 4, 0, 0); CHECK (x->PendValid);
  reset (); pend (at (0x23, 1, 3)); poll (none, 1, 0, 0); CHECK (x->PendValid);
  reset (); x->RootResetValid = TRUE; poll (none, 0, 0, 0); CHECK (!x->RootResetValid);
  reset (); x->RootResetValid = TRUE; x->RootResetPort = 1; poll (none, 0, 0, 0); CHECK (x->RootResetValid);

  puts ("xhci_test: OK");
  return 0;
}
