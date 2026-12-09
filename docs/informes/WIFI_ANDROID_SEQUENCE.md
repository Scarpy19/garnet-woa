# Android WPSS → WLFW sequence

From collected logs/DT. OBSERVED unless marked.

## Timeline (`collect/collect_android_20261127T011645Z/dmesg_full.txt`)
- L3482 9.569 wpss powering up; L3711 10.142 wpss up.
- L3715 10.146 `icnss2_qmi: QMI Server Connected: state: 0x480` (WLFW service).
- L3745 10.229 `Sending cal report request, state: 0x483`; regdb_xiaomi.bin + bd_n16g.bin fetched over WLFW just before (`collect/2026-12-07-wifi-android/wifi_wpss_readonly.txt:121-124`).
- L4514 13.116 DMS service connected (MAC); L4619 15.170 `WLAN FW is ready: 0x200487`.
- Δ WPSS up→WLFW = **5.03 s**; 5.45–5.49 s other boots (`wifi_wpss_readonly.txt:90-140`, `dmesg_now.txt:3379,3525,4514`, `02b_full_logcat_dmesg.txt:3460,5342`).

Host steps (OBSERVED): smp2p/cnss/qrtr/wlan_firmware_service modules 1.6–2.7 s; icnss2 probe 2.06 (iommu group, rproc handle, "Recursive recovery allowed", "SMMU IOVA IPA not found"); pd-mapper exec 9.767, rmt_storage 9.844, tftp_server 9.853 (`dmesg_full.txt:3588,3604,3607`); qrtr-smd probe + coresight ETM right after WPSS up.

SMP2P (DT): `garnet.dts:6409-6443` qcom,smp2p-wpss smem <0x269 0x268>, IPCC client 24 sig 2, remote-pid 13; wlan-1-in = force-fatal-error/early-crash-ind, wlan-1-out = icnss smem-state "wlan-smp2p-out"; IRQs wlanfw-err/early-crash registered (`collect_android_20261127T011645Z/interrupts.txt:199-200`). Bits written before WLFW, PD notifier/servreg locator traffic, TMD/thermal QMI: **UNKNOWN**.

## icnss2/wpss DT (`sources/Mu-Silicium-v4.1/Resources/DTBs/garnet.dts`)
- icnss@22800000 L27098-27130: reg 0x22800000/0x800000; `iommus = <0x28 0x4c0 0x01>` (SID 0x4c0); dma pool 0xa0000000/0x10000000; `qcom,wlan-msa-fixed-region` → wlan_fw_region@82a00000 0x300000; rproc-handle 0x491; vregs vdd-cx-mx/1.8-xo/1.3-rfa/3.3-ch0/ch1; no wlan-en GPIO.
- wpss@8a00000 L7799-7834: parrot-wpss-pas, wpss_region 0x85300000/0x1900000, firmware adrastea/wpss.mdt, glink remote-pid 13 IPCRTR.
- Live Android values: `collect/2026-12-07-wifi-android/icnss_dt.txt:7` msa-fixed-region 0x493.
