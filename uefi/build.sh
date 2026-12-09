#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 1 || -z ${UEFI_PYTHON:-} ]]; then
  echo "usage: UEFI_PYTHON=/path/to/venv/bin/python $0 CHECKOUT_DIRECTORY" >&2
  exit 2
fi
cd -- "$1"
export CLANGPDB_AARCH64_PREFIX=aarch64-linux-gnu-
exec "$UEFI_PYTHON" build_uefi.py -d garnet -r DEBUG -m 0
