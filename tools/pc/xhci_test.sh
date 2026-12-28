#!/bin/bash
# Host test of the patched xHCI port logic, then against broken copies. Offline, a few seconds; the checkout is only read.
# Usage: tools/pc/xhci_test.sh [Mu-Silicium checkout]
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd)
X=$(cd "${1:-$D/../../sources/g109-clean}" && pwd)/Mu_Basecore
S=$X/MdeModulePkg/Bus/Pci/XhciDxe
O=$(mktemp -d "${TMPDIR:-/tmp}/xhcitest.XXXXXX")
trap 'rm -rf "$O"' EXIT
printf '#include <Uefi.h>\n#include <Library/PcdLib.h>\nextern CHAR8 *gEfiCallerBaseName;\n' >"$O/AutoGen.h"
CC=(clang -std=gnu11 -fshort-wchar -fms-extensions -funsigned-char -O0 -g -w -fPIC -ffunction-sections
   -include "$O/AutoGen.h" "-I$X/MdePkg/Include" "-I$X/MdePkg/Include/X64" "-I$X/MdeModulePkg/Include" "-I$S")
"${CC[@]}" -c "$D/xhci_test.c" -o "$O/test.o"
run() { # source: the fake slot commands of the test replace the real ones
   "${CC[@]}" -c "$1" -o "$O/s.o" && objcopy --weaken "$O/s.o" || return 2
   # Only the port logic is kept; what the discarded code needs may stay undefined.
   clang -Wl,--gc-sections -Wl,--unresolved-symbols=ignore-all -no-pie "$O/test.o" "$O/s.o" -o "$O/t" || return 2
   timeout 10 "$O/t"
}
run "$S/XhciSched.c"
mutant() { # name, sed expression
   sed "$2" "$S/XhciSched.c" >"$O/m.c"
   ! cmp -s "$S/XhciSched.c" "$O/m.c" || { echo "mutant '$1' did not apply"; exit 1; }
   local r=0; run "$O/m.c" >"$O/out" 2>&1 || r=$?
   [ $r -eq 1 ] || { echo "mutant '$1' survived or did not build ($r)"; tail -3 "$O/out"; exit 1; }
   echo "mutant '$1' caught: $(head -1 "$O/out" | cut -c1-110)"
}
mutant 'hub port 14 as 15' 's/if (Port < 15) {/if (Port < 14) {/'
mutant 'tier limit missing' 's/ParentRouteChart.Route.TierNum >= 6/0/'
mutant 'stray change drops the slot' 's/(Xhc->UsbDevContext\[SlotId\].BusDevAddr == 0))/0)/'
mutant 'pending route not remembered' 's/Xhc->PendRoute       = RouteChart;/;/'
mutant 'other branch forgets it' 's/((Xhc->PendRoute.Route.RouteString & RouteMask) == RouteChart.Route.RouteString))/1)/'
mutant 'timeout not retried' 's/while ((Status != EFI_SUCCESS) &&/while ((Status == EFI_DEVICE_ERROR) \&\&/'
