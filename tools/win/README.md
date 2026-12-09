# Windows-side scripts

BT PAN auto-connect is now PC-side only: `tools/pc/bt_nap.py --dial` (dials the phone PANU, reattaches orphan bnep to br-bt).
The former Windows task scripts (`btpan_autoconnect.ps1`, `install_btpan_task.ps1`) are obsolete (deleted 2026-12-07; native BT PAN via `tools/pc/bt_nap.py`); task `GarnetBtPanAutoConnect` and `C:\tools\btpan` removed 2026-11-28.
