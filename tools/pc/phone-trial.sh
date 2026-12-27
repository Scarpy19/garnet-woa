#!/bin/bash
# phone-trial.sh DIR: run DIR/run.sh once if the phone is free, under a name that phone-status.sh reports as BUSY to other sessions.
set -euo pipefail
cd "$(dirname "$0")/../.."; d=$(realpath "$1"); c=/tmp/opencode/chain98.sh
[ ! -e "$c" ] || { echo "another trial: $c"; exit 4; }
bash drivers/garnet-wddm/phone/phone-status.sh | grep '^FREE' || { echo 'phone busy'; exit 4; }
trap 'rm -f "$c"' EXIT
sed -e "s#^D=[^;]*;#D=$d;#" -e '/^st=/d' -e '/^grep -q .\^FREE/d' "$d/run.sh" > "$c"; bash "$c"
