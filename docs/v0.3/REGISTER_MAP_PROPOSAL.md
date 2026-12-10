# v0.3 register map proposal

Status: proposed, not implemented

Stage A implemented subset: CHIP_ID, VERSION, CAPABILITIES, SCRATCH and
BOOT_STATUS. UART_ERRORS and all Stage B measurement extensions remain future
work.

## Compatibility rule

Addresses 0x00-0x2C and their existing meanings remain unchanged. New host software must read CHIP_ID and CAPABILITIES before assuming that any extension below exists.

## New registers

| Address | Name | Access | Proposed definition |
|---|---|---|---|
| 0x30 | CHIP_ID | RO | Stable product identifier; proposed `0x574D0001` |
| 0x34 | VERSION | RO | Major/minor/patch/build bytes |
| 0x38 | CAPABILITIES | RO | Capability bitmap for optional registers and modes |
| 0x3C | SCRATCH | RW | Arbitrary 32-bit communication test register |
| 0x40 | UART_ERRORS | RO | Receive, checksum, partial-frame and command error counters |
| 0x44 | BOOT_STATUS | RO | Heartbeat snapshot, boot-complete flag and current heartbeat level |
| 0x48 | MEAS_RANGE_STATUS | RO | Timeout, insufficient-window, overflow, too-fast and invalid-config flags |
| 0x4C | MEAS_HIGH_TOTAL | RO | High-level ticks accumulated over the complete measurement interval |
| 0x50 | MEAS_LOW_TOTAL | RO | Low-level ticks accumulated over the complete measurement interval |
| 0x54 | MEAS_SEQ | RO | Increments once for each coherent result snapshot |

Additional addresses and bits remain reserved.

## CAPABILITIES proposal

| Bit | Capability |
|---:|---|
| 0 | CHIP_ID/VERSION present |
| 1 | SCRATCH present |
| 2 | UART_ERRORS present |
| 3 | BOOT_STATUS and alive output present |
| 4 | Continuous measurement present |
| 5 | Atomic snapshot command present |
| 6 | Accumulated HIGH/LOW totals present |
| 7 | MEAS_RANGE_STATUS present |

## STATUS extension proposal

Keep bits 0-10 unchanged.

| Bit | Proposed meaning |
|---:|---|
| 11 | NEW_DATA: a new live measurement result is available |
| 12 | SNAPSHOT_READY: snapshot registers contain a coherent result |
| 13 | CONFIG_PENDING: shadowed waveform configuration waits for a safe update point |

## CTRL extension proposal

Keep write bits 0-3 unchanged.

| Bit | Proposed meaning |
|---:|---|
| 4 | LATCH_SNAPSHOT: copy the current coherent result into host-readable result registers |

This makes the existing result addresses stable while continuous measurement runs. The host can wait for SNAPSHOT_READY and then read TOTAL/HIGH/LOW/META without mixing two result groups.

## MEAS_CFG extension proposal

Keep bits 0-3 unchanged.

| Bit | Proposed meaning |
|---:|---|
| 4 | CONTINUOUS: automatically begin another measurement after the previous result is latched |

## UART_ERRORS proposal

Use saturating 8-bit counters:

| Byte | Meaning |
|---|---|
| 7:0 | Checksum errors |
| 15:8 | Partial-frame timeout errors |
| 23:16 | Unknown command errors |
| 31:24 | UART receive overflow or hardware framing errors |

Write-one-to-clear behavior must be specified and tested if implemented.

## BOOT_STATUS implementation

Stage A currently defines:

| Field | Meaning |
|---|---|
| bit31:16 | Current 16-bit heartbeat counter |
| bit1 | Boot delay complete |
| bit0 | Current heartbeat output level |

A functional POST result register can replace or extend this definition after a real startup test is specified.

## MEAS_RANGE_STATUS proposal

| Bit | Meaning |
|---:|---|
| 0 | No edge in the selected window |
| 1 | Window too short for the selected period count |
| 2 | Timebase/count overflow |
| 3 | External input faster than the supported measurement range |
| 4 | Invalid measurement configuration |

Exact applicability of each flag must be verified against the final counter architecture before RTL implementation.

## Alive output proposal

Stage A uses reserved `uo_out[5]` as a heartbeat derived from bit 15 of the 16-bit alive counter. It is documented as reserved/low in v0.2 and active when CAPABILITIES bit3 is set.

## Host behavior

- v0.2 host: use only 0x00-0x2C.
- v0.3 host: read CHIP_ID/VERSION/CAPABILITIES first.
- if an optional register is unsupported, fail explicitly rather than interpreting zero as valid data.
- after any register-map change, update `host/wave_measure/register_map.py`, tests and protocol documentation in the same change.
