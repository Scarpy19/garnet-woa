# GPU firmware annex (2026-12-11)

Owner for A710 GMU/SQE blob facts. GPU.md owns routes/power boundary/display; security/firmware route gaps in GPU.md §11. Evidence: `collect/gmu_gen70000.bin`, `collect/a710_sqe.fw`. Public: KGSL https://git.codelinaro.org/clo/la/platform/vendor/qcom/opensource/graphics-kernel @`25f92a7d3314`; upstream https://github.com/torvalds/linux @`17e6e84b2d0a` (`drivers/gpu/drm/msm/adreno/`).

## Blobs (OBSERVED, sha256 verified 2026-12-11)

| Blob | Size | sha256 |
|---|---|---|
| `gmu_gen70000.bin` | 57272 B (0xdfb8) | `b2d3f0e2a98fd6259ab9ffef16df63265542e6cc9a970d53d476e823d432042a` |
| `a710_sqe.fw` | 36308 B (0x8dd4) | `c5588585641edb47176d86d9b1e5d1db91ede0fd23589ff5203c7c86dd880df7` |

Neither ELF/MBN/signed; first u32=0 both.

## GMU format (OBSERVED)

Header/block `{u32 addr; u32 size; u32 type; u32 value}` LE, 16 B/block, payload=`size` B — kgsl_gmu_core.h:143-158. Types: 0 DATA, 1 PREALLOC_REQ, 2 CORE_VER, 3 CORE_DEV_VER, 4 PWR_VER, 5 PWR_DEV_VER, 6 HFI_VER, 7 PREALLOC_PERSIST.

This file: 11 zero-size metadata blocks (fileoff `0x00`–`0xb0`; types 2–6 absent), then 4 data blocks, ends exactly `0xdfb8`:

| # | Fileoff hdr/payload | VA | Size | Content |
|---|---|---|---|---|
| 11 | `0xb0`/`0xc0` | `0x00000000` | 0x1dc | ITCM boot stub |
| 12 | `0x29c`/`0x2ac` | `0x00004000` | 0xdcac | Main CM3 code |
| 13 | `0xdf58`/`0xdf68` | `0x10007f98` | 0x28 | DTCM tail, zero |
| 14 | `0xdf90`/`0xdfa0` | `0x10007fdc` | 0x18 | DTCM tail: boot counter + version slots |

Prealloc (type1): VA/size `0x0/0x1dc`, `0x4000/0xdcac`, `0x200/0x39b8`, `0x100000/0x88b0`, `0x200000/0x12a80`, `0x300000/0x6e28`, `0x10004000/0x2ee0`, `0x10007000/0xf84`, `0x10007fdc/0x18`; persist (type7) `0x60000000/0x1000`, `0x60001000/0x1000`. VMA map: ITCM 0x0/16K, CACHE 0x4000, DTCM 0x10004000/16K, NONCACHED_KERNEL 0x60000000, EXT 0xc0000000 (adreno_gen7_gmu.c:33-61).

Versions read post-load/pre-start from DTCM VA `0x10007fe0/fe4/fe8/fec/ff0` (adreno_gen7_gmu.c:796-805; layout major<<28|minor<<16|step, kgsl_gmu_core.h:100-102): **core 4.0.7, pwr 4.0.7, HFI 2.1.0** (OBSERVED); core_dev=`0xffffffff` sentinel, pwr_dev=0. Blob core 4.0.7 exactly meets KGSL gen7_4_0 minimum `GMU_VERSION(4,0,7)` (adreno-gpulist.h:2107,2125); same GMU fw serves A730 upstream (a7xx_catalog.c:288-292). HFI minor 1 → plain generic-req path (adreno_gen7_hfi.c:389-411). UNKNOWN: bootstub overwrites version slots before read.

## Load path (OBSERVED loader; INFERRED lockdown)

Kernel `request_firmware` (adreno_gen7_gmu.c:1249), copied by kernel only: ITCM→`GMU_CM3_ITCM_START` reg `0x1b400` (phys `0x03d6d000`), DTCM→`0x1c400` (phys `0x03d71000`) via regmap bulk write; others memcpy to backing mem (adreno_gen7_gmu.c:440-494). Parse stops at first `size!=0` (:1273-1294). **No TZ/PIL, no auth/hash check in loader (OBSERVED).** INFERRED: no PAS/SMMU lockdown on GMU/SQE contents at load. Contrast `a710_zap.*` (signed MBN via PIL/TZ, GPU.md §11). Windows KMD can load GMU/SQE from user files; only zap needs secure path.

## SQE (OBSERVED)

Raw CP microcode, no header/ELF/MBN/signature, first word 0, no version field found (encoding UNKNOWN). KGSL copies file minus first 4 bytes to GPU VA (adreno.c:86-94; dword 0 skipped), sets `CP_SQE_INSTR_BASE_LO/HI` + `CP_SQE_CNTL=1` (adreno_gen7.c:764-770), then CP-init submit, then zap, then `CP_SET_SECURE_MODE(0)` (:772-803). Tail (~last 0x200 B) = register-offset/data tables (INFERRED).

## GMU power role

GMU runs on CX (host enables CX GDSC first, adreno_gen7_gmu.c:1805 public). DCVS/idle state machine votes GX on/off+level via **GPU-local RSCC** (vote function-name strings observed in blob at VA `0xcc2a`/`0xcc41`; names withheld here, private copy in collect); sequencer ucode is **host-written 5 words at RSCC+0x600**, not in blob (adreno_gen7_gmu.c:214-219). No APPS RPMh TCS literals in blob (OBSERVED negative). GX state: `GFX_PWR_CLK_STATUS` word `0x1f8d0` bit0=GX_GDSC_OFF, bit1=GX_CLK_OFF (:660-671). Normal GX control = GMU; host GX GDSC touch = suspend-recovery only (:1399-1417, :2275-2296). UNKNOWN: GMU-internal rail/clock order.

## HFI (OBSERVED public; numeric IDs now resolved)

Header u32: id bits0-7, size_dwords bits8-15, type bits16-19, seqnum bits20-31 (adreno_hfi.h:361-393; upstream a6xx_hfi.h:55-57,69-73). Types: `HFI_MSG_CMD`=0, `HFI_MSG_ACK`=1.

H2F ids (adreno_hfi.h:409-444): INIT 0, FW_VER 1, LM_CFG 2, BW_VOTE_TBL 3, PERF_TBL 4, TEST 5, ACD_TBL 7, START 10, FEATURE_CTRL 11, GET_VALUE 12, SET_VALUE 13, CORE_FW_START 14, GX_BW_PERF_VOTE 30, FW_HALT 32, PREPARE_SLUMBER 33, ACK 127 (deprecated), CONTEXT_CMD 128-141/151-152 (REGISTER/ISSUE/TS/FENCE/SYNCOBJ, full enum in header). F2H: MEM_ALLOC 20, ERR 100, DEBUG 101, LOG_BLOCK 102, GMU_CNTR 110/111, ACK 126 (deprecated), TS_RETIRE 133, CONTEXT_BAD 150. Upstream-only: CLX_TBL 8, TABLE 15 (a6xx_hfi.h:244-260); KGSL gen7 does not use 8/15.

Queue table (adreno_hfi.h:285-382; adreno_gen7_hfi.c:17-201): header `{version,size,qhdr0_offset,qhdr_size,num_q,num_active_q}` dwords; queue hdr 48 B `{status,start_addr,type,queue_size,msg_size,unused0-4,read_index,write_index}`. Gen7: 3 queues (CMD/MSG/DBG), 4K each, data at `ALIGN(sizeof(table),16)+i*4K` in GMU VA. Host sets `QTBL_ADDR`=GMU VA, `QTBL_INFO`=1 (adreno_gen7_gmu.c:871-873).

Tables (adreno_hfi.h:474-530; adreno_gen7_rpmh.c:382-514): PERF_TBL(4) `{hdr,gpu_level_num,gmu_level_num,gx_votes[16]{vote,cx_vote,freq},cx_votes[4]{vote,freq}}`; BW_VOTE_TBL(3) `{hdr,bw_level_num,cnoc_cmds_num,ddr_cmds_num,cnoc_wait,ddr_wait,cnoc_addrs[6],cnoc_data[2][6],ddr_addrs[8],ddr_data[16][8]}` (BCM DDR=SH0/MC0/ACV, CNOC=CN0); ACD_TBL(7) `{hdr,version=1,enable_by_level,stride,num_levels,data[]}`; FEATURE_CTRL(11) `{hdr,feature,enable,data}` (DCVS0/HWSCHED1/PREEMPT2/CLOCKS_ON3/BUS_ON4/RAIL_ON5/HWCG6/LM7/THROTTLE8/IFPC9/NAP10/BCL11/ACD12/DIDT13/CB15); GX_BW_PERF_VOTE(30) `{hdr,ack_type,freq,bw}`; PREPARE_SLUMBER(33) `{hdr,bw,freq}`; CORE_FW_START(14) `{hdr,handle}`; START(10) `{hdr}`. `gen7_hfi_start` order (:566-630): drain→PERF_TBL→BW_TBL→ACD/BCL/IFPC FEATURE_CTRL→CORE_FW_START→default DCVS→default BW.

## Boot sequence (OBSERVED public adreno_gen7_gmu.c)

1. CX GDSC enable (gate-completion wait 5 s, :255-268) + GMU clocks (:1761-1792).
2. Map prealloc VAs; copy 4 data blocks (above). Save ITCM shadow for warm reboot (:814-833).
3. `register_config` (:868-904): FW_INIT_RESULT=0, BOOT_CONFIG=2, QTBL_ADDR/INFO=1, AHB_FENCE_RANGE_0=`0x80c808a0` (`BIT31|0x32<<18|0x8a0`), CM3_CFG=`0x4052`, GBIF_HALT=0, GENERAL_8/9/10/11=log/VRB/chipid, TCM_RET=1, CX_FAL=1, SYS_BUS/ICACHE/DCACHE=1. IRQs on.
4. DDR BW floor vote during init (cleared after HFI, :1827-1829,:1865).
5. `CM3_SYSRESET=0`; poll `FW_INIT_RESULT&0x1ff==0x100` (100 ms, :279-302).
6. PDC (`load_pdc_ucode` :199-220): `SEQ_START_ADDR=0`, `ENABLE_PDC=0x80000001`. RSCC (`load_rsc_ucode` :168-220): STATUS0 bit24, PDC_SLAVE_ID=1, hidden TCS `(0,0)(0,0)(0,0x80000000)` (gen7_2_x: `0x80000021`), OVERRIDE_START=0, PDC_SEQ_START=`0x4520`, MATCH_LO=`0x4510`, MATCH_HI=`0x4514`, 5 host seq words at +`0x600`. GPU.md Routes/platform boundary covers RSCC/PDC; APPS TCS forbidden.
7. HFI (`CTRL_INIT=1`, poll STATUS bit0, :308-323): build queues, send START/PERF_TBL/BW_VOTE_TBL/ACD_TBL/FEATURE_CTRL/CORE_FW_START/GX_BW_PERF_VOTE.
8. GPU boot: HOST2GMU intr OOB, wait ACK, HFI START msg. Poll `GFX_PWR_CLK_STATUS` bits0/1 clear = GX on.
9. SQE copy + CP regs (above); zap (signed) only after CP init.

## Windows R4 must provide

CX-on + GMU clocks; GMU VA map + 4-block copy + ITCM shadow; pre-start regs (step 3); DDR BW floor (ICC equivalent); CM3 start + poll; PDC/RSCC init (GPU-local only); HFI queues + tables; SQE verbatim load. GX host GDSC = recovery only, never normal on-path.

## UNKNOWN

- **cmd-db aux→vote encoding**: decoded 2026-12-14 (`collect/2026-12-11-gpu-analysis/cmddb-votes.md`): aux tables parsed OBSERVED, ARC/BCM vote arrays INFERRED per KGSL gen7. Still UNKNOWN: active DDR type, Windows-side votes and HFI acceptance.
- PDC sequencer instruction-memory provenance (host fn writes none, :222-245); RSCC warm-boot wake/sleep seqs.
- Bootstub version-slot overwrite; min core version enforcement on Garnet.
- SQE encoding/version; A710-vs-A730 SQE/GMU compat (same GMU fw INFERRED, SQE differs).
- GMU-internal GX/clock transaction order.
