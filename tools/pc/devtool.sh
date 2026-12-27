#!/bin/bash
# External development tools on the phone, one command. Tools live in C:\garnet-tools; nothing is installed.
#   devtool.sh setup                                  copy or refresh the folder (sources: docs/informes/DEV_TOOLING.md)
#   devtool.sh OUT cts CASES.list                     Vulkan CTS, one case per line; prints totals and failed cases
#   devtool.sh OUT validate|capture|hang|frames|debug|pix EXE [ARGS] [SECONDS]   EXE = full path on the phone
#   devtool.sh OUT replay FILE.gfxr [FRAME]           screenshot of a frame of a capture (path on the phone)
# OUT: new folder on the PC. EXE stays open at most SECONDS (10).
set -euo pipefail
cd "$(dirname "$0")/../.."; T=${T:-garnet}; S="ssh -o BatchMode=yes $T"; ps1=C:/garnet-tools/devtool.ps1; umask 077
case ${1:-} in setup | '') ;; *) out=$1; tool=${2:?tool}; what=${3:?list or program}; [ ! -e "$out" ] || { echo "exists: $out"; exit 1; } ;; esac
[ -n "${1:-}" ] || { sed -n '2,8p' "$0"; exit 1; }
lock=/tmp/opencode/chain97.sh; st=drivers/garnet-wddm/phone/phone-status.sh # the maintainer's sessions see a running chainNN.sh as BUSY
if [ -z "${DEVTOOL_LOCKED:-}" ] && [ -f $st ]; then
    [ ! -e $lock ] || { echo "phone busy: $lock"; exit 4; }
    bash $st | grep -q '^FREE' || { echo 'phone busy'; exit 4; }
    trap 'rm -f $lock' EXIT; printf 'DEVTOOL_LOCKED=1 bash "$@"\n' > $lock; bash $lock "$PWD/tools/pc/devtool.sh" "$@"; exit
fi
if [ "$1" = setup ]; then
    d=downloads; p=$(mktemp -d /tmp/opencode/gt.XXXX); trap 'rm -rf "$p"' EXIT; mkdir "$p"/{vc,vk,cts,dbg,pm}
    for f in $d/vcredist-arm64/x/c1.cab.d/a1.d/{msvcp140,vcruntime140}*.dll_arm64; do cp "$f" "$p/vc/$(basename "${f%_arm64}")"; done
    find $d/vulkansdk-arm64-1.4.370.0 \( -name 'VkLayer_khronos_validation.*' -o -name 'VkLayer_gfxreconstruct.*' -o -name 'VkLayer_crash_diagnostic.*' -o -name gfxrecon-replay.exe -o -name gfxrecon-info.exe \) ! -name '*.pdb' -exec cp {} "$p/vk/" \;
    printf 'khronos_validation.%s\n' 'debug_action = VK_DBG_LAYER_ACTION_LOG_MSG' 'report_flags = error,warn,perf' 'log_filename = stdout' 'enable_message_limit = true' 'duplicate_message_limit = 2' > "$p/vk/vk_layer_settings.txt"
    b=$d/vkcts/build/external/vulkancts/modules/vulkan; "$(echo "$HOME"/.local/opt/llvm-mingw-*/bin/llvm-strip)" -o "$p/cts/deqp-vk.exe" $b/deqp-vk.exe; cp -r $b/vulkan "$p/cts/"
    w=$d/windbg/x/arm64; cp $w/{cdb.exe,dbgeng.dll,dbghelp.dll,dbgcore.dll,dbgmodel.dll,symsrv.dll,srcsrv.dll,msdia140.dll} "$p/dbg/"; mkdir "$p/dbg/winext"; cp $w/winext/{ext,uext}.dll "$p/dbg/winext/"
    cp $d/presentmon-2.6.1/PresentMon.exe "$p/pm/"; cp tools/win/{devtool,usb_tree}.ps1 "$p/"
    (cd "$p" && tar cf t.tar vc vk cts dbg pm ./*.ps1); tar rf "$p/t.tar" -C "$d/pix-2612.15/m/Microsoft PIX" --exclude=x64 --exclude=CredentialProviders --exclude=docs --exclude=skills --transform 's#^2612.15#pix#' 2612.15
    gzip -1 "$p/t.tar"; $S 'cmd /c "if not exist C:\garnet-tools mkdir C:\garnet-tools"'; scp -q -o BatchMode=yes "$p/t.tar.gz" "$T:C:/garnet-tools/t.tgz"
    $S 'cmd /c "cd /d C:\garnet-tools && tar xzf t.tgz && del t.tgz && dir /b"' | tr -d '\r' | paste -sd' '; exit
fi
w=C:/Users/Public/garnet-out-$$; args=("-Tool $tool -Out ${w//\//\\}"); mkdir -p "$out"
$S "cmd /c mkdir ${w//\//\\}"; trap '$S "cmd /c rmdir /s /q ${w//\//\\}" || true' EXIT
if [ "$tool" = cts ]; then scp -q -o BatchMode=yes "$what" "$T:$w/cases.list"
else args+=("-Exe '$what' -Arg '${4:-}' -Seconds ${5:-10}"); fi
$S "powershell -NoProfile -ExecutionPolicy Bypass -Command \"& $ps1 ${args[*]}\"" | tr -d '\r' | tee "$out/run.txt"
scp -q -r -o BatchMode=yes "$T:$w/*" "$out/"
python3 -I tools/pc/devtool_report.py "$tool" "$out"
