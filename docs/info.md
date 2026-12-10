# How it works

This design combines a programmable digital waveform source and an edge-timestamp measurement engine on one hardware timebase. It is a **digital phase-accumulator waveform generator**, not a complete analog DDS: there is no phase-to-amplitude lookup table, DAC, ADC, PLL, or analog triangle/sawtooth output. The v0.3 Stage A development branch adds lightweight identity, scratch, UART-error, boot-status and heartbeat diagnostics for board bring-up.

The waveform block has a 32-bit phase accumulator and a 16-bit duty control word. It outputs either a square wave or PWM on `WAVE_OUT`. The requested frequency is

`FTW = round(fout * 2^32 / FREF_HZ)`

and the generated frequency is

`fout = FTW * FREF_HZ / 2^32`.

The measurement block synchronizes the selected input, detects rising and falling edges, and records timestamps from a free-running 32-bit counter. It reports raw tick counts for total multi-period time, the most recent high width, and the most recent low width. The host computes frequency and duty cycle; the chip contains no floating-point or divider. Average settings cover 1, 10, 100, or 1000 periods, and timeout windows cover 10 ms, 100 ms, 1 s, or 20 s.

The measurement input can come from the internal waveform or from `MEAS_IN`. Internal loopback checks the NCO, edge detector, timestamp counters, and data path. It does **not** prove the absolute frequency of the external reference oscillator and does not cover output/input pads or package connections. Board-level loopback requires connecting `WAVE_OUT` to `MEAS_IN` and selecting the external source.

A four-point self-test automatically generates 25% PWM periods of 256, 4096, 65536, and 262144 timebase ticks. It checks period and high-pulse width against exact expected counts, reports the maximum absolute count error, and records a failure point/reason. This is functional BIST, not a scan chain, ATPG, or production fault-diagnosis scheme.

# UART interface

UART is 115200 baud, 8 data bits, no parity, 1 stop bit. Requests and responses are fixed eight-byte binary frames, least-significant data byte first.

Request: `A5 CMD ADDR D0 D1 D2 D3 XOR`

Response: `5A CMD ADDR D0 D1 D2 D3 XOR`

`CMD=00` reads and `CMD=01` writes. `XOR` is the XOR of CMD, ADDR, and D0 through D3. A bad request checksum receives no response. If a partial frame is interrupted, an inter-byte gap of more than 20000 reference clocks (400 us at 50 MHz, about 4.6 UART byte times) aborts it and returns the parser to the `A5` header-wait state; normal back-to-back frames are unaffected. Saturating counters record checksum errors, partial-frame timeouts and valid-checksum unknown commands.

| Address | Register | Meaning |
|---|---|---|
| 00 | CTRL | bit0 wave enable; write bit1 measure start, bit2 self-test start, bit3 phase clear |
| 04 | STATUS | wave/measurement status, measurement error, self-test busy/pass/fail |
| 08 | FTW | 32-bit frequency tuning word |
| 0C | DUTY | bits15:0 duty; bit16: 0=square, 1=PWM |
| 10 | MEAS_CFG | bits1:0 average select; bits3:2 timeout window select |
| 14 | MEAS_TOTAL | total ticks across the selected periods |
| 18 | MEAS_HIGH | latest valid high width in ticks |
| 1C | MEAS_LOW | latest valid low width in ticks |
| 20 | MEAS_META | completed period count and high/low valid flags |
| 24 | SELF_META | self-test point, failure reason, done |
| 28 | SELF_MAX_ERR | exact 32-bit maximum of the period/high-width absolute count errors across the points executed |
| 2C | SELF_LAST | latest self-test total-period count |
| 30 | CHIP_ID | read-only product identifier `0x574D0001` |
| 34 | VERSION | read-only version `0x00030000` for v0.3 Stage A |
| 38 | CAPABILITIES | bits 0-4 report ID, scratch, UART errors, alive output and boot status |
| 3C | SCRATCH | arbitrary 32-bit host communication test register |
| 40 | UART_ERRORS | saturating checksum / timeout / unknown-command counters in bytes 0 / 1 / 2 |
| 44 | BOOT_STATUS | bits 31:16 heartbeat counter snapshot, bit1 boot done, bit0 heartbeat level |

# How to test

1. Apply the reference clock and release reset.
2. Read CHIP_ID, VERSION and CAPABILITIES; write and verify a SCRATCH pattern.
3. Write FTW at address `08`, duty/mode at `0C`, then set CTRL bit0 and pulse CTRL bit3 to clear phase.
4. Observe `WAVE_OUT`, or start a measurement by writing CTRL with bits0 and1 set. Poll STATUS until MEAS_BUSY clears, then read addresses `14` through `20`.
5. For external loopback, connect `WAVE_OUT` to `MEAS_IN` and set `ui_in[1]=1`.
6. Start the automatic self-test by writing CTRL bit2. Poll SELF_BUSY, then read SELF_META, SELF_MAX_ERR, and SELF_LAST.

The 14-test main RTL cocotb suite verifies identity/scratch access, UART error counters, checksum rejection, interrupted-frame resynchronization, heartbeat/boot status, square-wave measurement, 1/10/100/1000-period selection, external loopback, timeout and restart, reset during measurement and self-test, and the complete four-point self-test with `SELF_MAX_ERR == 0` for the nominal run. Seven directed unit tests drive the self-test module through its measurement input ports and check exact nominal zero, period-only and high-only errors, largest-of-four selection, both failure reasons, and a 65536-count error that must not saturate. The implementation compares the latched period error, high-width error, and historical maximum serially from bit 31 down to bit 0, then updates `SELF_MAX_ERR` from the exact 32-bit `point_error`; this avoids a wide combinational comparator on the critical path. The Tiny Tapeout cloud flow generates post-PnR GDS and runs Precheck/Magic DRC, viewer deployment, gate-level simulation, and LVS. Signoff evidence is revision-specific: STA/DRV, DRC, antenna, LVS, Precheck, and RTL/gate-level XML must all be checked for the current commit. Silicon return, pad/package/board-level validation, and reference-instrument frequency comparison remain outside the digital flow evidence.

# External hardware

A host UART interface is required for register access. A jumper between `WAVE_OUT` and `MEAS_IN` is optional for board-level loopback. An oscilloscope or logic analyzer is useful for observing the generated waveform but is not required for the internal self-test.
