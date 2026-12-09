# BSRC / AeoB binary format — static RE (G26)

Scope: local files and parser only. Provider/consumer protocol is owned by [PEP_MINIPEP.md](../../informes/PEP_MINIPEP.md).

## Result (OBSERVED)
`BSRC_*.bin` is Qualcomm **AeoB** (`ACPI_EVALUATE_OUTPUT_BUFFER_V1`): a 12-byte header followed by typed, length-delimited ACPI-method-argument records. It serializes an AML `Package()` tree; it is neither AML bytecode nor an SE register table. `tools/bsrc_dump.py` (stdlib-only, `python3 -I`) validated every DEVICE record in the nine local files.

| Offset | Size | Field |
|---|---:|---|
| `0x00` | 4 | magic `AeoB` |
| `0x04` | 4 | u32 total length |
| `0x08` | 4 | u32 top-level package count |
| `0x0c` | … | records: u16 type, u16 payload length, payload, 4-byte padding |

Types: integer=0, ASCII=1, buffer=2, package=3; integer payloads are 2/4/8-byte LE.

## Local inventory and usage (OBSERVED)
- Nine AeoB files: 8380/8280 `BSRC_SPI.bin` (53556B) and `BSRC_QSPI.bin` (~54–56KB), each 24 `DEVICE` packages `\_SB.SPI1..SPI9,SP10..SP24`; `SMMC.bin` (618B, 2 packages); `UCS0.bin` (1 package). Hash prefixes: parser `b011fbdc…`, 8380 SPI `4ce2d0fb…`, QSPI `b06b6f0a…`.
- `python3 -I tools/bsrc_dump.py --validate-only|--summary|--device '\_SB.SPI9' [--semantic]|--json <file>`.
- Public parser control `MSMTools/AeoBUtils` commit `576fe40` matches header/types/padding. The 8380 SPI token stream is byte-identical (case aside) to public X1E/X2E/8x80 dumps; its `\_SB.SPI9` subtree has 139 tokens.

## Schema and reference SPI9 (OBSERVED)
- `DEVICE`, `COMPONENT`, `FSTATE`/`DSTATE`/`PSTATE`/`DISCOVERABLE_PSTATE`; `CLOCK(name,level[,args])`; `BUSARB(class=3,master,slave,ib,ab)`; `TLMMGPIO(pin, five operands)`. CLOCK levels 1/2 mean active/sleep, not Hz. The 4-operand donor shape `(name,0x08,0x0124F800,0x04)` represents 19.2MHz. BUSARB units and the final five TLMMGPIO operands are UNKNOWN.
- Reference `\_SB.SPI9`: active core/core_2x/m_ahb/s_ahb/s0 level1, sleep level2; BUSARB QUP_1→EBI1 `0x927c000/0x682`, APPSS_PROC→QUP_1 `0x8d24d00/0x2faf080`, QUP_CORE_1 self `0x1388/0xbb8`; TLMM pins 32–35. It is generic donor data, not a garnet config.
- Garnet live DT SE9 uses GPIO10/11/12/13 (MISO/MOSI/CLK/CS), mux `qup1_se3_l0..l3`, bias-disable, drive 6 active/2 sleep (`collect/collect_android_20261127T011645Z/dt_base.tar`). Never copy donor GPIO32–35.

## Relation to donor AML
AeoB and donor PEP methods share the `DEVICE/COMPONENT/...` schema and resource leaves. **INFERRED (high):** it is an AML-package-equivalent encoding; values differ (X1E APPSS→QUP1 `0x05f5e100` versus BSRC `0x08d24d00`), so no donor values are portable without validation.

## Unknown
Whether garnet will ever require resource content beyond the local miniPEP no-op registration, and SM7435 clock/bandwidth/TLMM operand semantics.
